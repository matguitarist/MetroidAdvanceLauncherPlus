# Fix log

Bugs fixed here, newest first, each with the rule it teaches.

## 2026-12-02 SDL2 failed to build in the player's data folder, with no details

- **Seen:** Build Game stopped at "Building SDL2 failed" on the owner's Mac; the self-test passed.
- **Cause:** building happened in `~/Library/Application Support/MetroidAdvanceLauncherPlus/Tools`. SDL2's install
  can't find its own `libSDL2.dylib` link when the build folder's path has a space. The self-test's data is in
  `/tmp`, so it never had one. The log was empty because the tools ran with `stdout: .discard`, and ProcessKit's
  `onLine` only sees captured output, so stderr merged into a discarded stdout was lost too (the compile
  progress bar never moved either).
- **Fix:** building moved to `~/Library/Caches/MetroidAdvanceLauncherPlus` (a temporary folder when that path has a
  space), and a build refuses a path with a space before it starts. Tools run with `stdout: .capture`.
- **Rule:** run every build-tool pipeline from a path with a space in a test before shipping it, and never
  `.discard` stdout when `onLine` should see the lines.
- **Other apps:** SM Launcher Plus runs no build tools. Check any app that runs CMake or make in Application Support.
