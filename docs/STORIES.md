# Metroid Advance Launcher Plus — Stories

Source: `docs/BRIEF.md`, `docs/research/recomp.md`. No reference screenshots; `Screens:` names the
snapshot pages that show each story. Thimble tasks live in "Metroid Advance Launcher Plus Roadmap"; their notes
start with `Story: S-xxx`. Each story starts from SM Launcher Plus's story of the same job
(`~/Developer/SMLauncherPlus`); port and rename its code.

Snapshot pages: `welcome`, `welcome-checking`, `welcome-error`, `tools-needed`, `build-progress`,
`build-failed`, `play`, `play-running`, `play-failed`, `log-sheet`, `update-banner`,
`settings-display`, `settings-sound`, `settings-controls`, `settings-general`, `profiles`,
`profiles-delete`, `saves`.

## M1 Build and play (0.1.0)

### S-001 Pick my Metroid Fusion ROM
As the player, on first launch I drop my ROM onto the welcome page, or click Choose…, and Fusion
Launcher Plus checks that it's the supported one.
Screens: welcome, welcome-checking, welcome-error
Acceptance:
- [unit] A file of 8,388,608 bytes with SHA-1 `ca33f434…fe87` and header code `AMTE` is accepted;
  anything else is rejected with the reason (wrong size, other region, patched ROM, not a ROM).
- [unit] A `.zip` or `.7z` holding one `.gba` is checked without unpacking to disk (ArchiveKit).
- [snap] Checking shows a spinner; a wrong file shows the reason inline with Choose Another….
- [self] The ROM is kept as a security-scoped bookmark and survives a restart; it's never copied.
UX:
- Flow: first launch -> welcome page with drop zone -> drop or Choose… (⌘O, open panel filtered to .gba, .zip, .7z) -> "Checking your ROM…" -> accepted: checkmark, "Metroid Fusion (USA) found", Build Game button focused. Way back: Choose Another….
- Surface: the welcome page fills the window until a profile exists; no sheet.
- States: empty "Play Metroid Fusion natively on this Mac. Drop your ROM here, or choose it."; loading "Checking your ROM…"; error inline: "This ROM isn't the supported version. Metroid Advance Launcher Plus needs Metroid Fusion (USA)." / "This ROM has been patched. Use an unmodified copy."; done: checkmark + file name (middle-truncated, full path in tooltip).
- Words: "Choose…", "Choose Another…", "Build Game"; note under the zone: "Your ROM stays where it is. Nothing is uploaded."
- Access: the drop zone is a button ("Choose your ROM"); status changes are announced; the error has an icon and words, not only red.
Status: done (checked 2026-12-03; unit tests for size, SHA-1, header and archives; the self-test accepts both ROMs, keeps the bookmark across a restart and never copies them; welcome snapshots)

### S-002 Get the build tools
As the player, before the first build Metroid Advance Launcher Plus checks for Apple's Command Line Tools and
fetches the rest of what the build needs.
Screens: tools-needed, build-progress
Depends: S-001
Acceptance:
- [unit] `xcode-select -p` and `clang --version` decide whether the Command Line Tools are there.
- [self] Missing tools show a page with Install Command Line Tools, which runs `xcode-select --install`
  and rechecks when the app comes back to the front.
- [unit] cmake and ninja come from the recipe's pinned URLs with SHA-256 checked before use
  (DownloadKit) and are kept in `Tools/<name>-<version>/`; SDL2 and FreeType ship inside the app.
- [unit] A verified tool already in `Tools/` is reused; a mismatch deletes it and says so.
UX:
- Flow: Build Game -> tools missing -> "Metroid Advance Launcher Plus needs Apple's Command Line Tools to build the game." Install Command Line Tools -> macOS's installer -> back -> recheck -> build continues.
- Surface: a page in place of the welcome page (a step the player must take), not an alert.
- States: checking; missing; installing ("Finish the installation in the window macOS opened."); ready.
- Words: "Install Command Line Tools", "Check Again"; help line: "Free from Apple, about 1 GB, installed once."
- Access: the page's main button is the default; state changes announced.
Status: done (2026-12-02; SDL2 and FreeType are built from pinned source rather than shipped in the app)

### S-003 Build the game from my ROM
As the player, Metroid Advance Launcher Plus fetches the pinned sources, generates the game from my ROM and
compiles it, showing each step.
Screens: build-progress, build-failed
Depends: S-002
Acceptance:
- [unit] Sources are fetched at the recipe's exact commits (MetroidFusionRecomp, gbarecomp and its
  three submodules, recomp-ui, toml++) into `Sources/<recipe>/` and their commits checked.
- [unit] Our patches (`patches/`, starting with the BIOS check in CMakeLists.txt) apply cleanly or the
  build stops with the reason.
- [unit] The build runs `gba_recompile` on the ROM, then CMake with `GBARECOMP_BIOS_IMPLEMENTATION=HLE`
  and an empty BIOS folder; no BIOS is asked for or read.
- [self] On this Mac a clean build finishes and the game passes a headless smoke run
  (`--no-window --frames 600`, exit 0, FULLY_STATIC).
- [unit] Generated sources and build files stay under the profile's `build/`; nothing is uploaded.
- [snap] Progress lists steps with a bar for the compile; a failure shows the step, the last lines of
  the log, Show Log and Try Again.
UX:
- Flow: Build Game -> build progress page with steps "Getting the sources", "Generating the game from your ROM", "Compiling (about a minute)", "Checking the game" -> checkmarks -> S-004. Way back: Cancel (stops the processes, removes partial files, returns to the welcome page).
- Surface: the progress page replaces the welcome page (a task the player watches).
- States: determinate bar on Compiling ("Compiling — 96 of 138"); offline: "Unable to reach GitHub. Check your connection, then try again."; failed: step name + reason, Show Log, Try Again.
- Words: "Cancel", "Try Again", "Show Log".
- Access: the bar has a label and value; step changes announced; Escape = Cancel.
Status: done (checked 2026-12-03; the self-test builds both games from pinned commits with our patches and plays 300 frames; the generated code is removed after)

### S-004 Make a playable profile
As the player, the built game goes into a profile with its own saves and settings.
Screens: build-progress, play
Depends: S-003
Acceptance:
- [unit] The executable and its `assets/` are copied to `Profiles/<id>/game/`; `profile.json` records the
  recipe version, built date and the ROM's SHA-1.
- [self] The game runs from the profile with no quarantine flag and no Gatekeeper prompt.
- [self] The build folder is removed after success. (Keep Build Files dropped 2026-12-03: code generated from the ROM never stays on disk.)
UX:
- Flow: last build step -> the window switches to the Play page with the new profile selected.
- Surface: no extra screen; failure stays on the progress page.
- States: error: "Metroid Advance Launcher Plus couldn't set up the game. <reason>" with Try Again and Show Log.
- Words: profile default name "Metroid Fusion".
- Access: focus moves to Play.
Status: done (checked 2026-12-03; the self-test checks profile.json, no quarantine flag, only macOS and SDL2 libraries, and the build folder removed)

### S-005 Play
As the player, I press Play and the game starts with my ROM, straight into the game.
Screens: play, play-running
Depends: S-004
Acceptance:
- [unit] The launch command is `--rom <rom> --bios-hle --save <profile>/saves/metroid_fusion_usa.sav
  --no-launcher`, run from the profile's `game/` folder.
- [self] A ROM in a `.zip` or `.7z` is unpacked at Play into a private temp folder (mode 700) and
  deleted when the game quits; leftovers are removed at the next launch (as in SM Launcher Plus).
- [snap] While running, Play becomes "Playing…" with a Stop button and a running timer.
- [self] Play time and last played are saved when the game exits.
UX:
- Flow: Play page -> Play (Return) -> Metroid Advance Launcher Plus stays open beside the game; button shows "Playing…" -> game exits -> back to Play. Way back: Stop asks "Stop the game? Progress since your last save is lost." (Stop / Keep Playing).
- Surface: Play page: header art, profile name, recipe version, last played, big Play button.
- States: running; ROM missing: "Your ROM moved. Choose it again." with Choose….
- Words: "Play", "Playing…", "Stop".
- Access: Play is the default button; ⌘R also plays.
Status: done (checked 2026-12-03; the self-test plays 300 frames, unpacks a zipped ROM privately and deletes it, saves play time; play-running snapshot)

### S-006 Bring my save from RetroArch or another emulator
As the player, I import a Metroid Fusion save (`.srm` or `.sav`, 32 KiB) into a profile.
Screens: saves
Depends: S-004
Acceptance:
- [unit] A 32,768-byte file is accepted; other sizes are refused with the reason.
- [unit] The current save is backed up first (S-033's format), then replaced.
- [live] The owner's RetroArch `.srm` loads in game (checked by hand 2026-12-02).
UX:
- Flow: Profiles or Play › Saves… -> Import Save… -> open panel (.srm, .sav) -> "Replace this profile's save? A backup is made first." (Replace / Cancel) -> done.
- Surface: a confirmation alert (it replaces data); the rest inline in the saves sheet.
- Words: "Import Save…", "Replace".
Status: done (checked 2026-12-03; unit tests for size and backup; the owner loaded a RetroArch save by hand on 2026-12-02)

### S-007 See why the game stopped
As the player, when the game quits with an error Metroid Advance Launcher Plus tells me and shows the log.
Screens: play-failed, log-sheet
Depends: S-005
Acceptance:
- [unit] An exit code other than 0 (134 is an abort) counts as a failure; the last stderr lines are kept.
- [snap] The Play page shows "The game stopped unexpectedly" with Show Log and Report a Problem.
- [self] Report a Problem zips the session log, `diagnostics/`, `recomp_coverage_AMTE.json` and the
  crash report (never the ROM or generated sources) and reveals the zip in Finder.
UX:
- Flow: game exits with error -> inline banner on Play -> Show Log opens the log sheet (LogKit viewer) -> Close. Report a Problem -> zip saved to Desktop and revealed.
- Surface: banner inline (not an alert); log in a sheet.
- States: no log: "The game left no log."
- Words: "Show Log", "Report a Problem", "Close".
- Access: banner announced; the log sheet is searchable with ⌘F.
Status: done (checked 2026-12-03; the self-test shows the failure banner, Show Log, and Report a Problem without the ROM; play-failed snapshot)

### S-008 Bundle nothing, credit everything
As the player, About and the README credit MetroidFusionRecomp, gbarecomp, recomp-ui and the
metroidret decomp with their licenses, and say Metroid Advance Launcher Plus ships no game files.
Screens: settings-general
Acceptance:
- [self] About shows the recipe version and its commits, linking to each project and license.
- [manual] README and README.fr.md say the ROM, a BIOS, Nintendo art and code generated from the ROM
  are never included or uploaded.
Status: done (2026-12-03; About lists each pinned source with its commit link, credits SDL2, FreeType, recomp-ui, toml++ and ShaderKit; README and README.fr.md say no ROM, BIOS, Nintendo art or generated code is included; unit test for the sources)

## M1b Two games (0.1.0)

Zero Mission joins Fusion (owner's choice, 2026-12-02; research: `docs/research/zero-mission.md`).
Each game keeps its own ROM, recipe and profiles; the app's flow stays the same for both.

### S-040 Either ROM is recognised
As the player, I drop my Metroid Fusion or Metroid Zero Mission ROM and the launcher knows which game it is.
Screens: welcome, welcome-error
Acceptance:
- [unit] `Game` lists both games with name, game code, size, SHA-1, save file and recipe; Fusion is AMTE
  ca33f434…, Zero Mission is BMXE 5de8536a….
- [unit] `ROMCheck` returns the game with the ROM; another region of either game is `otherVersion`, a
  changed one `patched`, both naming the game.
- [self] Each game remembers its own ROM.
UX:
- Words: welcome title "Play Metroid Fusion and Zero Mission on This Mac"; found: "Metroid: Zero Mission (USA) found".
- States: a ROM of the game whose page is open is checked there; the other game's ROM goes to that game's page.
Status: done (2026-12-02; unit tests and the self-test with both ROMs)

### S-041 Build Zero Mission
As the player, Build Game on Zero Mission's page builds MetroidZeroMissionRecomp from my ROM, without a BIOS.
Screens: build-progress
Depends: S-040
Acceptance:
- [unit] The recipe pins MetroidZeroMissionRecomp 3bf47cd and the same gbarecomp, cores, recomp-ui and toml++
  as Fusion, with our patches: the scoped frame yield and callback codegen on gbarecomp, and no BIOS
  on the title (`game_launcher_boot.cpp`, `game.toml` with HLE and no intro, the CMake BIOS check).
- [unit] Each recipe says its executable, generator arguments and whether the ROM must sit in the source
  folder (Zero Mission's CMake reads it there; a link, removed after the build).
- [self] `ZERO_MISSION_ROM_PATH=<rom> APP_SELFTEST_BUILD=1 tools/selftest.sh` builds it and plays 600
  frames headless, exit 0, linking only macOS and SDL2.
Status: done (2026-12-02; the self-test builds it and plays 300 frames)

### S-042 One page per game
As the player, the sidebar lists Metroid Fusion and Metroid Zero Mission; each page builds or plays that game.
Screens: play, welcome, profiles
Depends: S-040
Acceptance:
- [unit] A profile records its game; profiles made before this story are Fusion.
- [self] Play on a game's page runs that game's newest profile with its own save file.
- [snap] Profiles lists both games' profiles, each with its game's name.
UX:
- Surface: sidebar section "Games" (the two games), then Profiles and Log. ⌘1 and ⌘2 open the games.
- Words: page titles are the game names; default profile names "Metroid Fusion", "Metroid Zero Mission".
Status: done (2026-12-02; snapshots light and dark, grid and layout checks pass)

### S-043 My game art, read where it is
As the player, the launcher shows the box art, logo and fan art I already have for each game, from my
emulation front-end's media folder, without copying it.
Screens: play
Depends: S-042
Acceptance:
- [unit] `GameArt` finds a game's files in a media folder by the ROM's file name, then by the game's
  No-Intro names: `<root>/<fanart|logos|2dboxes|covers|marquees|screenshots|manuals>/<name>.<png|jpg|heic|pdf>`.
- [unit] It looks in `~/Emulation/Media/gba`, `~/ES-DE/downloaded_media/gba` and RetroArch's
  `thumbnails/Nintendo - Game Boy Advance`; Settings › General can choose another folder or turn art off.
- [snap] With art, the Play page shows the fan art as a backdrop, the logo instead of the title, and
  Manual opens the PDF; without art it looks as before. Snapshots use our own placeholder images.
- [manual] No art file is copied into the data folder, the app, the repo or a report.
Status: done (2026-12-02; self-test finds the placeholder art, copies nothing, turns off; snapshots)

### S-044 Bring my emulator save in one click
As the player, Import Save suggests the save my emulator already has for this game.
Screens: saves
Depends: S-006, S-042
Acceptance:
- [unit] It looks for `<rom name>.srm` or `.sav` next to the ROM, in `~/Emulation/Saves/gba` and in RetroArch's saves.
- [self] Choosing it backs up the profile's save, then replaces it (S-006).
Status: done (2026-12-02; self-test offers and imports an emulator save after a backup, refuses a wrong size)

### S-045 Zero Mission's sprite colours
As the player, Zero Mission's semi-transparent sprites look as on a GBA: our gbarecomp patch carries the
port's `0001-obj-color-first-target` fix.
Depends: S-041
Acceptance:
- [unit] The patch applies to the pinned gbarecomp.
- [manual] Owner compares a scene with alpha-blended sprites to mGBA.
Status: done in part (2026-12-03; hand-ported to gbarecomp 63af0ae as the obj-color-first-target patch, Zero Mission recipe 2026.12.03; gbarecomp's ppu_smoke tests pass with the port's new test, which fails without the fix; no other gbarecomp test changes; the self-test builds and plays Zero Mission. Waits for the owner's comparison with mGBA)

### S-046 Zero Mission's sound switches
As the player, I turn off Zero Mission's low-energy beep and mix its music at 21 kHz in Settings › Sound.
Screens: settings-sound
Depends: S-011
Acceptance:
- [unit] The switches are kept in config.ini's [Launcher] and reach the game as MZM_QUIET_LOW_HEALTH and MZM_MUSIC_21KHZ; both start off.
- [unit] Only Zero Mission's recipe carries the zero-mission-options patch; it changes data only (33 instrument bytes, in memory), never the cartridge file.
- [self] A Zero Mission build with the patch plays with both switches on.
- [live] With Clearer music on, the intro keeps its pitch and loses about half its stair-step noise above 6.7 kHz (measured 2026-12-03).
- [manual] The owner hears no beep at low energy, and the music sounds right across a few areas.
Status: done in part (2026-12-03; Zero Mission recipe 2026.12.03.1. Waits for the owner's listen)

### S-048 See my RetroAchievements
As the player, I sign in to RetroAchievements once and each game's page shows my unlocks, with the list a click away.
Screens: settings-general, play-achievements, achievements-sheet
Depends: S-005
Acceptance:
- [unit] Sign-in, the requests and the ROM hash come from AchievementsKit (matguitarist/AchievementsKit), shared with Attic; each game's hash is the MD5 of its one accepted ROM.
- [self] A test run starts signed out, keeps any account in memory only and never reaches retroachievements.org; Sign Out forgets the account and the achievements.
- [snap] Under Play: "2 of 5 achievements · 15 of 100 points"; the list shows unlocked ones first, with their badges.
- [live] Fusion's and Zero Mission's hashes resolve to games 785 and 534 (checked 2026-12-03).
- [manual] The owner signs in with their account and sees their real unlocks.
Status: done in part (2026-12-03; softcore only. Earning achievements while playing needs rcheevos inside the game, a later story)

### S-046 Play Zero Mission to a save station (owner)
Acceptance:
- [manual] New game, play to the first save station, save, quit, start again: the save loads.
Status: done (2026-12-02; the owner played to a save station)

## M2 Tune the game (0.1.0)

### S-010 Display settings
As the player, I set fullscreen, scale, filter (nearest or linear) and VSync from Settings › Display.
Screens: settings-display
Depends: S-004
Acceptance:
- [unit] Changes are written to the profile's `config.ini` keeping unknown keys, comments and order.
- [self] The game starts with the chosen settings. [U] which keys the Fusion build reads.
Status: done (2026-12-02; window, size, Sharp/Pixel-perfect/Smooth, whole multiples, five GBA screen colour models and scanlines, passed with --scale, --sharp-filter, --screen…; unit tests, self-test, both games played 300 frames with them)

### S-011 Sound
As the player, I set volume and turn audio on or off.
Screens: settings-sound
Acceptance:
- [unit] The volume key is written and clamped; the game's `--volume` matches it.
Status: done (2026-12-02; volume via --volume, enhanced mixer in [Audio]; unit tests)

### S-012 Controller and keys
As the player, I see which controller is connected, remap buttons and keys, and choose which button
is Turbo (or none).
Screens: settings-controls
Acceptance:
- [unit] `keybinds.ini` and the `[KeyMap]`/hotkey keys round-trip without loss.
- [self] A connected controller is named (GameController framework).
- [self] Turbo can be moved off the R trigger.
Status: done (2026-12-02; keys in keybinds.ini, shortcuts in [KeyMap], controller buttons in input.ini through our controller-mapping patch, recipe 2026.12.02.2; the game seeded input.ini in a real run)

### S-013 Move the data folder
As the player, I move Metroid Advance Launcher Plus's data folder to another drive in Settings › General.
Screens: settings-general
Acceptance:
- [unit] Profiles, sources, tools and downloads are moved; a failed move leaves the old folder intact (FileKit).
Status: done (checked 2026-12-03; the self-test moves the data folder and back, refuses a move into itself, and the database stays)

## M3 Stay current (0.2.0)

### S-030 See that a newer recipe is available
As the player, the Play page shows when a newer tested recipe exists (newer gbarecomp or title commits),
with its notes.
Screens: update-banner
Acceptance:
- [unit] Recipes are read from this repo's GitHub releases at most once a day; versions are compared.
- [unit] A recipe is offered only if it's marked tested (built and played on the owner's Mac).
- [snap] Banner "A new build of Metroid Fusion is ready" with What's New and Rebuild.
Status: todo

### S-031 Rebuild a profile in one click
As the player, Rebuild builds the new recipe into the same profile and keeps my saves and settings.
Screens: build-progress
Depends: S-030, S-003
Acceptance:
- [unit] `saves/`, `config.ini` (merged with new keys), `keybinds.ini` and `logs/` survive; the old game
  is kept until the new one starts once.
- [self] Roll Back returns to the previous build.
Status: done in part (2026-12-02; Rebuild from the Play page banner or the Profile menu keeps saves and settings and backs up first; self-test rebuilds Zero Mission. Roll Back and recipes from releases wait for S-030)

### S-032 Manage profiles
As the player, I rename, duplicate, show in Finder and delete profiles (optionally keeping saves).
Screens: profiles, profiles-delete
Status: done (checked 2026-12-03; the self-test renames, duplicates and deletes profiles, with or without their saves)

### S-033 Back up and restore saves
As the player, I back up the save and restore it, and a backup is made before each rebuild.
Screens: saves
Acceptance:
- [unit] A backup is a dated zip of `saves/` (ArchiveKit); a second one the same minute gets " 2".
- [unit] Restore swaps the saves in only when the zip unpacked whole.
- [self] Rebuild backs up the saves first; if that fails, nothing is rebuilt.
- [self] The game writes its battery save while playing (gbarecomp flushes periodically), so a crash
  loses at most the last few seconds.
Status: done (checked 2026-12-03; the self-test backs up, restores and prunes; Rebuild backs up first)

### S-034 Publish a recipe (owner)
As the owner, `tools/new-recipe.sh` pins the current upstream commits, builds and runs the headless
smoke test, and drafts a release with the recipe JSON for me to publish after playing it.
Acceptance:
- [unit] The recipe JSON lists every commit, patch hash and tool SHA-256; nothing ROM-derived.
- [manual] I play the new build to a save room before marking it tested.
Status: todo

### S-047 Picture effects
As the player, I pick a picture effect (LCD grid, handheld colors, arcade CRT, living-room TV, rounded pixels) for the game in Settings › Effects, with a live preview.
Screens: settings-effects
Depends: S-010
Notes:
- Native Metal effects from ShaderKit (~/Developer/ShaderKit, MIT): MSL source compiled at runtime, so players need only the Command Line Tools.
- The recipe's metal-effects patch adds metal_effect.mm to gbarecomp: it draws each frame through the effect with SDL2's own Metal encoder (GBARECOMP_METAL_EFFECT, GBARECOMP_METAL_EFFECT_PARAMS). Recipe 2026.12.02.3.
- RetroArch .glslp or slang presets are not supported; translating slang (glslang + SPIRV-Cross) could come later.
Acceptance:
- [unit] effect.ini round trip, values kept per effect and clamped, the program and variables written for the game.
- [self] Both games compile the effect ("metal_effect: on") and a captured frame differs from the plain one.
- [snap] settings-effects shows the picker, preview and sliders in light and dark, English and French.
Status: done (2026-12-02; 63 unit tests, self-test 94 checks with both games built, frames checked by eye)

## Later
- Mods: `.gbamod` packages, once MetroidFusionRecomp turns on `GBARECOMP_ENABLE_MODS` (or our patch does).
- Widescreen and HD: gbarecomp has the pieces (view width, internal resolution); needs per-game work.
- Release build profile (`-O3`) by default, if the quick build isn't smooth enough on older M1s.
- Windows and Linux launcher (C# Avalonia).
- Game Mode, a CLI for agents.
- Sparkle self-update, signing and notarization (as SM Launcher Plus).
- Send our macOS findings and the BIOS-check patch upstream to MetroidFusionRecomp.

## Dropped
- Asking for a GBA BIOS: gbarecomp's BIOS HLE needs none (research [V]).
- ez-me/gba-bios (Normmatt replacement): not needed, GPL-2.0, and gbarecomp calls it a reference only.
- Publishing a prebuilt game: it would distribute code generated from the ROM (owner's choice 2026-12-02).
- The title's pinned gbarecomp: crashes about a minute in on macOS.
- MetroidFusionRecomp's own Windows release zip: Windows only.
