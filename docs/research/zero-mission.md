# Metroid Zero Mission on the Mac (2026-12-02)

Feasibility test for adding Zero Mission next to Fusion in this launcher.

- **Port:** [Zaxaerith/MetroidZeroMissionRecomp](https://github.com/Zaxaerith/MetroidZeroMissionRecomp) at 3bf47cd,
  v0.1.0 preview, Windows only, same author and stack as MetroidFusionRecomp (gbarecomp + recomp-ui).
  [metroidret/mzm](https://github.com/metroidret/mzm) is the decompilation it credits; it isn't needed to build.
- **ROM:** Metroid: Zero Mission (USA), game code BMXE, 8 MiB, SHA-1 5de8536afe1f0078ee6fe1089f890e8c7aa0a6e8.
- **Its pin (gbarecomp e772814 + 3 patches) can't run without a BIOS:** the runtime always resolves a BIOS
  file there. Only upstream gbarecomp can, so Zero Mission uses the same 63af0ae as Fusion.
- **On 63af0ae** (with our CMake 4.5.1, Ninja, SDL2 and FreeType from BuildTools):
  - Patches 0002 (headless frame yield) and 0003 (scoped callback codegen) ported by hand:
    `zero-mission/gbarecomp-63af0ae.patch`. 0001 (OBJ colour first target, a PPU accuracy fix) was **ported by hand on 2026-12-03** (`Kit/SpriteColourPatch.swift`, S-045): upstream restructured gba_ppu.cpp, so the port's diff no longer applies; the semi-transparent flag and the BLDCNT first-target rule went into every OBJ submit site, including widescreen margin sprites. Before that, it was **not ported**:
    6 of 8 hunks no longer apply. To do before release; check upstream first.
  - Title changes, `zero-mission/title-no-bios.patch`: `game_launcher_boot.cpp` accepts `--bios-hle` instead of
    requiring a BIOS file; `game.toml` sets `[bios] hle = true, skip_intro = true`; CMakeLists drops the
    bios_recompiled.cpp check.
  - Configure with `-DGBARECOMP_ROOT=<gbarecomp> -DGBARECOMP_BIOS_IMPLEMENTATION=HLE`, link with `-lz`
    (FreeType needs zlib; Fusion's CMake adds it, Zero Mission's doesn't). The ROM must sit in the source root
    as the only `*.gba`: CMake globs it to generate `stack_variants.cpp` (a symlink works).
  - Generator: `gba_recompile --rom <rom> --config game.toml --out generated/cart --max-functions 65536`.
  - Links only macOS libraries and `@rpath/libSDL2-2.0.0.dylib`.
  - Headless with `--bios-hle --no-window`: 600, 7200 and 36000 frames (10 min of game time) exit 0.
    One dispatch miss (0x0806C954, thumb) is bridged by the interpreter; no failure.
  - Windowed: Metal, audio 65536 Hz, the intro plays.
- **Not checked yet:** title screen to New Game by hand, saving at a save station, the save file name
  (`metroid_zero_mission_usa.sav`, 32 KiB SRAM like Fusion).
