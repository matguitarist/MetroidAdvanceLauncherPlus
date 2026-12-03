# Metroid Advance Launcher Plus

A native Apple silicon Mac launcher that builds and plays the native ports of the two Game Boy Advance
Metroids, [MetroidFusionRecomp](https://github.com/Zaxaerith/MetroidFusionRecomp) and
[MetroidZeroMissionRecomp](https://github.com/Zaxaerith/MetroidZeroMissionRecomp), from your own ROMs,
right on your Mac.

**[Download Metroid Advance Launcher Plus](https://github.com/matguitarist/MetroidAdvanceLauncherPlus/releases/latest/download/MetroidAdvanceLauncherPlus.dmg)** (macOS 26 or later, Apple silicon)

You need your own copy of Metroid Fusion (USA), Metroid: Zero Mission (USA), or both. Metroid Advance
Launcher Plus never downloads, copies or ships a ROM, a BIOS or any Nintendo art, and includes no game files:
it fetches each game's open source code from GitHub, generates the game from your ROM on your Mac, and
compiles it there. No BIOS file is needed.

Building needs Apple's free Command Line Tools; Metroid Advance Launcher Plus offers to install them. It fetches
everything else itself, pinned and checked: CMake and Ninja from their releases, and SDL2 and FreeType built
from source. No Homebrew needed. A first build takes about three minutes.

## Build the launcher

```zsh
./build.sh --open     # builds, signs and installs ~/Applications/MetroidAdvanceLauncherPlus.app
swift test            # unit tests
```

## Credits and license

Metroid Advance Launcher Plus is MIT licensed (see `LICENSE`).

[MetroidFusionRecomp](https://github.com/Zaxaerith/MetroidFusionRecomp) and
[MetroidZeroMissionRecomp](https://github.com/Zaxaerith/MetroidZeroMissionRecomp) are by Zaxaerith (MIT for
their own files), built on the [gbarecomp](https://github.com/mstan/gbarecomp) framework by mstan, which is
under the [PolyForm Noncommercial License 1.0.0](https://polyformproject.org/licenses/noncommercial/1.0.0/).
They draw on the [Metroid Fusion](https://github.com/metroidret/mf) and
[Metroid Zero Mission](https://github.com/metroidret/mzm) decompilations. Metroid Advance Launcher Plus
stays free.

Each build also uses [recomp-ui](https://github.com/mstan/recomp-ui) and gbarecomp's shared cores by mstan,
[rbengine](https://github.com/RetroPortingToolKit/rbengine) and
[recomp-net](https://github.com/RetroPortingToolKit/recomp-net), and [toml++](https://github.com/marzer/tomlplusplus)
(MIT). The game is linked with [SDL2](https://github.com/libsdl-org/SDL) (zlib license) and
[FreeType](https://github.com/freetype/freetype) (FreeType License), built from source on your Mac. The picture
effects are our own, from [ShaderKit](https://github.com/matguitarist/ShaderKit) (MIT). Every source is pinned
to a commit; Settings › General › About lists them.

Zero Mission's Clearer music and low-energy beep switches follow two optional patches from ShadowOne333's
[Metroid Zero Mission Redux](https://github.com/ShadowOne333/Metroid-Zero-Mission-Redux), reimplemented as our
own hooks; no Redux code is used.

Unofficial and independent: not affiliated with Nintendo or the authors of these projects.
