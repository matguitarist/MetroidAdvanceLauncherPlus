import Foundation
import ProcessKit
import Testing
@testable import MetroidAdvanceLauncherPlusKit

/// S-001, S-040. Made-up ROMs stand in for the real one: the bytes are never in the repo.
/// Set FUSION_ROM_PATH or ZERO_MISSION_ROM_PATH to the player's own ROM (a .gba, .zip or .7z) to check it too.
@Suite struct ROMCheckTests {
    /// An 8 MB GBA ROM with a valid header: a title, a game code, the fixed byte and the complement check.
    static func fakeROM(title: String = "METROID4USA", code: String = "AMTE", size: Int = 8_388_608, fill: UInt8 = 0) -> Data {
        var data = Data(repeating: fill, count: size)
        data.replaceSubrange(0xA0..<0xAC, with: Array((title + String(repeating: "\0", count: 12)).utf8.prefix(12)))
        data.replaceSubrange(0xAC..<0xB0, with: Array(code.utf8.prefix(4)))
        data[0xB2] = 0x96
        var sum = 0
        for i in 0xA0...0xBC { sum &-= Int(data[i]) }
        data[0xBD] = UInt8(truncatingIfNeeded: sum &- 0x19)
        return data
    }

    static func expect(_ data: Data, toFailWith problem: ROMCheck.Problem, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(throws: problem, sourceLocation: sourceLocation) { try ROMCheck.identify(data) }
    }

    @Test func eachGamesROMIsAcceptedAsThatGame() throws {
        let fusion = Self.fakeROM()
        let found = try ROMCheck.identify(fusion, supported: [.fusion: ROMCheck.sha1(fusion)])
        #expect(found.game == .fusion && found.sha1 == ROMCheck.sha1(fusion))
        let zero = Self.fakeROM(title: "ZEROMISSIONE", code: "BMXE")
        #expect(try ROMCheck.identify(zero, supported: [.zeroMission: ROMCheck.sha1(zero)]).game == .zeroMission)
    }

    @Test func theGamesAreKnownByTheirCodeInAnyRegion() {
        #expect(Game.with(gameCode: "AMTE") == .fusion && Game.with(gameCode: "AMTJ") == .fusion)
        #expect(Game.with(gameCode: "BMXE") == .zeroMission && Game.with(gameCode: "BMXP") == .zeroMission)
        #expect(Game.with(gameCode: "AZLE") == nil && Game.with(gameCode: "AMT") == nil)
    }

    @Test func sha1IsLowercaseHex() {
        #expect(ROMCheck.sha1(Data("abc".utf8)) == "a9993e364706816aba3e25717850c26c9cd0d89d")
    }

    @Test func eachWrongFileGetsItsReason() {
        Self.expect(Self.fakeROM(fill: 1), toFailWith: .patched(.fusion))
        Self.expect(Self.fakeROM(size: 16 * 1024 * 1024), toFailWith: .patched(.fusion))  // an expanded hack
        Self.expect(Self.fakeROM(code: "AMTP"), toFailWith: .otherVersion(.fusion))
        Self.expect(Self.fakeROM(code: "AMTJ"), toFailWith: .otherVersion(.fusion))
        Self.expect(Self.fakeROM(title: "ZEROMISSIONE", code: "BMXE", fill: 1), toFailWith: .patched(.zeroMission))
        Self.expect(Self.fakeROM(title: "ZEROMISSIONP", code: "BMXP"), toFailWith: .otherVersion(.zeroMission))
        Self.expect(Self.fakeROM(title: "ZELDA", code: "AZLE"), toFailWith: .otherGame("ZELDA"))
        Self.expect(Data(repeating: 0, count: 8_388_608), toFailWith: .notROM)
        Self.expect(Data("not a rom".utf8), toFailWith: .wrongSize)
        Self.expect(Data(repeating: 0, count: 32 * 1024 * 1024 + 1), toFailWith: .wrongSize)
    }

    static func tempFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "ROMCheckTests-\(UUID())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @Test func otherFileTypesAreRefused() async throws {
        let folder = try Self.tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let text = folder.appending(path: "notes.txt")
        try Data("x".utf8).write(to: text)
        await #expect(throws: ROMCheck.Problem.notROM) { try await ROMCheck.check(text) }
    }

    @Test func aZipIsReadWithoutUnpacking() async throws {
        let folder = try Self.tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let rom = folder.appending(path: "Metroid Fusion (USA).gba")
        try Self.fakeROM(fill: 2).write(to: rom)
        let zip = folder.appending(path: "Fusion.zip")
        _ = try Shell.runSync("/usr/bin/zip", ["-q", "-j", zip.path, rom.path]).check()
        try FileManager.default.removeItem(at: rom)
        // A made-up ROM is Metroid Fusion (USA) by its header but not by its bytes.
        await #expect(throws: ROMCheck.Problem.patched(.fusion)) { try await ROMCheck.check(zip) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["Fusion.zip"])

        let empty = folder.appending(path: "Empty.zip")
        let other = folder.appending(path: "readme.txt")
        try Data("x".utf8).write(to: other)
        _ = try Shell.runSync("/usr/bin/zip", ["-q", "-j", empty.path, other.path]).check()
        await #expect(throws: ROMCheck.Problem.zipWithoutROM) { try await ROMCheck.check(empty) }
    }

    @Test(arguments: [(Game.fusion, "FUSION_ROM_PATH"), (Game.zeroMission, "ZERO_MISSION_ROM_PATH")])
    func thePlayersROM(game: Game, variable: String) async throws {
        guard let path = ProcessInfo.processInfo.environment[variable] else { return }
        let rom = try await ROMCheck.check(URL(fileURLWithPath: path))
        #expect(rom.game == game && rom.sha1 == game.sha1)
    }
}
