import Foundation

extension BuildRecipe {
    /// Zero Mission builds before 2026.12.03 draw sprites the old way.
    public static func hasSpriteColourFix(game: Game, version: String) -> Bool {
        game == .zeroMission && !["2026.12.02", "2026.12.02.2", "2026.12.02.3"].contains(version)
    }
}
