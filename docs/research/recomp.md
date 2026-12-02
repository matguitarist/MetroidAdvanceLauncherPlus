# MetroidFusionRecomp on macOS — findings (2026-12-02)

Tested in a scratch checkout on this Mac (Apple silicon, Apple clang, Homebrew cmake, ninja, SDL2).
[V] verified here, [K] known from upstream docs, [U] still to check.

## The pieces
- **MetroidFusionRecomp** (Zaxaerith, MIT for its own files): the title project. One release,
  `v0.1.0-preview` (2026-10-02), Windows x64 only; no commits since. Pin tested: `fba4e71d75be0f072d6af7b5e8c26d16b4a1e1be`.
- **gbarecomp** (mstan, PolyForm Noncommercial 1.0.0): the engine, very active. Tested:
  `63af0aecbd9bf644d1a1c006c1d82bbc6ea9ea71` (upstream HEAD on 2026-12-02).
- **recomp-ui** (mstan): the in-game Dear ImGui launcher. Tested: `6374aae201b930c97425718249f5d39b2275ca13` (the title's pin).
- **metroidret/mf**: the decomp, used only as the source of symbol names (already in `symbols/`).
  Not a base to build on ("not shiftable").

## Decisions
- [V] The title's Windows PowerShell steps run as plain commands on macOS with no source change:
  build `gba_recompile`, generate `generated/cart` from the ROM (8 shards, ~140 MB, 2 s), configure and
  build `MetroidFusionRecomp` (17 s at `-j 10`). Result: arm64 executable, links SDL2, OpenGL, FreeType.
- [V] **Use current gbarecomp, not the title's pin.** The preview pin (`e3c834d`) aborts about a minute
  into play ("generated call-return stack overflow" in an hblank callback), with or without
  `GBARECOMP_PRESENT_IN_PLACE=0`. Upstream HEAD is FULLY_STATIC (0 interpreted instructions over 12,000
  frames), runs ~1,500 frames per second headless, and the owner played past the first save room.
- [V] **No BIOS.** Configure with `-DGBARECOMP_BIOS_IMPLEMENTATION=HLE` and an empty
  `GBARECOMP_GENERATED_BIOS_DIR`, run with `--bios-hle`. Needs one patch: the title's CMakeLists.txt
  refuses to configure without `generated/bios/bios_recompiled.cpp`; drop that half of the check.
  Saving and loading work; the GBA boot logo is skipped. Online play would need the real BIOS [K].
- [V] ez-me/gba-bios (Normmatt's replacement, GPL-2.0) is not needed; gbarecomp's docs call it a
  reference, not a substitute.
- [V] The ROM: Metroid Fusion (USA), 8 MiB, SHA-1 `ca33f4348c2c05dd330d37b97e2c5a69531dfe87`, header code
  `AMTE`. The owner's RetroArch `.srm` (32 KiB) loads as the game's save as is.
- [V] Run: `MetroidFusionRecomp --rom <rom> --bios-hle --save <file> --no-launcher` goes straight to the
  game. `--no-window --frames N --dump-png <file>` gives a headless smoke test for self-tests.
- [V] Controller Turbo (held = uncapped frame rate) is on a hotkey; the owner's R trigger reached it.
- [K] The engine reads `config.ini`, `keybinds.ini` beside the executable, writes `rom.cfg`, and
  `diagnostics/`. [U] Which keys the Fusion build honors (S-010 to S-012).
- [K] gbarecomp's `tools/build_game.py` is the upstream one-shot build, but needs Python 3.11 and
  assumes Windows defaults; the launcher drives CMake directly (two configure + build steps).
- [K] Mods: gbarecomp supports `.gbamod` packages per title (`GBARECOMP_ENABLE_MODS`), off in this title.
- [U] Release profile (`-O3`) build time on the player's Mac, and whether the first build should be
  quick (`-O1`) then upgraded.
- [U] Smallest toolchain to fetch: cmake from cmake.org (universal tarball) vs. a minimal build; ninja
  and SDL2/FreeType as arm64 dylibs inside the app.
