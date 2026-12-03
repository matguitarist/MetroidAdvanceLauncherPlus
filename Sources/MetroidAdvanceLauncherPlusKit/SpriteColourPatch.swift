import Foundation

extension BuildRecipe {
    /// S-045: Zero Mission's port carries a gbarecomp PPU fix (patches/framework/0001-obj-color-first-target)
    /// for a newer pin than ours, and upstream has since restructured the renderer, so this is our hand
    /// port of it to 63af0ae. An opaque sprite is a blend first target when BLDCNT selects the OBJ layer
    /// (fades and brightness reach it); a semi-transparent sprite still forces alpha. The port's test
    /// joins gbarecomp's ppu_smoke tests, which pass with it (and its first check fails without it).
    static let objColorFirstTarget = #"""
diff --git a/gbarecomp/src/gba/gba_ppu.cpp b/gbarecomp/src/gba/gba_ppu.cpp
index 0b3bfdc..dfd3115 100644
--- a/gbarecomp/src/gba/gba_ppu.cpp
+++ b/gbarecomp/src/gba/gba_ppu.cpp
@@ -755,6 +755,7 @@ void render_scanline_impl(uint8_t* rgb,
         uint16_t color = 0;
         int key = 0x7FFFFFFF;
         uint8_t layer = 5;
+        bool semitransparent_obj = false;
         bool target1 = false;
         bool target2 = false;
         bool valid = false;
@@ -908,7 +909,8 @@ void render_scanline_impl(uint8_t* rgb,
                       int key,
                       uint8_t layer,
                       bool target1,
-                      bool target2) {
+                      bool target2,
+                      bool semitransparent_obj = false) {
         PixelCandidate cand;
         cand.color = color;
 #if !defined(GBARECOMP_SCANLINE_HLE)
@@ -916,6 +918,7 @@ void render_scanline_impl(uint8_t* rgb,
 #endif
         cand.key = key;
         cand.layer = layer;
+        cand.semitransparent_obj = semitransparent_obj;
         cand.target1 = target1;
         cand.target2 = target2;
         cand.valid = true;
@@ -931,8 +934,9 @@ void render_scanline_impl(uint8_t* rgb,
             if ((ui_variants & 2) && !(ui_job->world_hidden_layers & (1u << layer)) &&
                 (world_control[x] & (1u << layer)) &&
                 (layer >= 4 || (dispcnt & (0x100u << layer)))) {
-                cand.target1 = layer == 4 ? ui_object_alpha :
-                    (world_control[x] & 0x20) && (first_targets & (1u << layer)) != 0;
+                cand.target1 = layer == 4
+                    ? ui_object_alpha || ((world_control[x] & 0x20) && (first_targets & (1u << 4)) != 0)
+                    : (world_control[x] & 0x20) && (first_targets & (1u << layer)) != 0;
                 insert(world_top[x], world_second[x], cand);
             }
             return;
@@ -941,7 +945,7 @@ void render_scanline_impl(uint8_t* rgb,
             if (coverage[x] == 2) return;
             if (coverage[x] == 0) {
                 top[x] = cand;
-                if ((effect == 1 || layer == 4) && target1) {
+                if ((effect == 1 || semitransparent_obj) && target1) {
                     coverage[x] = 1;
                 } else {
                     coverage[x] = 2;
@@ -1406,8 +1410,10 @@ void render_scanline_impl(uint8_t* rgb,
             uint32_t ux = static_cast<uint32_t>(screen_x);
             // Semi-transparent OBJ forces alpha independently of the window
             // color-effect flag. The OBJ layer visibility was checked above.
-            const bool t1 = obj_mode == 1;
-            submit(ux, color, key, 4, t1, obj_target2);
+            // An opaque OBJ is a first target only when BLDCNT selects OBJ.
+            const bool t1 = obj_mode == 1 ||
+                (blend_enabled(ux) && (first_targets & (1u << 4)) != 0);
+            submit(ux, color, key, 4, t1, obj_target2, obj_mode == 1);
         };
         if (rot_scale) {
             int bw = disable_or_double ? sw * 2 : sw;
@@ -1542,7 +1548,7 @@ void render_scanline_impl(uint8_t* rgb,
         // EVA=0/EVB=16 is a valid blend (1st target fully fades into the 2nd) â€”
         // the Oak-intro character fade endpoint that previously snapped back to
         // opaque, leaving body/feet (BG2 + semi-transparent OBJ) out of sync.
-        if ((effect == 1 || first.layer == 4) &&
+        if ((effect == 1 || first.semitransparent_obj) &&
             first.target1 && next.valid && next.target2 &&
             !(first.layer == 4 && next.layer == 4)) {
             const uint16_t blended = blend_alpha_gba555(
@@ -1636,6 +1642,7 @@ void render_scanline_wide_impl(uint8_t* rgb, int y, uint16_t dispcnt,
         uint16_t color = 0;
         int key = 0x7FFFFFFF;
         uint8_t layer = 5;
+        bool semitransparent_obj = false;
         bool target1 = false;
         bool target2 = false;
         bool valid = false;
@@ -1772,7 +1779,7 @@ void render_scanline_wide_impl(uint8_t* rgb, int y, uint16_t dispcnt,
         top[x].valid = true;
     }
     auto submit = [&](uint32_t x, uint16_t color, int key, uint8_t layer,
-                      bool target1, bool target2) {
+                      bool target1, bool target2, bool semitransparent_obj = false) {
         if (hd) hd->submit(x, color, key, layer, target1, target2);
         PixelCandidate cand;
         cand.color = color;
@@ -1781,6 +1788,7 @@ void render_scanline_wide_impl(uint8_t* rgb, int y, uint16_t dispcnt,
 #endif
         cand.key = key;
         cand.layer = layer;
+        cand.semitransparent_obj = semitransparent_obj;
         cand.target1 = target1;
         cand.target2 = target2;
         cand.valid = true;
@@ -1797,7 +1805,7 @@ void render_scanline_wide_impl(uint8_t* rgb, int y, uint16_t dispcnt,
     auto useful = [&](uint32_t x, int key) {
         if constexpr (!Ordered) return true;
         if (key < top[x].key) return true;
-        const bool alpha = (effect == 1 || top[x].layer == 4) && top[x].target1;
+        const bool alpha = (effect == 1 || top[x].semitransparent_obj) && top[x].target1;
         return alpha && key < second[x].key;
     };
 
@@ -2512,8 +2520,9 @@ void render_scanline_wide_impl(uint8_t* rgb, int y, uint16_t dispcnt,
                 }
                 const uint16_t color = load_u16_le(&obj_pal[pal_index * 2]);
                 uint32_t ux = static_cast<uint32_t>(screen_x);
-                const bool t1 = obj_mode == 1;
-                submit(ux, color, key, 4, t1, obj_target2);
+                const bool t1 = obj_mode == 1 ||
+                    (blend_enabled(ux) && (first_targets & (1u << 4)) != 0);
+                submit(ux, color, key, 4, t1, obj_target2, obj_mode == 1);
             };
             auto emit_obj = [&](int tex_x, int tex_y, int screen_x) {
                 if (!repeat_native_x) {
@@ -2620,8 +2629,9 @@ void render_scanline_wide_impl(uint8_t* rgb, int y, uint16_t dispcnt,
                 if ((pixel.color & 0x8000) || pixel.priority > 3 ||
                     (!layer_enabled(x, 4) && (authoritative_windows || !g_ws_authored_margin_layers))) continue;
                 submit(x, pixel.color, pixel.priority * 256 + (pixel.order & 127), 4,
-                       pixel.semi_transparent,
-                       (second_targets & (1u << 4)) != 0);
+                       pixel.semi_transparent ||
+                           (blend_enabled(x) && (first_targets & (1u << 4)) != 0),
+                       (second_targets & (1u << 4)) != 0, pixel.semi_transparent);
             }
         }
     }
@@ -2659,7 +2669,7 @@ void render_scanline_wide_impl(uint8_t* rgb, int y, uint16_t dispcnt,
         // EVA=0/EVB=16 is a valid blend (1st target fully fades into the 2nd) â€”
         // the Oak-intro character fade endpoint that previously snapped back to
         // opaque, leaving body/feet (BG2 + semi-transparent OBJ) out of sync.
-        if ((effect == 1 || top[x].layer == 4) &&
+        if ((effect == 1 || top[x].semitransparent_obj) &&
             top[x].target1 && second[x].valid && second[x].target2 &&
             !(top[x].layer == 4 && second[x].layer == 4)) {
             const uint16_t blended = blend_alpha_gba555(
diff --git a/gbarecomp/tests/ppu_smoke/test_main.cpp b/gbarecomp/tests/ppu_smoke/test_main.cpp
index 348a6db..f91494f 100644
--- a/gbarecomp/tests/ppu_smoke/test_main.cpp
+++ b/gbarecomp/tests/ppu_smoke/test_main.cpp
@@ -2162,6 +2162,40 @@ void test_authored_ui_pixels_are_expanded_only() {
 }
 
 int main() {
+    // Opaque OBJ must obey BLDCNT first-target selection for brightness.
+    // Semitransparent OBJ forces alpha, independently of that selection.
+    for (int margin : {0, 24}) {
+        Fixture f;
+        f.ppu.set_view_margins(margin, margin, 0, 0);
+        std::vector<uint8_t> pixels(f.ppu.render_bytes());
+        const uint8_t* object_pixel = pixels.data() + margin * 3;
+        disable_all_objects(f);
+        store16(f.oam.data(), 0);  // opaque 8x8 OBJ at (0,0)
+        std::fill(f.vram.begin() + 0x10000, f.vram.begin() + 0x10020, 0x11);
+        store16(&f.pal[0], 0x7C00);  // blue backdrop
+        store16(&f.pal[0x202], 0x001F);  // red OBJ
+        store16(&f.io[0x52], 0x0808);
+        store16(&f.io[0x54], 8);
+        auto render = [&]() {
+            f.ppu.render(pixels.data(), 0x1000, f.io.data(), f.vram.data(),
+                         f.oam.data(), f.pal.data());
+        };
+        store16(&f.io[0x50], 0x20D0);  // darken OBJ, backdrop second target
+        render();
+        expect_pixel(object_pixel, 132, 0, 0, "opaque OBJ darkens via BLDCNT");
+        store16(&f.io[0x50], 0x2090);  // brighten OBJ
+        render();
+        expect_pixel(object_pixel, 255, 132, 132, "opaque OBJ brightens via BLDCNT");
+        store16(&f.io[0x50], 0x2050);  // alpha: OBJ first, backdrop second
+        render();
+        expect_pixel(object_pixel, 132, 0, 132, "opaque OBJ alpha via BLDCNT");
+        store16(&f.io[0x50], 0x20C0);  // OBJ not a first target
+        render();
+        expect_pixel(object_pixel, 255, 0, 0, "opaque OBJ ignores unselected brightness");
+        store16(f.oam.data(), 0x0400);  // semitransparent OBJ
+        render();
+        expect_pixel(object_pixel, 132, 0, 132, "semitransparent OBJ forces alpha during darken");
+    }
     test_authored_ui_pixels_are_expanded_only();
     test_alpha_native_domain_and_green_precision();
     test_brightness_native_domain_and_green_precision();

"""#

    /// Zero Mission builds before 2026.12.03 draw sprites the old way.
    public static func hasSpriteColourFix(game: Game, version: String) -> Bool {
        game == .zeroMission && !["2026.12.02", "2026.12.02.2", "2026.12.02.3"].contains(version)
    }
}
