import Foundation

/// The games the launcher builds and plays (S-040). Each is one native port of a Game Boy Advance
/// Metroid, played from one ROM: the USA release. From each title's baserom.md and game.toml
/// (docs/research/recomp.md, docs/research/zero-mission.md).
public enum Game: String, CaseIterable, Codable, Sendable, Identifiable {
    case fusion
    case zeroMission

    public var id: String { rawValue }

    /// The game's name as the app shows it.
    public var name: String {
        switch self {
        case .fusion: "Metroid Fusion"
        case .zeroMission: "Metroid Zero Mission"
        }
    }

    /// The supported ROM, as the welcome page names it.
    public var romName: String {
        switch self {
        case .fusion: "Metroid Fusion (USA)"
        case .zeroMission: "Metroid: Zero Mission (USA)"
        }
    }

    /// The cartridge header's game code. The first three letters are the game; the fourth the region.
    public var gameCode: String {
        switch self {
        case .fusion: "AMTE"
        case .zeroMission: "BMXE"
        }
    }

    public var size: Int { 8_388_608 }

    public var sha1: String {
        switch self {
        case .fusion: "ca33f4348c2c05dd330d37b97e2c5a69531dfe87"
        case .zeroMission: "5de8536afe1f0078ee6fe1089f890e8c7aa0a6e8"
        }
    }

    /// How retroachievements.org knows the ROM: the MD5 of the whole file. Only this exact ROM is accepted,
    /// so it's fixed (Fusion is game 785 there, Zero Mission 534).
    public var retroAchievementsHash: String {
        switch self {
        case .fusion: "af5040fc0f579800151ee2a683e2e5b5"
        case .zeroMission: "ebbce58109988b6da61ebb06c7a432d5"
        }
    }

    /// The file name the game and the build expect for a ROM unpacked from an archive.
    public var fileName: String {
        switch self {
        case .fusion: "Metroid Fusion (USA).gba"
        case .zeroMission: "Metroid - Zero Mission (USA).gba"
        }
    }

    /// The battery save inside a profile's `game/saves/`, as the port names it.
    public var saveFileName: String {
        switch self {
        case .fusion: "metroid_fusion_usa.sav"
        case .zeroMission: "metroid_zero_mission_usa.sav"
        }
    }

    /// The native port's name, its repository's and its executable's.
    public var port: String {
        switch self {
        case .fusion: "MetroidFusionRecomp"
        case .zeroMission: "MetroidZeroMissionRecomp"
        }
    }

    /// The names front-ends and No-Intro give the supported ROM, used to find the player's art and saves (S-043, S-044).
    public var releaseNames: [String] {
        switch self {
        case .fusion: ["Metroid Fusion (USA)", "Metroid Fusion (USA, Australia)"]
        case .zeroMission: ["Metroid - Zero Mission (USA, Australia)", "Metroid - Zero Mission (USA)"]
        }
    }

    /// The recipe this version of the launcher builds the game from.
    public var recipe: BuildRecipe {
        switch self {
        case .fusion: .fusion
        case .zeroMission: .zeroMission
        }
    }

    /// The game a cartridge header's code belongs to, in any region.
    public static func with(gameCode code: String) -> Game? {
        allCases.first { code.count == 4 && code.hasPrefix($0.gameCode.prefix(3)) }
    }

    /// True for a file of the right size and hash. The hash is compared without regard to case.
    public func matches(size: Int, sha1 hash: String) -> Bool {
        size == self.size && hash.lowercased() == sha1
    }
}
