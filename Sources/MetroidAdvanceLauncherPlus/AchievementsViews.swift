import AchievementsKitUI
import FileKit
import MetroidAdvanceLauncherPlusKit
import SwiftUI

/// S-048: the RetroAchievements account and each game's achievements with the player's softcore unlocks,
/// through AchievementsKit (shared with Attic). Reading only: the games don't award achievements yet.
/// AchievementsKitUI draws the row under Play, the sheet and the list; the app gives its words and tokens.
enum Achievements {
    nonisolated static let storage = AchievementsAccountStore.Storage(keychainService: "com.mathieu.metroidadvancelauncherplus.retroachievements")

    /// Each game's achievements, read at most every ten minutes. Test runs keep the account in memory and
    /// never reach the real Keychain or the site.
    static func makeLibrary() -> AchievementsLibrary<Game> {
        let test = Store.isOverridden
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        let agent = RetroAchievementsClient.userAgent(app: "MetroidAdvanceLauncherPlus", version: version)
        let store = AchievementsAccountStore(storage: test ? testStorage() : storage, client: RetroAchievementsClient(userAgent: agent))
        return AchievementsLibrary(store: store, fetches: !test) { $0.retroAchievementsHash }
    }

    private static func testStorage() -> AchievementsAccountStore.Storage {
        AchievementsAccountStore.Storage(keychain: .inMemory(service: "MetroidAdvanceLauncherPlus.achievements.test"),
                                         defaultsSuite: "MetroidAdvanceLauncherPlus.achievements.test")
    }

    /// The app's spacing and radius; test runs draw a placeholder instead of fetching badges.
    static var appearance: AchievementsAppearance {
        var look = AchievementsAppearance()
        look.spacing.xs = Space.xs
        look.spacing.sm = Space.sm
        look.spacing.md = Space.md
        look.spacing.lg = Space.lg
        look.badgeCornerRadius = Radius.control
        look.loadsBadges = !Store.isOverridden
        return look
    }

    static func words(_ game: Game) -> AchievementsWords {
        AchievementsWords(gameName: game.name,
                          note: String(localized: "Unlocks in softcore, from any emulator. Earning them in this game comes in a later version."))
    }

    /// Snapshots and the self-test: made-up achievements for each game; no RetroAchievements text or badges.
    static var sample: [Game: AchievementProgress] {
        Dictionary(uniqueKeysWithValues: Game.allCases.map { game in
            (game, AchievementProgress.sample(title: game.name, achievements: [
                ("First Steps", "Leave the landing site", 5), ("Charged Up", "Find a beam upgrade", 10),
                ("Deep Dive", "Reach the lowest area", 10), ("Untouchable", "Beat a boss without taking damage", 25),
                ("Completionist", "Collect every item", 50),
            ], unlocked: [1, 2]))
        })
    }
}

/// Settings › General: sign in once for every game's achievements.
struct AchievementsSettingsSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        AchievementsSignInSection(store: model.achievements.store) {
            Text("Shows each game's achievements and what you've unlocked on its page. Your password is only sent to retroachievements.org to sign in; the token it gives back is kept in the Keychain.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
