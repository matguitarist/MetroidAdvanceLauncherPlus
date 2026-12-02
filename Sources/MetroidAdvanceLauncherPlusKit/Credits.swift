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
}
