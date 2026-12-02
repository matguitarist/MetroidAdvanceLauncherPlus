import Foundation

/// The one ROM MetroidFusionRecomp plays: Metroid Fusion (USA), game code AMTE.
/// From the title's baserom.md and game.toml (docs/research/recomp.md).
public enum SupportedROM {
    public static let size = 8_388_608
    public static let sha1 = "ca33f4348c2c05dd330d37b97e2c5a69531dfe87"
    public static let gameCode = "AMTE"
    public static let name = "Metroid Fusion (USA)"
    /// The file name the game and the build expect for a ROM unpacked from an archive.
    public static let fileName = "Metroid Fusion (USA).gba"

    /// True for a file of the right size and hash. The hash is compared without regard to case.
    public static func matches(size: Int, sha1 hash: String) -> Bool {
        size == Self.size && hash.lowercased() == sha1
    }
}
