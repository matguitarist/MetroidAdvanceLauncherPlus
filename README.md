# Metroid Advance Launcher Plus

A native Apple silicon Mac launcher that builds and plays
[MetroidFusionRecomp](https://github.com/Zaxaerith/MetroidFusionRecomp), a native port of Metroid Fusion,
from your own ROM, right on your Mac.

**[Download Metroid Advance Launcher Plus](https://github.com/matguitarist/MetroidAdvanceLauncherPlus/releases/latest/download/MetroidAdvanceLauncherPlus.dmg)** (macOS 26 or later, Apple silicon)

You need your own copy of Metroid Fusion (USA). Metroid Advance Launcher Plus never downloads, copies or ships
the ROM, a BIOS or any Nintendo art, and includes no game files: it fetches the game's open source code
from GitHub, generates the game from your ROM on your Mac, and compiles it there. No BIOS file is needed.

Building needs Apple's free Command Line Tools; Metroid Advance Launcher Plus offers to install them. It fetches
everything else itself, pinned and checked: CMake and Ninja from their releases, and SDL2 and FreeType built
from source. No Homebrew needed. The first build takes about two minutes.

## Build the launcher

```zsh
./build.sh --open     # builds, signs and installs ~/Applications/MetroidAdvanceLauncherPlus.app
swift test            # unit tests
```

## Credits and license

Metroid Advance Launcher Plus is MIT licensed (see `LICENSE`).

[MetroidFusionRecomp](https://github.com/Zaxaerith/MetroidFusionRecomp) is by Zaxaerith (MIT for its own
files), built on the [gbarecomp](https://github.com/mstan/gbarecomp) framework by mstan, which is under the
[PolyForm Noncommercial License 1.0.0](https://polyformproject.org/licenses/noncommercial/1.0.0/).
It draws on the [Metroid Fusion decompilation](https://github.com/metroidret/mf). Metroid Advance Launcher Plus
stays free.

Unofficial and independent: not affiliated with Nintendo or the authors of these projects.
