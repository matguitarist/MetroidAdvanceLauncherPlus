import Foundation

extension BuildRecipe {
    /// Two optional tweaks for Zero Mission, off unless the launcher sets their
    /// environment variables: MZM_QUIET_LOW_HEALTH=1 skips the low-health beep,
    /// MZM_MUSIC_21KHZ=1 mixes the music at 21,024 Hz instead of 13,379 Hz.
    /// Ideas from Metroid Zero Mission Redux's optional patches (ShadowOne333);
    /// addresses from the metroidret/mzm decompilation; our own code, built on
    /// gbarecomp's function-entry hooks and data-only ROM preparation.
    static let zeroMissionOptions = #"""
diff --git a/CMakeLists.txt b/CMakeLists.txt
index 53023ac..80ce10b 100644
--- a/CMakeLists.txt
+++ b/CMakeLists.txt
@@ -87,6 +87,7 @@ add_executable(MetroidZeroMissionRecomp
     src/native/samus_unmorphing.cpp
     src/native/samus_starting_wall_jump.cpp
     src/native/native_thunk.cpp
+    src/native/mal_options.cpp
     ${CART_SOURCES}
     "${STACK_GENERATED}"
 )
diff --git a/game.toml b/game.toml
index 11d1738..77870a9 100644
--- a/game.toml
+++ b/game.toml
@@ -328,3 +328,13 @@ note = "Reviewed Native C++ SamusUnmorphingGfx replacement (R14)"
 addr = 0x080090E0
 mode = "thumb"
 note = "Reviewed Native C++ SamusStartingWallJumpGfx replacement (R14)"
+
+[[mod_function_hook]]
+addr = 0x0800B868
+mode = "thumb"
+note = "SamusCheckPlayLowHealthSound: skipped when MZM_QUIET_LOW_HEALTH=1 (Metroid Advance Launcher Plus)"
+
+[[mod_function_hook]]
+addr = 0x080028F4
+mode = "thumb"
+note = "SetupSoundTransfer: 21,024 Hz music when MZM_MUSIC_21KHZ=1 (Metroid Advance Launcher Plus)"
diff --git a/src/main.cpp b/src/main.cpp
index eb63ef0..3c0e376 100644
--- a/src/main.cpp
+++ b/src/main.cpp
@@ -12,6 +12,10 @@
 #include "native_pipeline.h"
 #include "mod_function_hooks.h"
 
+void mal_sync_options();
+bool mal_music_21khz();
+gbarecomp::ModRomDataResult mal_prepare_rom_data(std::uint8_t*, std::size_t, const char**);
+
 int game_launcher_preboot(std::vector<std::string>&, const gbarecomp::RunOptions&);
 int game_validate_inputs(std::vector<std::string>&, const gbarecomp::RunOptions&);
 
@@ -66,6 +70,11 @@ int main(int argc, char** argv) {
     options.launcher_game_config = "game.toml";
     options.launcher_expose_widescreen = false;
     options.launcher_expose_adaptive_view = false;
+    if (mal_music_21khz()) {
+        // The catalog is what runs prepare_mod_rom_data; it stays empty.
+        options.mod_game_id = "mal-metroid-zero-mission";
+        options.prepare_mod_rom_data = mal_prepare_rom_data;
+    }
 
     std::vector<std::string> args(argv, argv + argc);
     const bool player_launch = argc == 1 || (argc == 2 && args[1] == "--launcher");
@@ -311,6 +320,7 @@ int main(int argc, char** argv) {
     mzm::native::set_function_enabled(mzm::native::NativeFunctionId::SamusUnmorphingGfx, enable_samus_unmorphing);
     mzm::native::set_function_enabled(mzm::native::NativeFunctionId::SamusStartingWallJumpGfx, enable_samus_starting_wall_jump);
     mzm::native::sync_all_hooks();
+    mal_sync_options();
 
     std::printf("[mzm:native] Native Pipeline Configuration: FixedMultiplication=%s, SoftResetCheck=%s, SamusUpdateAnimation=%s, SamusTurningAroundGfx=%s, SamusStandingGfx=%s, SamusShootingGfx=%s, SamusShootingAndCrouchingGfx=%s, SamusTurningAroundAndCrouchingGfx=%s, SamusStartingSpinJumpGfx=%s, SamusTurningAroundMidAirGfx=%s, SamusMorphingGfx=%s, SamusUnmorphingGfx=%s, SamusStartingWallJumpGfx=%s\n",
                 enable_math ? "ON" : "OFF",
diff --git a/src/native/mal_options.cpp b/src/native/mal_options.cpp
new file mode 100644
index 0000000..0bee646
--- /dev/null
+++ b/src/native/mal_options.cpp
@@ -0,0 +1,118 @@
+// mal_options.cpp -- two optional Zero Mission tweaks (Metroid Advance Launcher Plus).
+//
+// Both start off and change nothing unless the launcher asks for them:
+//
+// MZM_QUIET_LOW_HEALTH=1  SamusCheckPlayLowHealthSound (0x0800B868, Thumb)
+//   only plays the low-health beep, so the call returns at once. Energy, the
+//   HUD and everything else run as before.
+//
+// MZM_MUSIC_21KHZ=1  The sound engine mixes at 21,024 Hz instead of 13,379 Hz.
+//   SetupSoundTransfer (0x080028F4, Thumb) reads gMusicInfo.freqIndex
+//   (0x03001D07); when it holds 4 (13,379 Hz) it becomes 7 (21,024 Hz) just
+//   before the engine programs its timer and buffers. The 33 instruments that
+//   assume the old rate ("no resample") switch to normal pitch-following
+//   samples in the process-local ROM image; the cartridge file is never
+//   written.
+//
+// Addresses and names come from the metroidret/mzm decompilation. The ideas
+// come from Metroid Zero Mission Redux's optional "Disable Low Health Alarm"
+// and "Sound Improvement" patches by ShadowOne333 (GPL-3.0); this is a new
+// implementation, not their code.
+
+#include "mod_function_hooks.h"
+#include "mod_runtime.h"
+#include "runtime.h"
+#include "runtime_arm.h"
+
+#include <array>
+#include <cstdint>
+#include <cstdio>
+#include <cstdlib>
+#include <cstring>
+
+extern "C" int runtime_call_should_return(uint32_t target_pc);
+
+namespace {
+
+constexpr uint32_t kLowHealthSound = 0x0800B868u;
+constexpr uint32_t kSetupSoundTransfer = 0x080028F4u;
+constexpr uint32_t kMusicFreqIndex = 0x03001D07u;  // gMusicInfo.freqIndex
+constexpr uint8_t kFreq13379 = 4;
+constexpr uint8_t kFreq21024 = 7;
+constexpr uint32_t kThumbBit = 1u << 5;
+constexpr const char* kQuietId = "mal.quiet_low_health";
+constexpr const char* kMusicId = "mal.music_21khz";
+
+// Voice entries whose type byte is 0x08 (DirectSound, no resample).
+constexpr std::array<uint32_t, 33> kFixedRateVoices = {
+    0x8D450, 0x8D45C, 0x8D468, 0x8D474, 0x8D480, 0x8D498, 0x8D4A4, 0x8D4BC,
+    0x8D4C8, 0x8D504, 0x8D510, 0x8D51C, 0x8D534, 0x8D540, 0x8D54C, 0x8D564,
+    0x8D570, 0x8D57C, 0x8D5A0, 0x8D5AC, 0x8D5C4, 0x8D5D0, 0x8D5E8, 0x8D618,
+    0x8D624, 0x8DD2C, 0x8DD50, 0x8DD5C, 0x8DD68, 0x8E92C, 0x8E95C, 0x8E9A4,
+    0x8EADC,
+};
+
+bool g_quiet = false;
+bool g_music = false;
+
+bool env_on(const char* name) {
+    const char* v = std::getenv(name);
+    return v && (std::strcmp(v, "1") == 0 || std::strcmp(v, "true") == 0);
+}
+
+int skip_low_health_sound(uint32_t addr, int thumb, ArmCpuState* cpu) {
+    if (!g_quiet || addr != kLowHealthSound || !thumb || !cpu) return 0;
+    const uint32_t target = cpu->R[14];
+    cpu->R[15] = target & ~1u;
+    if (target & 1u) cpu->cpsr |= kThumbBit;
+    else cpu->cpsr &= ~kThumbBit;
+    runtime_call_should_return(cpu->R[15]);
+    return 1;
+}
+
+// Declines every call, so the original body always runs; it only raises the
+// rate the body is about to read.
+int raise_music_rate(uint32_t addr, int thumb, ArmCpuState* cpu) {
+    if (!g_music || addr != kSetupSoundTransfer || !thumb || !cpu) return 0;
+    if (bus_read_u8(kMusicFreqIndex) == kFreq13379)
+        bus_write_u8(kMusicFreqIndex, kFreq21024);
+    return 0;
+}
+
+void sync_options() {
+    gba_mod_set_function_hook_enabled(kQuietId, g_quiet ? 1 : 0);
+    gba_mod_set_function_hook_enabled(kMusicId, g_music ? 1 : 0);
+}
+
+} // namespace
+
+GBA_MOD_CONSTRUCTOR(register_mal_options) {
+    g_quiet = env_on("MZM_QUIET_LOW_HEALTH");
+    g_music = env_on("MZM_MUSIC_21KHZ");
+    gba_mod_register_function_entry_plugin(kQuietId, kLowHealthSound, 1, skip_low_health_sound);
+    gba_mod_register_function_entry_plugin(kMusicId, kSetupSoundTransfer, 1, raise_music_rate);
+    gba_mod_register_activation_plugin(kQuietId, sync_options);
+    gba_mod_register_activation_plugin(kMusicId, sync_options);
+    gba_mod_register_reset_callback(sync_options);
+}
+
+bool mal_music_21khz() { return g_music; }
+
+void mal_sync_options() {
+    sync_options();
+    std::printf("[mal] low health beep: %s, music: %s\n",
+                g_quiet ? "off" : "on", g_music ? "21024 Hz" : "13379 Hz");
+}
+
+gbarecomp::ModRomDataResult mal_prepare_rom_data(std::uint8_t* data, std::size_t size,
+                                                 const char** error) {
+    if (!g_music) return gbarecomp::ModRomDataResult::Unchanged;
+    for (uint32_t off : kFixedRateVoices) {
+        if (off >= size || data[off] != 0x08) {
+            if (error) *error = "music 21 kHz: an instrument isn't where it should be";
+            return gbarecomp::ModRomDataResult::Failed;
+        }
+    }
+    for (uint32_t off : kFixedRateVoices) data[off] = 0x00;
+    return gbarecomp::ModRomDataResult::Prepared;
+}

"""#

    /// Whether a Zero Mission build has the low-health and music switches.
    public static func hasZeroMissionOptions(game: Game, version: String) -> Bool {
        game == .zeroMission && !["2026.12.02", "2026.12.02.2", "2026.12.02.3", "2026.12.03"].contains(version)
    }
}
