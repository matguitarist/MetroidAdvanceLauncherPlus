// Our changes to MetroidZeroMissionRecomp and its gbarecomp (S-041), as unified diffs applied at the title's root.
// See docs/research/zero-mission.md for why each exists.

extension BuildRecipe {
    /// The port's own framework patches 0002 (scoped headless frame yield) and 0003 (scoped callback codegen),
    /// moved by hand from its pinned gbarecomp e772814 onto 63af0ae. Its copied-code dispatch needs the first.
    static let zeroMissionFramework = #"""
diff --git a/gbarecomp/src/recompile/emit_function.cpp b/gbarecomp/src/recompile/emit_function.cpp
index 0b8f787..115e1c0 100644
--- a/gbarecomp/src/recompile/emit_function.cpp
+++ b/gbarecomp/src/recompile/emit_function.cpp
@@ -197,6 +197,10 @@ std::string emit_function_body_str(
     const std::unordered_set<uint64_t>* mod_function_hook_keys,
     bool runtime_ram_placement, bool native_regions, bool block_timing) {
     std::string out;
+    // Enter before resume gotos so both ordinary and interior entries own
+    // a scope; returns and exceptions restore it without guest cycle changes.
+    if (fn.defer_headless_frame_yield)
+        out += "    gbarecomp::DeferHeadlessFrameYield _headless_frame_boundary;\n";
 
     const uint32_t step = (fn.mode == CpuMode::Thumb) ? 2u : 4u;
     armv4t::CodegenCtx ctx;
diff --git a/gbarecomp/src/recompile/function_finder.h b/gbarecomp/src/recompile/function_finder.h
index 127cb4d..70c67b3 100644
--- a/gbarecomp/src/recompile/function_finder.h
+++ b/gbarecomp/src/recompile/function_finder.h
@@ -102,6 +102,8 @@ struct Function {
     // Set during alias consolidation to mark this entry for removal from the
     // function list (it was rolled into its host's alias_entries).
     bool is_alias = false;
+    // Opt-in compatibility boundary for verified native callback subtrees.
+    bool defer_headless_frame_yield = false;
 };
 
 // A jump table the finder recognized automatically (no [[jump_table]]
diff --git a/gbarecomp/src/runtime/runtime_bus_bridge.cpp b/gbarecomp/src/runtime/runtime_bus_bridge.cpp
index ea549f9..80c4e9a 100644
--- a/gbarecomp/src/runtime/runtime_bus_bridge.cpp
+++ b/gbarecomp/src/runtime/runtime_bus_bridge.cpp
@@ -124,6 +124,7 @@ template<class Work> static auto profile_device(unsigned phase, Work work) {
 #define GBA_DEVICE_PHASE(index, expression) (expression)
 #endif
 static unsigned long long g_runtime_yielded_vblank_start = 0;
+static unsigned g_headless_frame_yield_defer_depth = 0;
 static bool g_session_execution = false;
 static const void* g_session_private_memory_owner = nullptr;
 static std::uint64_t g_session_private_memory_deadline = 0;
@@ -1253,6 +1254,7 @@ extern "C" bool runtime_should_yield(void) {
         return !(e && e[0] == '0' && e[1] == '\0');
     }();
     if (yield_on_vblank && g_irq_nest_depth == 0u &&
+        !(g_headless_frame_yield_defer_depth && !g_frame_present_hook) &&
         g_runtime_vblank_starts != g_runtime_yielded_vblank_start) {
         const uint32_t mode = g_cpu.cpsr & 0x1Fu;
         if (mode == 0x10u || mode == 0x1Fu) {
@@ -1372,6 +1374,12 @@ extern "C" bool runtime_should_yield(void) {
 }
 
 namespace gbarecomp {
+DeferHeadlessFrameYield::DeferHeadlessFrameYield() {
+    ++g_headless_frame_yield_defer_depth;
+}
+DeferHeadlessFrameYield::~DeferHeadlessFrameYield() {
+    --g_headless_frame_yield_defer_depth;
+}
 void runtime_capture_timing_context(RuntimeTimingContext& out) {
     out.cycles = g_runtime_cycles;
     out.vblank_starts = g_runtime_vblank_starts;
diff --git a/gbarecomp/src/runtime/runtime_bus_bridge.h b/gbarecomp/src/runtime/runtime_bus_bridge.h
index 7b1fb82..7f77a9c 100644
--- a/gbarecomp/src/runtime/runtime_bus_bridge.h
+++ b/gbarecomp/src/runtime/runtime_bus_bridge.h
@@ -54,6 +54,17 @@ void runtime_restore_timing_context(const RuntimeTimingContext&);
 // runtime_restore_timing_context (machine rebinding) this keeps the idle-loop
 // proofs, which a replay that is in step shares with the recording.
 void runtime_restore_timing_values(const RuntimeTimingContext&);
+// Preserve a whole-subtree dispatch boundary when a native callback replaces
+// the interpreter bridge. Device ticks, IRQ delivery, guards and debugger
+// breaks still run. Window presentation and session scheduler yields are not
+// deferred. This temporary host scope is not snapshot state.
+class DeferHeadlessFrameYield {
+public:
+    DeferHeadlessFrameYield();
+    ~DeferHeadlessFrameYield();
+    DeferHeadlessFrameYield(const DeferHeadlessFrameYield&) = delete;
+    DeferHeadlessFrameYield& operator=(const DeferHeadlessFrameYield&) = delete;
+};
 // Conservative native execution backend for the local-link qualification
 // harness. CPU instructions accrue cycle debt; the session advances devices
 // for every machine on one timeline. No machine's hardware runs ahead.
diff --git a/gbarecomp/tools/gba_recompile/config.cpp b/gbarecomp/tools/gba_recompile/config.cpp
index 266aed9..977a9aa 100644
--- a/gbarecomp/tools/gba_recompile/config.cpp
+++ b/gbarecomp/tools/gba_recompile/config.cpp
@@ -451,6 +451,14 @@ bool parse_jump_tables(const toml::array& arr,
                 kAbortHeader, i);
             return false;
         }
+        if (auto node = t->get("defer_headless_frame_yield")) {
+            auto value = node->value<bool>();
+            if (!value) {
+                std::fprintf(stderr, "%s[[jump_table]] entry %zu: defer_headless_frame_yield must be boolean\n", kAbortHeader, i);
+                return false;
+            }
+            jt.defer_headless_frame_yield = *value;
+        }
         jt.name = get_string_field(*t, "name", false, ok, err);
         jt.note = get_string_field(*t, "note", false, ok, err);
         out.push_back(std::move(jt));
@@ -969,7 +977,13 @@ bool load_config_overlay(const std::string& path, Config& base) {
     for (auto& jt : ov.jump_tables) {
         bool dup = false;
         for (const auto& have : base.jump_tables) {
-            if (have.addr == jt.addr) { dup = true; break; }
+            if (have.addr == jt.addr) {
+                if (have.defer_headless_frame_yield != jt.defer_headless_frame_yield) {
+                    std::fprintf(stderr, "%sconflicting headless frame scope at jump_table 0x%08X\n", kAbortHeader, jt.addr);
+                    return false;
+                }
+                dup = true; break;
+            }
         }
         if (dup) { ++dropped_other; continue; }
         base.jump_tables.push_back(std::move(jt));
diff --git a/gbarecomp/tools/gba_recompile/config.h b/gbarecomp/tools/gba_recompile/config.h
index 81805d3..9bbe4af 100644
--- a/gbarecomp/tools/gba_recompile/config.h
+++ b/gbarecomp/tools/gba_recompile/config.h
@@ -132,6 +132,7 @@ struct ConfigJumpTable {
     uint32_t            count = 0;
     JumpTableFormat     format = JumpTableFormat::Abs32;
     JumpTableEntriesMode entries_mode = JumpTableEntriesMode::Arm;
+    bool                defer_headless_frame_yield = false;
     std::string         name;
     std::string         note;
 };
diff --git a/gbarecomp/tools/gba_recompile/main.cpp b/gbarecomp/tools/gba_recompile/main.cpp
index 83572d5..c0e0914 100644
--- a/gbarecomp/tools/gba_recompile/main.cpp
+++ b/gbarecomp/tools/gba_recompile/main.cpp
@@ -980,6 +980,9 @@ void write_body(const std::string& dir,
         if(native_regions) std::fprintf(f,
             "#if defined(GBARECOMP_NATIVE_REGIONS) && defined(__cplusplus)\n"
             "#include \"runtime_native_region.h\"\n#endif\n\n");
+        if (std::any_of(funcs.begin(), funcs.end(), [](const Function& fn) {
+                return fn.defer_headless_frame_yield;
+            })) std::fputs("#include \"runtime_bus_bridge.h\"\n\n", f);
         for (const auto& fn : funcs) {
             if (shard_count > 1 &&
                 stable_shard_hash(fn) % shard_count != shard) {
@@ -1283,6 +1286,7 @@ int main(int argc, char** argv) {
     // both auto-data-ranges for the table bytes AND extra seeds),
     // then extra_func seeds.
     std::size_t jump_table_expanded_seeds = 0;
+    std::unordered_set<uint64_t> headless_scope_keys;
     if (have_cfg) {
         for (const auto& dr : cfg.data_ranges) {
             finder.add_data_range(dr.start, dr.end, dr.note);
@@ -1384,6 +1388,9 @@ int main(int argc, char** argv) {
                 }
                 finder.add_seed(FunctionSeed{
                     target_addr, target_mode, std::string(buf)});
+                if (jt.defer_headless_frame_yield)
+                    headless_scope_keys.insert((static_cast<uint64_t>(target_addr) << 1u) |
+                        (target_mode == CpuMode::Thumb ? 1u : 0u));
                 ++jump_table_expanded_seeds;
             }
         }
@@ -1506,7 +1513,21 @@ int main(int argc, char** argv) {
         return 1;
     }
 
-    const auto& funcs = finder.functions();
+    auto funcs = finder.functions();
+    std::size_t scoped_bodies = 0;
+    for (auto& fn : funcs) {
+        uint64_t key = (static_cast<uint64_t>(fn.addr) << 1u) |
+            (fn.mode == CpuMode::Thumb ? 1u : 0u);
+        if (headless_scope_keys.count(key)) {
+            fn.defer_headless_frame_yield = true;
+            ++scoped_bodies;
+        }
+    }
+    if (scoped_bodies != headless_scope_keys.size()) {
+        std::fprintf(stderr, "ERROR: scoped callback target is not an independent generated body\n");
+        return 1;
+    }
+    if (scoped_bodies) std::printf("==> scoped headless callback bodies: %zu\n", scoped_bodies);
     const auto& stats = finder.stats();
     if (have_cfg && !validate_thumb_alu_immediate_override_sites(
             cfg, funcs, rom.data(), rom.size(), effective_rom_base)) {

"""#

    /// Runs without a BIOS: the boot check accepts `--bios-hle`, game.toml turns HLE on and skips the
    /// intro (it needs a BIOS image), and CMake no longer asks for code generated from a BIOS.
    static let zeroMissionNoBIOS = #"""
diff --git a/CMakeLists.txt b/CMakeLists.txt
index 7112778..53023ac 100644
--- a/CMakeLists.txt
+++ b/CMakeLists.txt
@@ -48,8 +48,7 @@ if(RECOMP_UI_ROOT AND EXISTS "${RECOMP_UI_ROOT}/recomp_ui.cmake")
     target_link_libraries(launcher_contract PRIVATE game_launcher_ui gbarecomp_gba)
 endif()
 
-if(NOT EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/generated/cart/dispatch_table.cpp" OR
-   NOT EXISTS "${GBARECOMP_GENERATED_BIOS_DIR}/bios_recompiled.cpp")
+if(NOT EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/generated/cart/dispatch_table.cpp")
     message(FATAL_ERROR "Generate cartridge and BIOS source with tools/regen.ps1 first")
 endif()
 
diff --git a/game.toml b/game.toml
index 7539ee4..11d1738 100644
--- a/game.toml
+++ b/game.toml
@@ -20,8 +20,8 @@ sha1 = "5de8536afe1f0078ee6fe1089f890e8c7aa0a6e8"
 
 [bios]
 sha1 = "300c20df6731a33952ded8c436f7f186d25d3492"
-hle = false
-skip_intro = false
+hle = true
+skip_intro = true
 
 [save]
 # Let the shared runtime detect the chip from the verified cartridge.
diff --git a/src/game_launcher_boot.cpp b/src/game_launcher_boot.cpp
index 9ccadc1..d55bf19 100644
--- a/src/game_launcher_boot.cpp
+++ b/src/game_launcher_boot.cpp
@@ -10,22 +10,24 @@ int game_launcher_preboot(std::vector<std::string>& args, const gbarecomp::RunOp
 // retail BIOS requires exact identity verification.
 int game_validate_inputs(std::vector<std::string>& args, const gbarecomp::RunOptions& options) {
     std::string path, rom_path;
+    bool hle = false;
     for (std::size_t i = 1; i < args.size(); ++i) {
         if (args[i] == "--help" || args[i] == "-h") return 0;
+        if (args[i] == "--bios-hle") hle = true;
         if (args[i] == "--bios" && i + 1 < args.size()) path = args[++i];
         else if (args[i] == "--rom" && i + 1 < args.size()) rom_path = args[++i];
     }
-    if (path.empty()) {
+    if (path.empty() && !hle) {
         path = gbarecomp_seam::read_single_line(
             (std::filesystem::path(gbarecomp_seam::exe_dir(args)) / "bios.cfg").string());
     }
-    if (path.empty()) {
+    if (path.empty() && !hle) {
         std::fprintf(stderr, "[mzm] Retail BIOS required: select it in the launcher or pass --bios.\n");
         return 1;
     }
     gba::GbaBios bios;
     std::string error;
-    if (!bios.load_from_file(path, gba::GbaBios::kExpectedSha1, &error)) {
+    if (!hle && !bios.load_from_file(path, gba::GbaBios::kExpectedSha1, &error)) {
         std::fprintf(stderr, "[mzm] BIOS identity rejected: %s\n", error.c_str());
         return 1;
     }
@@ -48,8 +50,10 @@ int game_validate_inputs(std::vector<std::string>& args, const gbarecomp::RunOpt
     // Validate before the runtime can persist an explicit invalid path.
     args.emplace_back("--rom");
     args.emplace_back(rom_path);
-    args.emplace_back("--bios");
-    args.emplace_back(path);
+    if (!hle) {
+        args.emplace_back("--bios");
+        args.emplace_back(path);
+    }
     // An explicit CLI/config hash cannot weaken this cartridge's identity gate.
     args.emplace_back("--rom-sha1");
     args.emplace_back(options.builtin_rom_sha1);

"""#
}
