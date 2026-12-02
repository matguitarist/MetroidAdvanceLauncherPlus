import AppKit
import AppTestKit
import ArchiveKit
import LogKit
import ProcessKit
import SwiftData
import FusionLauncherPlusKit

/// Self-test for agents: drives the app model on a /tmp store, prints PASS or
/// FAIL per check, and quits with exit code 0 or 1.
///   APP_STORE=/tmp/FusionLauncherPlus-self.store ~/Applications/FusionLauncherPlus.app/Contents/MacOS/FusionLauncherPlus --selftest
/// (tools/selftest.sh does this.) Add a check for every story with logic.
/// FUSION_ROM_PATH=<your .gba, .zip or .7z> checks the real ROM; with APP_SELFTEST_BUILD=1 as well, the
/// game is built from it (a minute or two, needs the internet the first time) and played headless.
/// The PASS, FAIL and SKIP lines, the summary, the refusal and the exit code come from AppTestKit.
extension SelfTest {
    static func runIfRequested(model: AppModel) {
        run {
            let before = (try? model.context.fetchCount(FetchDescriptor<Profile>())) ?? -1
            check("the database opens empty", before == 0, "\(before) profiles")
            model.context.insert(Profile(name: "Self-test", gameVersion: "2026.12.02"))
            try? model.context.save()
            check("a profile is saved and read back",
                  (try? model.context.fetch(FetchDescriptor<Profile>()))?.map(\.name) == ["Self-test"])
            check("the database file is in the test folder",
                  FileManager.default.fileExists(atPath: Store.url.path) && Store.url.path.hasPrefix("/tmp/"))
            try? model.context.delete(model: Profile.self)
            try? model.context.save()

            // S-001: choosing the ROM
            let folder = URL(fileURLWithPath: "/tmp/FusionLauncherPlus-self-roms", isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let fake = folder.appending(path: "Metroid Fusion.gba")
            try? Data(repeating: 0, count: SupportedROM.size).write(to: fake)
            check("the welcome page starts empty", model.welcome == .empty, "\(model.welcome)")
            await model.choose(fake)
            check("a file that isn't a ROM is refused with its reason", model.welcome == .failed(.notROM, fake.lastPathComponent), "\(model.welcome)")
            check("a refused file isn't kept", model.rom == nil)
            try? await Task.sleep(for: .milliseconds(300))  // the log hands lines to the viewer in batches
            check("the refusal is in the log", model.log.entries.contains { $0.source == "ROM" && $0.level == .warning })
            try? FileManager.default.removeItem(at: folder)
            let real = ProcessInfo.processInfo.environment["FUSION_ROM_PATH"]
            if let real {
                let before = Self.dataFiles()
                await model.choose(URL(fileURLWithPath: real))
                check("the player's ROM is accepted", model.welcome == .ready, "\(model.welcome)")
                check("the ROM is kept with its bookmark", model.rom?.bookmark != nil && model.rom?.url.path == real)
                check("the ROM is still chosen after a restart",
                      AppModel(container: model.container).welcome == .ready && AppModel(container: model.container).rom?.path == real)
                check("the ROM is never copied", Self.dataFiles() == before)
            } else {
                skip("the player's ROM: set FUSION_ROM_PATH to check it")
            }

            // S-002: the build tools.
            if GameBuilder.Toolchain.hasCommandLineTools() {
                check("the Command Line Tools are found", true)
            } else {
                skip("this Mac has no Command Line Tools")
            }
            check("the bundled recipe pins every source to a full commit",
                  BuildRecipe.bundled.sources.allSatisfy { $0.commit.count == 40 } && BuildRecipe.bundled.title.name == "MetroidFusionRecomp")

            // S-003 and S-004: building the game, when asked (it takes a minute or two).
            if real != nil, ProcessInfo.processInfo.environment["APP_SELFTEST_BUILD"] == "1" {
                model.startInstall()
                await Self.waitForInstall(model)
                let profiles = (try? model.context.fetch(FetchDescriptor<Profile>())) ?? []
                check("the build adds one profile named Metroid Fusion",
                      profiles.count == 1 && profiles.first?.name == String(localized: "Metroid Fusion"),
                      model.install?.failure ?? "\(profiles.map(\.name))")
                if let profile = profiles.first {
                    let info = ProfileBuilder.Info.read(from: profile.folder)
                    check("profile.json records the recipe and the ROM",
                          info?.version == BuildRecipe.bundled.version && info?.romSHA1 == SupportedROM.sha1)
                    check("the game is in the profile, with no quarantine flag",
                          FileManager.default.isExecutableFile(atPath: profile.executable.path) && !ProfileBuilder.isQuarantined(profile.executable))
                    let links = (try? Shell.runSync("/usr/bin/otool", ["-L", profile.executable.path]).text) ?? ""
                    check("the game loads only macOS's libraries and its own SDL2, never Homebrew's",
                          GameBuilder.outsideLibraries(otool: links).isEmpty && links.contains("@rpath/\(GameBuilder.sdl2Runtime)")
                          && FileManager.default.fileExists(atPath: profile.gameFolder.appending(path: GameBuilder.sdl2Runtime).path), links)
                    check("CMake, Ninja and the libraries are kept in Tools for the next build",
                          BuildTools.toolState(BuildRecipe.cmake, in: DataFolder.tools) == .ready && BuildTools.toolState(BuildRecipe.ninja, in: DataFolder.tools) == .ready
                          && FileManager.default.fileExists(atPath: DataFolder.tools.appending(path: "libs-\(BuildRecipe.bundled.librariesKey)/.complete").path))
                    let work = DataFolder.builds.appending(path: BuildRecipe.bundled.version, directoryHint: .isDirectory)
                    check("the code generated from the ROM is removed after the build",
                          !FileManager.default.fileExists(atPath: work.appending(path: "source/generated").path)
                          && !FileManager.default.fileExists(atPath: work.appending(path: "game").path))
                    check("the ROM's temporary copy is gone", Self.files(in: DataFolder.runROM).isEmpty, "\(Self.files(in: DataFolder.runROM))")
                    await checkPlay(model)
                }
                model.cancelInstall()  // a failed build keeps its page open until Cancel
                check("closing the build page clears it", model.install == nil)
            } else {
                skip("building the game: set FUSION_ROM_PATH and APP_SELFTEST_BUILD=1")
            }

            // S-008: About credits the game, the framework, and their licenses.
            let about = AboutCredits.make(gameVersion: "2026.12.02")
            var links = Set<URL>()
            about.enumerateAttribute(.link, in: NSRange(location: 0, length: about.length)) { value, _, _ in
                if let url = value as? URL { links.insert(url) }
            }
            check("About shows the recipe", about.string.contains("2026.12.02"), about.string)
            check("About links to the game, gbarecomp and their licenses",
                  links == [Credits.project, Credits.license, Credits.framework, Credits.frameworkLicense], "\(links)")
            let issue = RepositoryLinks(repository: "matguitarist/FusionLauncherPlus").newIssue(app: "Fusion Launcher Plus").absoluteString
            check("Help › Report a Problem opens a new GitHub issue with the version and macOS filled in",
                  issue.hasPrefix("https://github.com/matguitarist/FusionLauncherPlus/issues/new?body=") && issue.contains("macOS"), issue)

            await checkManageProfiles(model: model)
            await checkSaveBackups(model: model)
            await checkDataFolderMove(model: model)
        }
    }

    /// S-005 and S-007: Play runs the built game headless, Stop records the time; a failing run shows the banner and a report.
    private static func checkPlay(_ model: AppModel) async {
        guard let profile = model.currentProfile else { check("Play has a profile", false, ""); return }
        let before = profile.playTime
        await model.play(extraArguments: ["--no-window", "--frames", "300"])
        check("Play starts the game", model.isPlaying, model.playFailure?.message ?? "")
        guard let game = model.game else { return }
        let copies = Self.files(in: DataFolder.runROM).filter { $0.hasSuffix(".gba") }
        let zipped = model.rom.map { $0.kindRaw != ROMCheck.Kind.file.rawValue } ?? false
        check("a zipped ROM is unpacked privately for the run, a plain one is passed in place",
              zipped ? copies.count == 1 : copies.isEmpty, "\(copies)")
        let deadline = Date.now.addingTimeInterval(60)
        while model.isPlaying, Date.now < deadline { try? await Task.sleep(for: .milliseconds(100)) }
        let output = (try? String(contentsOf: game.log, encoding: .utf8)) ?? ""
        check("the game runs 300 frames natively and quits on its own",
              !model.isPlaying && model.lastGameFailure == nil && output.contains("FULLY_STATIC"),
              output.components(separatedBy: "\n").first { $0.contains("coverage") } ?? String(output.suffix(300)))
        check("it runs without a BIOS", output.contains("bios=HLE (no firmware image)"))
        check("play time and last played are saved", profile.playTime > before && profile.lastPlayedAt != nil, "\(profile.playTime)")
        check("the temporary ROM copy is deleted when the game quits",
              Self.files(in: DataFolder.runROM).isEmpty, "\(Self.files(in: DataFolder.runROM))")
        check("the game writes its save in the profile", FileManager.default.fileExists(atPath: profile.saveFile.path))

        await model.play(extraArguments: ["--no-such-option"])
        let failDeadline = Date.now.addingTimeInterval(15)
        while model.isPlaying, Date.now < failDeadline { try? await Task.sleep(for: .milliseconds(100)) }
        check("a game that quits with an error shows the banner", model.lastGameFailure != nil && model.lastGameFailure?.status != 0,
              "\(String(describing: model.lastGameFailure))")
        model.showGameLog()
        check("Show Log opens the run's log", model.logSheet?.log == model.lastGameFailure?.log && model.logSheet != nil)
        model.logSheet = nil
        if let zip = model.reportProblem(reveal: false) {
            let names = Self.zipNames(zip)
            check("Report a Problem saves a zip with the log and about.txt, never the ROM",
                  names.contains("about.txt") && names.contains { $0.hasSuffix(".log") }
                    && !names.contains { ["gba", "zip", "7z", "cpp"].contains(($0 as NSString).pathExtension.lowercased()) }, "\(names)")
        } else {
            check("Report a Problem saves a zip", false, model.reportError ?? "")
        }
    }


    private static func zipNames(_ zip: URL) -> [String] {
        (try? Zip.names(zip)) ?? []
    }


    private static func waitForInstall(_ model: AppModel) async {
        for _ in 0..<6000 where model.installTask != nil {
            try? await Task.sleep(for: .milliseconds(100))
        }
    }


    /// S-013: profiles and builds follow the data folder to another place and back; a refused move changes nothing.
    private static func checkDataFolderMove(model: AppModel) async {
        let fm = FileManager.default
        let profile = Profile(name: "Moving", gameVersion: "0.4.6")
        model.context.insert(profile)
        try? model.context.save()
        try? fm.createDirectory(at: profile.gameFolder, withIntermediateDirectories: true)
        try? Data("save".utf8).write(to: profile.gameFolder.appending(path: "saves.srm"))
        let download = DataFolder.builds.appending(path: "selftest/source.txt")
        try? fm.createDirectory(at: download.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data("zip".utf8).write(to: download)
        let original = DataFolder.url
        let before = files(in: original)

        await model.moveDataFolder(into: original.appending(path: "Profiles"))
        check("a move into the data folder itself is refused, nothing changes",
              model.dataMoveError != nil && DataFolder.url == original && files(in: original) == before, model.dataMoveError ?? "no error")

        let target = URL(fileURLWithPath: "/tmp/FusionLauncherPlus-self-move-\(UUID().uuidString)", isDirectory: true)
        try? fm.createDirectory(at: target, withIntermediateDirectories: true)
        await model.moveDataFolder(into: target)
        check("the data folder moves", model.dataMoveError == nil
              && DataFolder.url.deletingLastPathComponent().path == target.resolvingSymlinksInPath().path, model.dataMoveError ?? DataFolder.url.path)
        check("profiles and downloads follow the data folder", files(in: DataFolder.url) == before
              && fm.fileExists(atPath: profile.gameFolder.appending(path: "saves.srm").path), "\(files(in: DataFolder.url))")
        check("the old data folder is gone", !fm.fileExists(atPath: original.path))
        check("the database stays where it was", fm.fileExists(atPath: Store.url.path)
              && (try? model.context.fetchCount(FetchDescriptor<Profile>())) ?? 0 > 0)
        check("pages are rebuilt after a move", model.dataFolderMoves == 1)

        await model.moveDataFolder(into: original.deletingLastPathComponent())
        check("the data folder moves back", DataFolder.testLocation == nil && files(in: original) == before, DataFolder.url.path)
        try? fm.removeItem(at: target)
        try? fm.removeItem(at: profile.folder)
        try? fm.removeItem(at: download.deletingLastPathComponent())
        model.context.delete(profile)
        try? model.context.save()
        model.dataMoveError = nil
    }


    /// S-032: rename, duplicate, and delete with or without the saves.
    private static func checkManageProfiles(model: AppModel) async {
        let fm = FileManager.default
        let original = Profile(name: "Managed", gameVersion: "0.4.11")
        model.context.insert(original)
        try? model.context.save()
        for path in ["saves/save.srm", "config.ini", ProfileBuilder.executable] {
            let file = original.gameFolder.appending(path: path)
            try? fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? Data(path.utf8).write(to: file)
        }
        model.rename(original, to: "  My   Run ")
        check("Rename cleans the name", original.name == "My Run")
        model.rename(original, to: "   ")
        check("an empty name becomes Metroid Fusion", original.name == String(localized: "Metroid Fusion"))
        model.rename(original, to: "My Run")
        let copy = await model.duplicate(original)
        check("Duplicate adds a copy and puts it on the Play page", copy?.name == "My Run \(String(localized: "Copy"))"
              && model.currentProfile?.uuid == copy?.uuid, copy?.name ?? "none")
        if let copy {
            check("the copy has the game, saves and settings", fm.fileExists(atPath: copy.gameFolder.appending(path: "saves/save.srm").path)
                  && fm.fileExists(atPath: copy.gameFolder.appending(path: "config.ini").path) && copy.gameVersion == original.gameVersion)
            model.deleteTarget = copy
            check("Delete asks first", fm.fileExists(atPath: copy.folder.path) && model.profiles.contains { $0.uuid == copy.uuid })
            model.deleteTarget = nil
            let folder = copy.folder
            model.delete(copy, keepSaves: false)
            check("Delete without the saves removes the profile and its files",
                  !fm.fileExists(atPath: folder.path) && !model.profiles.contains { $0.name == "My Run \(String(localized: "Copy"))" })
            check("the Play page goes back to another profile", model.currentProfile != nil)
        }
        let folder = original.folder, id = original.uuid
        model.delete(original, keepSaves: true)
        var keptFolder: URL?
        if case .kept(_, let folder) = model.profileMessage { keptFolder = folder }
        check("Delete, Keep Saves moves the saves and settings to Kept Saves",
              keptFolder.map { fm.fileExists(atPath: $0.appending(path: "saves/save.srm").path) && fm.fileExists(atPath: $0.appending(path: "config.ini").path) } == true
              && keptFolder?.deletingLastPathComponent().lastPathComponent == "Kept Saves", keptFolder?.path ?? "none")
        check("the deleted profile and its files are gone", !fm.fileExists(atPath: folder.path) && !model.profiles.contains { $0.uuid == id })
        if let keptFolder { try? fm.removeItem(at: keptFolder) }
        model.profileMessage = nil
    }


    /// S-033: Back Up Saves, then Restore, which backs up the current saves first.
    private static func checkSaveBackups(model: AppModel) async {
        let fm = FileManager.default
        let profile = Profile(name: "Backed", gameVersion: "0.4.11")
        model.context.insert(profile)
        try? model.context.save()
        let saves = SaveBackup.saves(game: profile.gameFolder)
        try? fm.createDirectory(at: saves, withIntermediateDirectories: true)
        let backups = DataFolder.backups(for: profile.uuid)
        let none = await model.backUpSaves(profile)
        check("a profile with no saves says so", none == nil && model.backupError == SaveBackup.Failure.noSaves.message, model.backupError ?? "")
        try? Data("samus".utf8).write(to: saves.appending(path: "save.srm"))
        let zip = await model.backUpSaves(profile)
        check("Back Up Saves zips the saves into Backups/<id>/", zip.map { fm.fileExists(atPath: $0.path) && $0.deletingLastPathComponent() == backups } == true,
              model.backupError ?? "")
        try? Data("samus later".utf8).write(to: saves.appending(path: "save.srm"))
        if let zip { await model.restoreSaves(profile, from: zip) }
        check("Restore puts the backup back", (try? String(contentsOf: saves.appending(path: "save.srm"), encoding: .utf8)) == "samus",
              model.backupError ?? "")
        check("Restore backs up the saves it replaces", SaveBackup.list(in: backups).count == 2
              && SaveBackup.list(in: backups).contains { $0.name.hasSuffix("(\(String(localized: "before restore")))") })
        model.delete(profile, keepSaves: false)
        check("deleting a profile deletes its backups", !fm.fileExists(atPath: backups.path))
        model.backupMessage = nil
        model.backupError = nil
    }


    /// Every file under a folder, as paths relative to it.
    private static func files(in folder: URL) -> [String] {
        (FileManager.default.subpaths(atPath: folder.path) ?? []).filter { !$0.hasSuffix("/") }.sorted()
    }

    /// Every file next to the test database, to show the ROM wasn't copied there.
    private static func dataFiles() -> [String] {
        let folder = Store.url.deletingLastPathComponent()
        return ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
            .filter { $0.hasPrefix("FusionLauncherPlus") && !$0.hasSuffix(".log") && !$0.hasPrefix("FusionLauncherPlus-shots") }.sorted()
    }
}
