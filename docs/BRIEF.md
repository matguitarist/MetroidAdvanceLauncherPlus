# Metroid Advance Launcher Plus

A native Apple silicon Mac launcher that builds, updates and plays the Game Boy Advance Metroids' native
ports, [MetroidFusionRecomp](https://github.com/Zaxaerith/MetroidFusionRecomp) and
[MetroidZeroMissionRecomp](https://github.com/Zaxaerith/MetroidZeroMissionRecomp), from your own ROMs, keeping
saves and settings across versions. Built for one player who wants both to just work on a modern Mac, the way
SM Launcher Plus does for Super Metroid. Zero Mission joined on 2026-12-02 (owner's choice: one app, not two).

App name in the UI: **Metroid Advance Launcher Plus**, the sibling of AM2R Launcher Plus and SM Launcher Plus.
Bundle id: `com.mathieu.metroidadvancelauncherplus`. Folder and package: `MetroidAdvanceLauncherPlus`
(`~/Developer/MetroidAdvanceLauncherPlus`). Owner's choice, 2026-12-02.

## Replaces
Cloning MetroidFusionRecomp with its submodules, swapping in a newer gbarecomp, generating the game
from the ROM, building it with CMake, and keeping saves safe between builds, all by hand. Upstream ships
Windows only.

## Main jobs
1. **Set up once:** pick my ROM, check it's the supported one, and build the game on this Mac from it.
2. **Play:** one big Play button; show the game's log and crash report if it stops.
3. **Tune:** display, sound and controller settings.
4. **Stay current:** see that a newer tested build recipe exists and rebuild in one click, keeping saves
   and settings.

## Data
- **Game:** Fusion or Zero Mission: ROM identity, port, save file, recipe (code, not data).
- **RomSource:** game, path (security-scoped bookmark), SHA-1, validated date. Never copied anywhere else.
- **Profile:** game, name, recipe version, install folder, saves folder, built date, last played, play time.
- **BuildRecipe:** version, MetroidFusionRecomp commit, gbarecomp commit, recomp-ui commit, toml++ commit,
  our patches, tool versions (cmake, ninja, SDL2) with SHA-256. Shipped in the app, newer ones read from
  this repo's releases.
- Settings (not a model): data folder.

## Platforms
Mac first (Swift 6, SwiftUI, SwiftPM, `new-mac-app`), Apple silicon only. Windows and Linux maybe later
(C# Avalonia).

## Shape
One window with a sidebar (a Play page per game, Profiles, Log), macOS 26 or later, Liquid Glass.
Data in `~/Library/Application Support/MetroidAdvanceLauncherPlus`. Needs the internet only to fetch the pinned
sources and tools and check for a new recipe. No accounts.

## How the game gets onto the Mac
Built on the player's Mac, the owner's choice (2026-12-02). The game's code is generated from the ROM,
so nothing ROM-derived is ever published: the launcher fetches the pinned sources, generates and
compiles the game from the player's ROM, and keeps the result in their profile. This is gbarecomp's own
model ("generated code stays in the build tree"). Needs Apple's free Command Line Tools; cmake, ninja,
SDL2 and FreeType come from the launcher (pinned, checked). About a minute on Apple silicon.
No BIOS: gbarecomp's BIOS HLE build needs no firmware image (tested 2026-12-02, research [V]).

## System hooks
None in version one. Later: Game Mode, a CLI for agents.

## Reference
SM Launcher Plus (`~/Developer/SMLauncherPlus`): same flow, same look family; port its code.
AM2R Launcher Plus for the build-on-the-Mac step (it patches the game locally).
Research: `docs/research/recomp.md`.

## Look
Native Mac app with its own accent: Fusion blue (#1257B8, the icon's background), dark first. The app ships no
Nintendo art; the Play page can show the player's own box art and fan art from their front-end's media
folder, read in place (S-043). English and French. _Decided by the agent._

## Not in version one
- Mods: MetroidFusionRecomp doesn't turn on gbarecomp's `.gbamod` support yet.
- Widescreen, HD and filters beyond what the game's own config offers.
- Windows and Linux launcher; a prebuilt download of the game.

## Constraints
- Never ship, upload or download the ROM, a BIOS, any Nintendo art, or code generated from the ROM.
- gbarecomp is PolyForm Noncommercial: Metroid Advance Launcher Plus stays free; credit Zaxaerith, mstan and the
  metroidret decomp, and link the licenses.
- Unofficial and independent, not affiliated with Nintendo or the MetroidFusionRecomp authors.
