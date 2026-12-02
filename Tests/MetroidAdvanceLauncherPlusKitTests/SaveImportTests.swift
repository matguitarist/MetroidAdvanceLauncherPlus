import Foundation
import Testing
@testable import MetroidAdvanceLauncherPlusKit

/// S-006 and S-044, with made-up saves.
@Suite struct SaveImportTests {
    static func home(_ files: [String: Int]) throws -> URL {
        let root = FileManager.default.temporaryDirectory.appending(path: "SaveImportTests-\(UUID())", directoryHint: .isDirectory)
        for (path, size) in files {
            let url = root.appending(path: path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(repeating: 7, count: size).write(to: url)
        }
        return root
    }

    @Test func onlyA32KiBSaveIsAccepted() throws {
        let home = try Self.home(["good.srm": 32_768, "short.sav": 8_192])
        defer { try? FileManager.default.removeItem(at: home) }
        #expect(try SaveImport.read(home.appending(path: "good.srm")).count == 32_768)
        #expect(throws: SaveImport.Problem.wrongSize(8_192)) { try SaveImport.read(home.appending(path: "short.sav")) }
        #expect(throws: SaveImport.Problem.unreadable) { try SaveImport.read(home.appending(path: "gone.sav")) }
    }

    @Test func theEmulatorsSaveIsFoundByTheROMOrTheReleaseName() throws {
        let home = try Self.home([
            "Emulation/Saves/gba/Metroid - Zero Mission (USA).srm": 32_768,
            "Emulation/Saves/gba/Metroid Fusion (USA).srm": 32_768,
            "Emulation/ROMs/gba/Metroid - Zero Mission (USA, Australia).sav": 32_768,
            "Library/Application Support/RetroArch/saves/Metroid - Zero Mission (USA, Australia).srm": 100,
        ])
        defer { try? FileManager.default.removeItem(at: home) }
        let rom = home.appending(path: "Emulation/ROMs/gba/Metroid - Zero Mission (USA, Australia).zip")
        let found = SaveImport.candidates(for: .zeroMission, rom: rom, home: home).map(\.lastPathComponent)
        #expect(Set(found) == ["Metroid - Zero Mission (USA).srm", "Metroid - Zero Mission (USA, Australia).sav"], "the wrong-size one is left out")
        #expect(SaveImport.candidates(for: .fusion, rom: nil, home: home).map(\.lastPathComponent) == ["Metroid Fusion (USA).srm"])
    }

    @Test func importingReplacesTheSave() throws {
        let home = try Self.home([:])
        defer { try? FileManager.default.removeItem(at: home) }
        let save = home.appending(path: "game/saves/metroid_zero_mission_usa.sav")
        try SaveImport.install(Data(repeating: 1, count: 32_768), as: save)
        try SaveImport.install(Data(repeating: 2, count: 32_768), as: save)
        #expect(try Data(contentsOf: save) == Data(repeating: 2, count: 32_768))
    }
}
