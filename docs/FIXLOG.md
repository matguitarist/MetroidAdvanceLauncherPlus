# Fix log

Bugs fixed here, newest first, each with the rule it teaches.

## 2026-12-24 The build could install an app with a broken signature

Symptom: `./build.sh` said "installed … (signed: …)", but the app's signature didn't verify.
Cause: the script took the first certificate listed, which can be listed and still not sign, and hid codesign's failure with `|| true`.
Fix: `build.sh` tries each certificate on a small file and uses the first that signs, stops when compiling, signing or verifying fails, and replaces the installed app only after that.
Rule: Never hide a signing failure. Verify the finished app before it replaces the one that works.

## 2026-12-03 About hid its "Built", "Made by" and "License" rows

- **Seen:** Settings › General › About went from the launcher's version straight to the project links.
- **Cause:** two `ForEach(Game.allCases)` in one Form section gave their rows the same ids, and the Form
  kept only one row per id.
- **Fix:** the link rows use their own ids (`links-<game>`).
- **Rule:** two ForEach over the same values in one container need distinct `id:` key paths.
- **Other apps:** check SM and AM2R Launcher Plus's About for two ForEach over one collection; they have one game each.

## 2026-12-02 The metal-effects patch was "corrupt"

- **Seen:** the self-test's builds stopped at "couldn't apply metal-effects"; the same diff applied by hand.
- **Cause:** the diff sat in a Swift raw string whose closing `"""#` came right after the last line, so the
  text had no final newline, and `git apply` calls such a patch corrupt.
- **Fix:** a blank line before the closing delimiter; a test checks every recipe patch ends with a newline.
- **Rule:** a patch kept in a Swift multi-line string ends with an empty line before `"""`; test it.
- **Other apps:** SM and AM2R Launcher Plus don't apply patches.

## 2026-12-02 A tall Play page blanked the sidebar

- **Seen:** with the Rebuild banner, the Zero Mission page's snapshot had an empty sidebar and the page
  ran under the title bar.
- **Cause:** the page's VStack was taller than the window. It pushed past the safe area, and the split
  view stopped drawing the sidebar's list.
- **Fix:** `ScrollsWhenTall` keeps the page centred and scrolls it when the window is too short.
- **Rule:** any page that can grow (banners, errors) sits in a ScrollView sized to at least the window;
  snapshot it with its tallest state at the smallest window size.
- **Other apps:** SM and AM2R Launcher Plus have the same Play page shape with their update banners;
  check their snapshots at APP_SNAPSHOT_MIN=1 with the banner shown.

## 2026-12-02 The self-test compared the ROM's path as a string

- **Seen:** "ROM is kept with its bookmark" failed on the owner's Mac after passing earlier.
- **Cause:** the bookmark resolves to the real path, and the home folder's path differed by a symbolic link.
- **Fix:** both paths are resolved before comparing.
- **Rule:** compare file URLs with `resolvingSymlinksInPath()` on both sides, never as raw strings.

## 2026-12-02 Duplicating a Zero Mission profile made a Fusion one

- **Seen:** while adding Zero Mission, reading `AppModel.duplicate`: the copy was built with
  `Profile(name:gameVersion:)`, whose game defaults to Fusion. The copy would show on Fusion's page and
  run a Zero Mission build as Fusion.
- **Cause:** the new `game` field has a default (for SwiftData's migration), so the old call still compiled.
- **Fix:** the copy takes `profile.game`; the self-test duplicates a Zero Mission profile and checks it.
- **Rule:** when a field gets a default only for migration, grep every initializer call and pass it
  explicitly; a default hides the calls that should change.
- **Other apps:** single-game launchers (AM2R, SM) have no game field.

## 2026-12-02 Restoring a backup of a .sav save did nothing

- **Seen:** the Zero Mission and Fusion ports save to `.sav` files; a backup zip of them was refused
  as "no save in it".
- **Cause:** `SaveBackup.isSaveFolder` only recognised `.srm` files, carried over from SM Launcher Plus.
- **Fix:** `.sav` counts as a save too; a unit test restores a `.sav` backup.
- **Rule:** when porting save code to a new game, check the game's own save file name against every
  filter, and test a restore with a real file name, not the old game's.
- **Other apps:** AM2R uses `.sav`-less save folders and SM uses `.srm`; no change needed there.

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
