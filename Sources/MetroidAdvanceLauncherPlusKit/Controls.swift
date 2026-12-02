import Foundation

/// A button of the Game Boy Advance. The raw values are keybinds.ini's keys in [player1].
public enum GBAButton: String, CaseIterable, Sendable, Identifiable {
    case up, down, left, right, a, b, l, r, start, select

    public var id: String { rawValue }

    /// The name on the console, the same in every language.
    public var name: String {
        switch self {
        case .a: "A"
        case .b: "B"
        case .l: "L"
        case .r: "R"
        case .start: "Start"
        case .select: "Select"
        case .up, .down, .left, .right: rawValue.capitalized
        }
    }
}

/// Player 1's controller buttons (S-012) in input.ini's [mapping], as SDL gamepad sources ("a", "dpup",
/// "lefttrigger+"). Builds from recipe 2026.12.02.2 read it (BuildRecipe.controllerMapping). Each
/// button also has a second source ("up2" is the left stick), which the launcher leaves as it is.
public struct PadMapping: Equatable, Sendable {
    public var sources: [GBAButton: String]

    public init() { sources = Self.defaults }

    /// The table in gba_pad_binds.h.
    public static let defaults: [GBAButton: String] = [
        .a: "a", .b: "b", .select: "back", .start: "start", .right: "dpright", .left: "dpleft",
        .up: "dpup", .down: "dpdown", .r: "rightshoulder", .l: "leftshoulder",
    ]

    /// What the picker offers, by where the button sits on any controller.
    public static let choices = ["dpup", "dpdown", "dpleft", "dpright", "a", "b", "x", "y",
                                 "leftshoulder", "rightshoulder", "lefttrigger+", "righttrigger+",
                                 "leftstick", "rightstick", "back", "start", "guide", "none"]

    static let section = "mapping"
    /// pad_binds.c pads its keys to 11 characters before " = " ("select      = back").
    static let keyColumn = 11

    public init(input: IniFile) {
        self.init()
        for button in GBAButton.allCases {
            if let value = input.value(button.rawValue, in: Self.section) { sources[button] = value.isEmpty ? "none" : value.lowercased() }
        }
    }

    public func apply(input: inout IniFile) {
        let before = PadMapping(input: input)
        for button in GBAButton.allCases where sources[button] != before.sources[button] {
            input.set(button.rawValue, to: sources[button] ?? "none", in: Self.section)
        }
    }

    public static func read(game: URL) -> PadMapping {
        PadMapping(input: .read(GameSettingsFiles.input(game: game)))
    }

    /// Writes only the buttons that changed. A file the game hasn't made yet gets its seed's shape.
    public func write(game: URL) throws {
        let url = GameSettingsFiles.input(game: game)
        var input = IniFile.read(url, keyWidth: Self.keyColumn, fallback: "[mapping]\n")
        let before = input.text
        apply(input: &input)
        try input.write(to: url, unlessSameAs: before)
    }
}

/// A shortcut the game reacts to while it runs: config.ini's [KeyMap] (host_window.cpp's kHotkeyNames).
public enum GameHotkey: String, CaseIterable, Sendable, Identifiable {
    case fullscreen = "Fullscreen"
    case pause = "Pause"
    case turbo = "Turbo"
    case windowBigger = "WindowBigger"
    case windowSmaller = "WindowSmaller"
    case volumeUp = "VolumeUp"
    case volumeDown = "VolumeDown"
    case displayPerf = "DisplayPerf"

    public var id: String { rawValue }

    /// gbarecomp's defaults; "" is unbound.
    public var defaultValue: String {
        switch self {
        case .fullscreen: "Alt+Return"
        case .pause: "Shift+P"
        case .turbo: "Tab"
        case .displayPerf: "F"
        case .windowBigger, .windowSmaller, .volumeUp, .volumeDown: ""
        }
    }
}

/// Player 1's keyboard keys (S-012) in keybinds.ini's [player1] as SDL key names, and the game's
/// shortcuts in config.ini's [KeyMap] as SDL key names with Ctrl+, Alt+ or Shift+ in front.
public struct ControlSettings: Equatable, Sendable {
    /// SDL key names ("X", "Right Shift"); "None" leaves the button unbound.
    public var keys: [GBAButton: String]
    /// "Alt+Return", "Tab", or "" for none.
    public var hotkeys: [GameHotkey: String]

    public init() {
        keys = Self.defaultKeys
        hotkeys = Dictionary(uniqueKeysWithValues: GameHotkey.allCases.map { ($0, $0.defaultValue) })
    }

    /// gbarecomp's defaults (host_window.cpp kDefaultBinds), which recomp-ui shares.
    public static let defaultKeys: [GBAButton: String] = [
        .a: "X", .b: "Z", .l: "C", .r: "V", .start: "Return", .select: "Right Shift",
        .up: "Up", .down: "Down", .left: "Left", .right: "Right",
    ]

    static let keySection = "player1"
    static let hotkeySection = "KeyMap"

    public init(config: IniFile, keybinds: IniFile) {
        self.init()
        for button in GBAButton.allCases {
            if let key = keybinds.value(button.rawValue, in: Self.keySection) { keys[button] = key }
        }
        for hotkey in GameHotkey.allCases {
            if let value = config.value(hotkey.rawValue, in: Self.hotkeySection) { hotkeys[hotkey] = value }
        }
    }

    /// Writes only what differs from the files, so an untouched line keeps its spacing and its spelling.
    public func apply(config: inout IniFile, keybinds: inout IniFile) {
        let before = ControlSettings(config: config, keybinds: keybinds)
        for button in GBAButton.allCases {
            let key = keys[button] ?? "None"
            if key.caseInsensitiveCompare(before.keys[button] ?? "") != .orderedSame {
                keybinds.set(button.rawValue, to: key, in: Self.keySection)
            }
        }
        for hotkey in GameHotkey.allCases {
            let value = hotkeys[hotkey] ?? ""
            if value != before.hotkeys[hotkey] { config.set(hotkey.rawValue, to: value, in: Self.hotkeySection) }
        }
    }

    // MARK: Conflicts

    /// Other buttons that use the same key.
    public func buttons(sharingKeyOf button: GBAButton) -> [GBAButton] {
        guard let key = keys[button], key.caseInsensitiveCompare("None") != .orderedSame else { return [] }
        return GBAButton.allCases.filter { $0 != button && keys[$0]?.caseInsensitiveCompare(key) == .orderedSame }
    }

    /// Shortcuts with no modifier that a button's key also starts, such as DisplayPerf for "F".
    /// The game would do both.
    public func hotkeys(sharingKeyOf button: GBAButton) -> [GameHotkey] {
        guard let key = keys[button], key.caseInsensitiveCompare("None") != .orderedSame else { return [] }
        return GameHotkey.allCases.filter { hotkeys[$0]?.caseInsensitiveCompare(key) == .orderedSame }
    }

    // MARK: Files

    /// keybinds.ini pads its keys to 6 characters ("select = Right Shift").
    static let keyColumn = 6

    /// What a new keybinds.ini holds, in the generic recomp-ui format the game reads.
    public static let defaultKeybinds: String = {
        var text = """
        # Game Boy Advance keyboard keybinds, written by Metroid Advance Launcher Plus.
        # Use SDL key names, or "None" to leave a button unbound.


        """
        text += "[player1]\n"
        for button in GBAButton.allCases {
            text += button.rawValue.padding(toLength: keyColumn, withPad: " ", startingAt: 0) + " = " + defaultKeys[button]! + "\n"
        }
        return text
    }()

    public static func read(game: URL) -> ControlSettings {
        ControlSettings(config: .read(GameSettingsFiles.config(game: game)), keybinds: .read(GameSettingsFiles.keybinds(game: game)))
    }

    /// Writes only the keys that changed; every other line of both files stays as it was.
    public func write(game: URL) throws {
        let configURL = GameSettingsFiles.config(game: game), keybindsURL = GameSettingsFiles.keybinds(game: game)
        var config = IniFile.read(configURL)
        var keybinds = IniFile.read(keybindsURL, keyWidth: Self.keyColumn, fallback: Self.defaultKeybinds)
        let oldConfig = config.text, oldKeybinds = keybinds.text
        apply(config: &config, keybinds: &keybinds)
        if config.text != oldConfig { try config.text.write(to: configURL, atomically: true, encoding: .utf8) }
        try keybinds.write(to: keybindsURL, unlessSameAs: oldKeybinds)
    }
}
