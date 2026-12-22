# Metroid Advance Launcher Plus

A native Apple silicon Mac launcher in SwiftUI that builds the Game Boy Advance Metroids' native ports,
MetroidFusionRecomp and MetroidZeroMissionRecomp, on the player's own Mac from their own ROMs, then plays
them, keeping saves across profiles. The third sibling of AM2R Launcher Plus and SM Launcher Plus.
Renamed from Fusion Launcher Plus on 2026-12-02 when Zero Mission joined.

Shared rules for my Mac apps (build and check, design rules, skills, git):
@~/.claude/mac-app-conventions.md

Shared rules for how every project is laid out and named:
@~/.claude/project-layout.md

## Layout

- `Sources/MetroidAdvanceLauncherPlus/` the app. `App.swift` has the window, menus, and the database location.
- `Sources/MetroidAdvanceLauncherPlusKit/` what's Metroid's: the two games (`Model.swift`), their recipes, the Zero Mission
  patches and the credits. Tests in `Tests/MetroidAdvanceLauncherPlusKitTests/`.
- GBALauncherKit (matguitarist/GBALauncherKit, ~/Developer/GBALauncherKit) everything a GBA launcher shares: ROM check, building with
  gbarecomp, profiles and saves, the game's settings files, the shared patches. `Game` is data there, so
  a switch over games needs a default. Change shared code there and run its `swift test`, then this app's checks.
- `Package.swift` a Swift package. There is no Xcode project.
- `build.sh` builds, signs, and installs `~/Applications/MetroidAdvanceLauncherPlus.app`.
- Release: `tools/release.sh <version>` (settings in `release.conf`, version in `Info.plist.in`). Use the mac-release skill.
- `Icon/AppIcon.icon` the app icon, an Icon Composer file (JSON plus SVG layers). `build.sh` compiles it with `tools/make_icon.sh`; `tools/icon_review.sh` renders every look into one PNG.
- `docs/` the brief, the screen index, and the user stories, when they exist.

## Start from SM Launcher Plus

`~/Developer/SMLauncherPlus` has the same flow and most of this code came from it. Before you code a
story, read its version there, then port and rename rather than write new code. What differs here:

- **Two games, one flow.** `Kit/Model.swift`'s `Game` holds what differs (ROM, port, save file, recipe);
  everything else is shared. Each game has its own Play page, ROM and profiles. Zero Mission's recipe
  and patches are in `Kit/BuildRecipe.swift` and `Kit/ZeroMissionPatches.swift` (docs/research/zero-mission.md).
- **Built, not downloaded.** Upstream ships Windows only, and code generated from the ROM may never be
  published, so `Kit/GameBuilder.swift` builds the game on the player's Mac from `Kit/BuildRecipe.swift`
  (every source pinned to a commit, plus the patches). Bump the recipe's `version` when a pin changes.
- **gbarecomp upstream, not the title's pin.** The pin MetroidFusionRecomp names crashes about a minute
  in ("generated call-return stack overflow"); upstream 63af0ae runs FULLY_STATIC. See `docs/research/recomp.md`.
- **No BIOS.** Configure with `-DGBARECOMP_BIOS_IMPLEMENTATION=HLE` and an empty generated BIOS folder,
  run with `--bios-hle`; the recipe's `no-bios-check` patch drops the title's bios_recompiled.cpp check.
- **Settings per profile.** Display, Sound and Controls write the game's own config.ini, keybinds.ini and
  input.ini (`Kit/GameSettings.swift`, `Kit/Controls.swift`). Effects are our own Metal effects from
  ShaderKit (matguitarist/ShaderKit), kept in effect.ini and passed to the game
  as GBARECOMP_METAL_EFFECT by our metal-effects patch (`Kit/MetalEffectsPatch.swift`). Controller buttons
  and effects need a build from recipe 2026.12.02.3; older profiles show the Rebuild banner. Zero Mission's
  Clearer music and low-energy beep switches (S-046, `Kit/ZeroMissionOptionsPatch.swift`) are gbarecomp
  function-entry hooks read from MZM_MUSIC_21KHZ and MZM_QUIET_LOW_HEALTH; its Enhanced sound never works
  (the game's sound driver isn't MP2K), so its Sound tab shows them instead.
- **RetroAchievements** (S-048) come from AchievementsKit (matguitarist/AchievementsKit, shared with Attic): sign-in in
  Settings › General, each game's unlocks under Play. Softcore only (the owner's decision); test runs keep the
  account in memory and never reach the site. Earning achievements in game needs rcheevos in gbarecomp (later).
- **No mods, game updates or roll back** yet (M3 in `docs/STORIES.md`). The game's own launcher UI is
  skipped with `--no-launcher`.
- **The ROMs** are .gba files checked by size, GBA header (game code AMTE or BMXE) and SHA-1.

`Kit/` means `Sources/MetroidAdvanceLauncherPlusKit/`; the rest is in `Sources/MetroidAdvanceLauncherPlus/`. SM's
`docs/FIXLOG.md` lists bugs already fixed there; don't bring them back.

## Checks specific to this app

- `APP_SNAPSHOT_EFFECT=handheld-colors APP_SNAPSHOT_PAGES=settings tools/snap.sh` shows Settings › Effects with that effect.
- `APP_SNAPSHOT_MIN=1 tools/snap.sh` shoots the window at its smallest size.
- `APP_SNAPSHOT_CONTROLLER="Pro Controller;Stadia Controller" tools/snap.sh` shows Settings › Controls as with those
  controllers connected, the first in use (ControllerKit guesses the family from the name); empty for none.
  `APP_SNAPSHOT_PRESSED=right,l1` holds buttons down.
- `FUSION_ROM_PATH=<rom> ZERO_MISSION_ROM_PATH=<rom> APP_SELFTEST_BUILD=1 tools/selftest.sh` builds each
  game whose ROM is given for real (about three minutes each, needs the network) and plays 300 frames headless.
- Never test against the real database, `~/Library/Application Support/MetroidAdvanceLauncherPlus/MetroidAdvanceLauncherPlus.store`.
- Never copy, ship, upload or download the ROM, a BIOS, any Nintendo art, or code generated from the
  ROM. The player's ROM is read where it is. A ROM in a .zip or .7z is unpacked into a private temp
  folder (mode 700) for the build or the run and deleted after; a plain .gba is passed in place.
  The build's generated sources stay in the builds folder on the player's Mac and are removed after.
- Building needs only the Command Line Tools. `Kit/BuildTools.swift` downloads CMake and Ninja (SHA-256
  pinned) and builds SDL2 and FreeType from pinned commits into `<data>/Tools/`. The game must load only
  macOS's libraries and the SDL2 beside it (`GameBuilder.checkLinks`); never point a build at Homebrew.
