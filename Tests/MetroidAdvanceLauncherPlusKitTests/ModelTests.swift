import Foundation
import Testing
@testable import MetroidAdvanceLauncherPlusKit

/// S-040: what each game is.
@Suite struct ModelTests {
    @Test(arguments: Game.allCases)
    func eachGameMatchesOnlyItsSizeAndHash(game: Game) {
        #expect(game.matches(size: 8_388_608, sha1: game.sha1.uppercased()))
        #expect(!game.matches(size: 8_388_608 + 1, sha1: game.sha1))
        #expect(!game.matches(size: 8_388_608, sha1: String(repeating: "0", count: 40)))
    }

    @Test func theGamesAreTheTwoUSAReleases() {
        #expect(Game.fusion.gameCode == "AMTE" && Game.fusion.sha1 == "ca33f4348c2c05dd330d37b97e2c5a69531dfe87")
        #expect(Game.zeroMission.gameCode == "BMXE" && Game.zeroMission.sha1 == "5de8536afe1f0078ee6fe1089f890e8c7aa0a6e8")
        #expect(Game.fusion.saveFileName == "metroid_fusion_usa.sav" && Game.zeroMission.saveFileName == "metroid_zero_mission_usa.sav")
        #expect(Set(Game.allCases.map(\.port)).count == 2 && Set(Game.allCases.map(\.saveFileName)).count == 2)
    }
}
