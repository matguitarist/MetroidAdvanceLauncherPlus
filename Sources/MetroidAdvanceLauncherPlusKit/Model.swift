@_exported import GBALauncherKit
import Foundation

/// The games Metroid Advance Launcher Plus builds and plays (S-040): the native ports of the two Game Boy
/// Advance Metroids, each played from one ROM, the USA release. From each title's baserom.md and
/// game.toml (docs/research/recomp.md, docs/research/zero-mission.md).
extension Game {
    public static let fusion = Game(
        rawValue: "fusion", name: "Metroid Fusion", romName: "Metroid Fusion (USA)", gameCode: "AMTE", size: 8_388_608,
        sha1: "ca33f4348c2c05dd330d37b97e2c5a69531dfe87",
        // retroachievements.org's game 785.
        retroAchievementsHash: "af5040fc0f579800151ee2a683e2e5b5",
        fileName: "Metroid Fusion (USA).gba", saveFileName: "metroid_fusion_usa.sav", port: "MetroidFusionRecomp",
        releaseNames: ["Metroid Fusion (USA)", "Metroid Fusion (USA, Australia)"])

    public static let zeroMission = Game(
        rawValue: "zeroMission", name: "Metroid Zero Mission", romName: "Metroid: Zero Mission (USA)", gameCode: "BMXE", size: 8_388_608,
        sha1: "5de8536afe1f0078ee6fe1089f890e8c7aa0a6e8",
        // retroachievements.org's game 534.
        retroAchievementsHash: "ebbce58109988b6da61ebb06c7a432d5",
        fileName: "Metroid - Zero Mission (USA).gba", saveFileName: "metroid_zero_mission_usa.sav", port: "MetroidZeroMissionRecomp",
        releaseNames: ["Metroid - Zero Mission (USA, Australia)", "Metroid - Zero Mission (USA)"],
        soundSwitches: [.quietLowHealth, .clearerMusic])

    /// Both games, in the sidebar's order.
    public static let allCases: [Game] = [.fusion, .zeroMission]

    /// The game with this `rawValue`, as profiles keep it.
    public init?(rawValue: String) {
        guard let game = Self.allCases.first(where: { $0.rawValue == rawValue }) else { return nil }
        self = game
    }

    /// The recipe this version of the launcher builds the game from.
    public var recipe: BuildRecipe { self == .zeroMission ? .zeroMission : .fusion }
}

extension GameSwitch {
    /// Zero Mission (S-046): no low-health beep, passed as MZM_QUIET_LOW_HEALTH.
    public static let quietLowHealth = GameSwitch(key: "quiet_low_health", variable: "MZM_QUIET_LOW_HEALTH")
    /// Zero Mission (S-046): music mixed at 21,024 Hz, passed as MZM_MUSIC_21KHZ.
    public static let clearerMusic = GameSwitch(key: "music_21khz", variable: "MZM_MUSIC_21KHZ")
}
