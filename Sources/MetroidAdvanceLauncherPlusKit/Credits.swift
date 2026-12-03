import Foundation

/// Who made the game Metroid Advance Launcher Plus builds, and under which license (S-008). Metroid Advance Launcher Plus
/// ships none of it: the sources come from their own repositories, the ROM from the player's Mac.
public enum Credits {
    public static let gameName = "MetroidFusionRecomp"
    public static let gameAuthor = "Zaxaerith"
    public static let project = URL(string: "https://github.com/Zaxaerith/MetroidFusionRecomp")!
    /// MIT for the title's own files.
    public static let license = URL(string: "https://github.com/Zaxaerith/MetroidFusionRecomp/blob/main/LICENSE")!
    /// The recompilation framework, by mstan, under PolyForm Noncommercial 1.0.0.
    public static let framework = URL(string: "https://github.com/mstan/gbarecomp")!
    public static let frameworkLicense = URL(string: "https://github.com/mstan/gbarecomp/blob/main/LICENSE")!
    public static let frameworkLicenseName = "PolyForm Noncommercial 1.0.0"
    public static let frameworkAuthor = "mstan"
    /// The Metroid Fusion decompilation the symbol names come from.
    public static let decomp = URL(string: "https://github.com/metroidret/mf")!

    /// Our own picture effects (S-047), MIT.
    public static let shaderKit = URL(string: "https://github.com/matguitarist/ShaderKit")!

    /// A game's port, by Zaxaerith, MIT (S-008, S-041).
    public static func project(_ game: Game) -> URL { URL(string: "https://github.com/Zaxaerith/\(game.port)")! }
    public static func license(_ game: Game) -> URL { URL(string: "https://github.com/Zaxaerith/\(game.port)/blob/main/LICENSE")! }
    /// The decompilation each port credits for its symbols and memory layout.
    public static func decomp(_ game: Game) -> URL {
        switch game {
        case .fusion: decomp
        case .zeroMission: URL(string: "https://github.com/metroidret/mzm")!
        }
    }
}
