import Foundation

extension BuildRecipe {
    /// Controller buttons from input.ini (S-012): gbarecomp can read them, but only with the in-game
    /// menu's recomp-ui root, which neither title sets, and recomp-ui at its pin has no Game Boy Advance
    /// table. This adds the table (our own, MIT) and turns the reading on without the menu.
    static let controllerMapping = #"""
diff --git a/gbarecomp/CMakeLists.txt b/gbarecomp/CMakeLists.txt
--- a/gbarecomp/CMakeLists.txt
+++ b/gbarecomp/CMakeLists.txt
@@ -613,6 +613,12 @@ endif()
 if(EMSCRIPTEN AND GBARECOMP_RUNTIME_UI_ROOT)
     message(FATAL_ERROR "The SDL_Renderer2 runtime UI is unavailable on wasm; use the HTML host controls")
 endif()
+# Metroid Advance Launcher Plus: controller buttons from input.ini, without the in-game menu.
+if(NOT GBARECOMP_RUNTIME_UI_ROOT AND GBARECOMP_SDL2_OK AND RECOMP_UI_ROOT AND
+   EXISTS "${RECOMP_UI_ROOT}/src/consoles/gba/gba_pad_binds.h")
+    target_include_directories(gbarecomp_runtime PRIVATE "${RECOMP_UI_ROOT}/src")
+    target_compile_definitions(gbarecomp_runtime PRIVATE GBARECOMP_GBA_PAD_BINDS=1)
+endif()
 if(GBARECOMP_WEB_HOST)
     target_sources(gbarecomp_runtime PRIVATE src/runtime/host_window_web.cpp)
     target_compile_definitions(gbarecomp_runtime PUBLIC GBARECOMP_WEB_HOST=1)
diff --git a/recomp-ui/src/consoles/gba/gba_pad_binds.h b/recomp-ui/src/consoles/gba/gba_pad_binds.h
new file mode 100644
--- /dev/null
+++ b/recomp-ui/src/consoles/gba/gba_pad_binds.h
@@ -0,0 +1,40 @@
+// consoles/gba/gba_pad_binds.h — the Game Boy Advance shape of the shared per-GUID input.ini store.
+// Written by Metroid Advance Launcher Plus (MIT), so gbarecomp's host_window can read controller
+// buttons from input.ini (GBARECOMP_GBA_PAD_BINDS). The table is in GBA KEYINPUT bit order; entries
+// 10 to 19 are a second source for each button, so the left stick moves as well as the d-pad.
+
+#ifndef RUI_CONSOLE_GBA_PAD_BINDS_H
+#define RUI_CONSOLE_GBA_PAD_BINDS_H
+
+#include "../../common/pad_binds.h"
+
+static const char* const kRuiGbaPadKeyNames[20] = {
+    "a", "b", "select", "start", "right", "left", "up", "down", "r", "l",
+    "a2", "b2", "select2", "start2", "right2", "left2", "up2", "down2", "r2", "l2",
+};
+
+static const char* const kRuiGbaPadDefaults[20] = {
+    "a", "b", "back", "start", "dpright", "dpleft", "dpup", "dpdown", "rightshoulder", "leftshoulder",
+    "none", "none", "none", "none", "leftx+", "leftx-", "lefty-", "lefty+", "none", "none",
+};
+
+/* KEYINPUT bit of each of the first ten entries; host_window takes entry i to bit [i % 10]. */
+static const int kRuiGbaKeyBits[10] = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9 };
+
+static const char kRuiGbaPadSeed[] =
+    "; Game Boy Advance controller mapping. A button is pressed when any listed\n"
+    "; source is. Per-device overrides live in [mapping.<guid>].\n\n";
+
+static const RuiPadSpec kRuiGbaPadSpec = {
+    kRuiGbaPadKeyNames,
+    kRuiGbaPadDefaults,
+    20,
+    4,              /* right, left, up, down */
+    30,             /* deadzone, percent */
+    0,
+    kRuiGbaPadSeed,
+    0,
+    4,              /* the d-pad starts at entry 4 */
+};
+
+#endif

"""#

    /// Builds from recipes before 2026.12.02.2 have the controller's buttons fixed.
    public static func hasControllerMapping(version: String) -> Bool {
        !["2026.12.02"].contains(version)
    }
}
