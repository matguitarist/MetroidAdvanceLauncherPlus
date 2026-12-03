import Foundation

/// Where the game keeps a profile's settings: config.ini next to the executable. gbarecomp reads
/// [Launcher], [KeyMap] and [Audio] there, and writes [Launcher] back when the player changes the
/// integer scale or the scanlines in the game.
public enum GameSettingsFiles {
    public static func config(game: URL) -> URL { game.appending(path: "config.ini") }
    public static func keybinds(game: URL) -> URL { game.appending(path: "keybinds.ini") }
    public static func input(game: URL) -> URL { game.appending(path: "input.ini") }
    static let launcher = "Launcher"
}

/// How the picture is scaled up from the GBA's 240 × 160.
public enum ScaleFilter: String, CaseIterable, Codable, Sendable {
    /// Every pixel a crisp square.
    case nearest
    /// Square pixels with soft edges between them, even at sizes that aren't a whole multiple.
    case sharp
    /// Smoothed, softer pixels.
    case smooth
}

/// gbarecomp's screen colour models (color_lut.h): how the colours of a real Game Boy Advance screen looked.
public enum ScreenModel: String, CaseIterable, Codable, Sendable {
    /// The game's colours as they are, the brightest.
    case raw
    /// The original GBA's unlit screen: dark and washed out.
    case unlit
    /// The GBA SP's front light.
    case frontlit
    /// The GBA SP AGS-101's backlight: clean blacks, close to modern screens.
    case backlit
    /// The darker gamma many emulators use to imitate the original screen.
    case classic
}

/// Window and fullscreen, as gbarecomp counts them.
public enum WindowMode: Int, CaseIterable, Codable, Sendable {
    case window = 0
    /// Fills the screen without changing the display's mode.
    case fullscreen = 1
}

/// Settings › Display (S-010): kept in config.ini's [Launcher], where gbarecomp's own launcher keeps
/// them, and passed to the game when it starts.
public struct DisplaySettings: Equatable, Sendable {
    public var window = WindowMode.window
    /// The window's size, as a multiple of 240 × 160.
    public var scale = 4
    public var filter = ScaleFilter.sharp
    /// Only whole multiples, with a border around the picture.
    public var integerScale = false
    public var scanlines = false
    /// 0 to 100.
    public var scanlineStrength = 35
    public var screen = ScreenModel.raw

    public static let scaleRange = 1...8

    public init() {}

    public init(config: IniFile) {
        let s = GameSettingsFiles.launcher
        func int(_ key: String) -> Int? { config.value(key, in: s).flatMap { Int($0) } }
        func flag(_ key: String) -> Bool? { int(key).map { $0 != 0 } }
        if let value = int("fullscreen") { window = value == 0 ? .window : .fullscreen }
        if let value = int("scale") { scale = min(max(value, Self.scaleRange.lowerBound), Self.scaleRange.upperBound) }
        if let sharp = flag("sharp_filter"), let linear = flag("linear_filter") {
            filter = sharp ? .sharp : linear ? .smooth : .nearest
        }
        if let value = flag("integer_scale") { integerScale = value }
        if let value = flag("scanlines") { scanlines = value }
        if let value = int("scanline_strength") { scanlineStrength = min(max(value, 0), 100) }
        if let value = config.value("screen", in: s).flatMap({ ScreenModel(rawValue: $0.lowercased()) }) { screen = value }
    }

    public func apply(config: inout IniFile) {
        let s = GameSettingsFiles.launcher
        config.set("scale", to: String(scale), in: s)
        config.set("fullscreen", to: String(window.rawValue), in: s)
        config.set("linear_filter", to: filter == .smooth ? "1" : "0", in: s)
        config.set("sharp_filter", to: filter == .sharp ? "1" : "0", in: s)
        config.set("integer_scale", to: integerScale ? "1" : "0", in: s)
        config.set("scanlines", to: scanlines ? "1" : "0", in: s)
        config.set("scanline_strength", to: String(scanlineStrength), in: s)
        config.set("screen", to: screen.rawValue, in: s)
    }

    /// What the game gets on its command line. Scanlines show only at twice the size or more.
    public var arguments: [String] {
        var arguments = ["--scale", String(scale),
                         "--linear-filter", filter == .smooth ? "1" : "0",
                         "--sharp-filter", filter == .sharp ? "1" : "0",
                         "--integer-scale", integerScale ? "1" : "0",
                         "--scanlines", scanlines ? "1" : "0",
                         "--scanline-strength", String(scanlineStrength),
                         "--screen", screen.rawValue]
        if window != .window { arguments.append("--fullscreen=\(window.rawValue)") }
        return arguments
    }

    public static func read(game: URL) -> DisplaySettings {
        DisplaySettings(config: .read(GameSettingsFiles.config(game: game)))
    }

    /// Writes only these keys; every other line of config.ini stays as it was.
    public func write(game: URL) throws {
        let url = GameSettingsFiles.config(game: game)
        var config = IniFile.read(url)
        let before = config.text
        apply(config: &config)
        try config.write(to: url, unlessSameAs: before)
    }
}

/// Settings › Sound (S-011): the volume in [Launcher] (passed with --volume) and the game's
/// higher-quality audio in [Audio] enhanced, which the game reads itself.
public struct SoundSettings: Equatable, Sendable {
    /// 0 to 100; 0 is silent.
    public var volume = 100
    /// gbarecomp's enhanced mixer: cleaner, fuller music than the GBA's own. Only for sound drivers
    /// it recognises, which Zero Mission's isn't.
    public var enhanced = false
    /// Zero Mission (S-046): no low-health beep. In [Launcher], passed as MZM_QUIET_LOW_HEALTH.
    public var quietLowHealth = false
    /// Zero Mission (S-046): music mixed at 21,024 Hz. In [Launcher], passed as MZM_MUSIC_21KHZ.
    public var clearerMusic = false

    public static let volumeRange = 0...100

    public init() {}

    public static func clamp(_ volume: Int) -> Int { min(max(volume, volumeRange.lowerBound), volumeRange.upperBound) }

    public init(config: IniFile) {
        volume = config.value("volume", in: GameSettingsFiles.launcher).flatMap { Int($0) }.map(Self.clamp) ?? 100
        enhanced = config.value("enhanced", in: "Audio").map { $0 != "0" } ?? false
        quietLowHealth = config.value("quiet_low_health", in: GameSettingsFiles.launcher) == "1"
        clearerMusic = config.value("music_21khz", in: GameSettingsFiles.launcher) == "1"
    }

    public func apply(config: inout IniFile) {
        config.set("volume", to: String(Self.clamp(volume)), in: GameSettingsFiles.launcher)
        config.set("enhanced", to: enhanced ? "1" : "0", in: "Audio")
        config.set("quiet_low_health", to: quietLowHealth ? "1" : "0", in: GameSettingsFiles.launcher)
        config.set("music_21khz", to: clearerMusic ? "1" : "0", in: GameSettingsFiles.launcher)
    }

    /// The switches the game reads from its environment; empty when both are off.
    public var environment: [String: String] {
        var variables: [String: String] = [:]
        if quietLowHealth { variables["MZM_QUIET_LOW_HEALTH"] = "1" }
        if clearerMusic { variables["MZM_MUSIC_21KHZ"] = "1" }
        return variables
    }

    public var arguments: [String] { ["--volume", String(Self.clamp(volume))] }

    public static func read(game: URL) -> SoundSettings {
        SoundSettings(config: .read(GameSettingsFiles.config(game: game)))
    }

    public func write(game: URL) throws {
        let url = GameSettingsFiles.config(game: game)
        var config = IniFile.read(url)
        let before = config.text
        apply(config: &config)
        try config.write(to: url, unlessSameAs: before)
    }
}

extension GameLaunch {
    /// The profile's display and sound settings as command-line options.
    public static func settingsArguments(game: URL) -> [String] {
        DisplaySettings.read(game: game).arguments + SoundSettings.read(game: game).arguments
    }

    /// The profile's sound switches as the variables the game reads.
    public static func soundEnvironment(game: URL) -> [String: String] {
        SoundSettings.read(game: game).environment
    }
}
