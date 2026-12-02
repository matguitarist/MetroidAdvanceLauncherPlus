import Foundation
import ProcessKit
import Testing
@testable import MetroidAdvanceLauncherPlusKit

/// S-005. Made-up ROM bytes; the real one is never written by a test.
@Suite struct GameLaunchTests {
    static let bytes = Data((0..<(64 * 1024)).map { UInt8($0 % 253) })
    static var hash: String { ROMCheck.sha1(bytes) }

    static func tempFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "GameLaunchTests-\(UUID())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @Test func theCommandPassesTheROMTheSaveAndNoBIOS() {
        let args = GameLaunch.arguments(rom: URL(fileURLWithPath: "/ROMs/Fusion.gba"),
                                        save: URL(fileURLWithPath: "/Data/Profiles/A/game/saves/metroid_fusion_usa.sav"))
        #expect(args == ["--rom", "/ROMs/Fusion.gba", "--bios-hle", "--save", "/Data/Profiles/A/game/saves/metroid_fusion_usa.sav", "--no-launcher"])
    }

    @Test func aPlainROMIsPassedInPlace() async throws {
        let folder = try Self.tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "fusion.gba")
        try Self.bytes.write(to: file)
        let rom = ROMCheck.ROM(url: file, kind: .file, member: "", sha1: Self.hash)
        let prepared = try await GameLaunch.prepareROM(rom, root: folder.appending(path: "tmp"))
        #expect(prepared.url == file)
        #expect(prepared.temporaryFolder == nil)
        prepared.discard()
        #expect(FileManager.default.fileExists(atPath: file.path))
    }

    @Test func aZippedROMIsUnpackedPrivatelyAndDiscarded() async throws {
        let folder = try Self.tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "Metroid Fusion (USA).gba")
        try Self.bytes.write(to: file)
        let zip = folder.appending(path: "fusion.zip")
        _ = try Shell.runSync("/usr/bin/zip", ["-q", "-j", zip.path, file.path]).check()
        let rom = ROMCheck.ROM(url: zip, kind: .zip, member: "Metroid Fusion (USA).gba", sha1: Self.hash)
        let root = folder.appending(path: "RunROM", directoryHint: .isDirectory)
        let prepared = try await GameLaunch.prepareROM(rom, root: root)
        let temporary = try #require(prepared.temporaryFolder)
        #expect(try Data(contentsOf: prepared.url) == Self.bytes)
        let mode = try FileManager.default.attributesOfItem(atPath: temporary.path)[.posixPermissions] as? Int
        #expect(mode == 0o700)
        prepared.discard()
        #expect(!FileManager.default.fileExists(atPath: temporary.path))
    }

    @Test func aChangedROMIsRefused() async throws {
        let folder = try Self.tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "Metroid Fusion (USA).gba")
        try Self.bytes.write(to: file)
        let zip = folder.appending(path: "fusion.zip")
        _ = try Shell.runSync("/usr/bin/zip", ["-q", "-j", zip.path, file.path]).check()
        let rom = ROMCheck.ROM(url: zip, kind: .zip, member: "Metroid Fusion (USA).gba", sha1: String(repeating: "0", count: 40))
        await #expect(throws: GameLaunch.ROMProblem.changed) { try await GameLaunch.prepareROM(rom, root: folder) }
        let missing = ROMCheck.ROM(url: folder.appending(path: "gone.gba"), kind: .file, member: "", sha1: Self.hash)
        await #expect(throws: GameLaunch.ROMProblem.missing) { try await GameLaunch.prepareROM(missing, root: folder) }
    }

    @Test func leftoverCopiesAreRemoved() throws {
        let root = try Self.tempFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root.appending(path: "rom-1"), withIntermediateDirectories: true)
        try Data().write(to: root.appending(path: "keep.txt"))
        GameLaunch.removeLeftoverROMs(in: root)
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path) == ["keep.txt"])
    }
}
