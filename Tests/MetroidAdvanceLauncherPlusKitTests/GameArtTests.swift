import Foundation
import Testing
@testable import MetroidAdvanceLauncherPlusKit

/// S-043. Empty files stand in for the player's art: no picture is ever in the repo.
@Suite struct GameArtTests {
    static func media(_ files: [String]) throws -> URL {
        let root = FileManager.default.temporaryDirectory.appending(path: "GameArtTests-\(UUID())", directoryHint: .isDirectory)
        for file in files {
            let url = root.appending(path: file)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data().write(to: url)
        }
        return root
    }

    @Test func esDEMediaIsFoundByTheROMsName() throws {
        let root = try Self.media([
            "fanart/Metroid - Zero Mission (USA, Australia).heic",
            "screenshots/Metroid - Zero Mission (USA, Australia).png",
            "logos/Metroid - Zero Mission (USA, Australia).heic",
            "2dboxes/Metroid - Zero Mission (USA, Australia).jpg",
            "manuals/Metroid - Zero Mission (USA, Australia).pdf",
            "fanart/Metroid Fusion (USA).jpg",
        ])
        defer { try? FileManager.default.removeItem(at: root) }
        let art = GameArt.find(for: .zeroMission, romFile: "Metroid - Zero Mission (USA, Australia).zip", in: [root])
        #expect(art.backdrop?.lastPathComponent == "Metroid - Zero Mission (USA, Australia).heic" && art.backdrop?.pathComponents.contains("fanart") == true)
        #expect(art.logo?.pathComponents.contains("logos") == true && art.box?.pathExtension == "jpg" && art.manual?.pathExtension == "pdf")
        // Fusion's art stays Fusion's.
        #expect(GameArt.find(for: .fusion, romFile: "Metroid Fusion (USA).gba", in: [root]).backdrop?.lastPathComponent == "Metroid Fusion (USA).jpg")
    }

    @Test func aRenamedROMStillFindsArtByTheReleaseName() throws {
        let root = try Self.media(["covers/Metroid Fusion (USA).png", "screenshots/Metroid Fusion (USA).png"])
        defer { try? FileManager.default.removeItem(at: root) }
        let art = GameArt.find(for: .fusion, romFile: "fusion.gba", in: [root])
        #expect(art.box != nil && art.backdrop?.pathComponents.contains("screenshots") == true && art.logo == nil)
    }

    @Test func retroArchThumbnailsAreFound() throws {
        let root = try Self.media(["Named_Boxarts/Metroid - Zero Mission (USA).png", "Named_Snaps/Metroid - Zero Mission (USA).png"])
        defer { try? FileManager.default.removeItem(at: root) }
        let art = GameArt.find(for: .zeroMission, romFile: nil, in: [root])
        #expect(art.box != nil && art.backdrop != nil)
        #expect(GameArt.names(for: .zeroMission, romFile: "A: B.gba").contains("A_ B"))
    }

    @Test func theFirstFolderWithArtWinsAndNothingIsEmpty() throws {
        let empty = try Self.media(["fanart/Other Game.png"])
        let full = try Self.media(["logos/Metroid Fusion (USA).png"])
        defer { try? FileManager.default.removeItem(at: empty); try? FileManager.default.removeItem(at: full) }
        let missing = URL(fileURLWithPath: "/nonexistent-\(UUID())")
        #expect(GameArt.find(for: .fusion, romFile: nil, in: [missing, empty, full]).logo != nil)
        #expect(GameArt.find(for: .fusion, romFile: nil, in: [missing, empty]).isEmpty)
    }
}
