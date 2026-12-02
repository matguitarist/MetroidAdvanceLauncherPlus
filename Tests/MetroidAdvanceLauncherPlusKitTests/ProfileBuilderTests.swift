import Foundation
import Testing
@testable import MetroidAdvanceLauncherPlusKit

/// S-004. A made-up build folder stands in for the real one: a script named like the game, its assets,
/// and the files a build leaves that must not reach the profile.
@Suite struct ProfileBuilderTests {
    static func tempFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "ProfileBuilderTests-\(UUID())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    static func makeBuild(in folder: URL, executable: Bool = true) throws -> URL {
        let build = folder.appending(path: "build", directoryHint: .isDirectory)
        for path in ["assets/fonts/ui.ttf", "assets/img/logo.png", "libSDL2-2.0.0.dylib", "CMakeCache.txt", "CMakeFiles/x.o"] {
            let file = build.appending(path: path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(path.utf8).write(to: file)
        }
        if executable {
            let game = build.appending(path: Game.fusion.port)
            try Data("#!/bin/sh\necho game\n".utf8).write(to: game)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: game.path)
        }
        return build
    }

    @Test func theGameAndItsAssetsGoIntoTheProfile() throws {
        let folder = try Self.tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let build = try Self.makeBuild(in: folder)
        let profile = folder.appending(path: "Profiles/A", directoryHint: .isDirectory)
        let info = ProfileBuilder.Info(version: "2026.12.02", installedAt: Date(timeIntervalSince1970: 1_796_000_000), romSHA1: Game.fusion.sha1)
        let game = try ProfileBuilder.install(build: build, executable: Game.fusion.port, profile: profile, info: info)
        let files = Set(FileManager.default.subpaths(atPath: game.path) ?? [])
        #expect(files.isSuperset(of: [Game.fusion.port, "libSDL2-2.0.0.dylib", "assets/fonts/ui.ttf", "assets/img/logo.png", "saves"]))
        #expect(!files.contains("CMakeCache.txt") && !files.contains { $0.hasPrefix("CMakeFiles") })
        #expect(FileManager.default.isExecutableFile(atPath: game.appending(path: Game.fusion.port).path))
        #expect(ProfileBuilder.Info.read(from: profile) == info)
        #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "Profiles/A.partial").path))
    }

    @Test func aBuildWithoutTheGameIsRefusedAndLeavesNothing() throws {
        let folder = try Self.tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let build = try Self.makeBuild(in: folder, executable: false)
        let profile = folder.appending(path: "Profiles/A", directoryHint: .isDirectory)
        #expect(throws: ProfileBuilder.Failure.missingExecutable) {
            try ProfileBuilder.install(build: build, executable: Game.fusion.port, profile: profile, info: ProfileBuilder.Info(version: "x", romSHA1: ""))
        }
        #expect(!FileManager.default.fileExists(atPath: profile.path))
    }
}
