import Foundation
import Testing
@testable import MetroidAdvanceLauncherPlusKit

@Suite struct GameSettingsTests {
    /// What gbarecomp's own launcher writes, with a section we don't own.
    let gameWritten = """
    [Touch]
    pad_visible = 0

    [Launcher]
    scale = 3
    fullscreen = 0
    linear_filter = 1
    integer_scale = 1
    scanlines = 1
    scanline_strength = 60
    sharp_filter = 0
    screen = backlit
    volume = 80
    player_guid = abc

    [Audio]
    enhanced = 1
    """

    @Test func readsWhatTheGameWrote() {
        let config = IniFile(text: gameWritten)
        let display = DisplaySettings(config: config)
        #expect(display.scale == 3)
        #expect(display.filter == .smooth)
        #expect(display.integerScale && display.scanlines && display.scanlineStrength == 60)
        #expect(display.screen == .backlit)
        let sound = SoundSettings(config: config)
        #expect(sound.volume == 80 && sound.enhanced)
    }

    @Test func writesOnlyItsKeys() {
        var config = IniFile(text: gameWritten)
        var display = DisplaySettings(config: config)
        display.filter = .sharp
        display.window = .fullscreen
        display.apply(config: &config)
        #expect(config.value("sharp_filter", in: "Launcher") == "1")
        #expect(config.value("linear_filter", in: "Launcher") == "0")
        #expect(config.value("player_guid", in: "Launcher") == "abc")
        #expect(config.value("pad_visible", in: "Touch") == "0")
        #expect(DisplaySettings(config: config) == display)
    }

    @Test func defaultsWhenTheFileIsMissing() {
        let display = DisplaySettings(config: IniFile(text: ""))
        #expect(display == DisplaySettings())
        #expect(SoundSettings(config: IniFile(text: "")).volume == 100)
    }

    @Test func clampsOutOfRangeValues() {
        let config = IniFile(text: "[Launcher]\nscale = 40\nscanline_strength = 300\nvolume = -5\nscreen = nonsense\n")
        let display = DisplaySettings(config: config)
        #expect(display.scale == DisplaySettings.scaleRange.upperBound)
        #expect(display.scanlineStrength == 100)
        #expect(display.screen == .raw)
        #expect(SoundSettings(config: config).volume == 0)
    }

    @Test func argumentsTheRuntimeParses() {
        var display = DisplaySettings()
        display.window = .fullscreen
        display.screen = .classic
        let arguments = display.arguments
        #expect(arguments.contains("--fullscreen=1"))
        #expect(arguments.firstIndex(of: "--screen").map { arguments[$0 + 1] } == "classic")
        #expect(!DisplaySettings().arguments.contains { $0.hasPrefix("--fullscreen") })
        #expect(SoundSettings().arguments == ["--volume", "100"])
    }

    @Test func roundTripsThroughFiles() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try gameWritten.write(to: GameSettingsFiles.config(game: folder), atomically: true, encoding: .utf8)
        var sound = SoundSettings.read(game: folder)
        sound.volume = 35
        try sound.write(game: folder)
        #expect(SoundSettings.read(game: folder).volume == 35)
        #expect(DisplaySettings.read(game: folder).screen == .backlit)
    }

    @Test func zeroMissionSwitchesBecomeVariables() {
        var sound = SoundSettings()
        #expect(sound.environment.isEmpty)
        sound.quietLowHealth = true
        sound.clearerMusic = true
        #expect(sound.environment == ["MZM_QUIET_LOW_HEALTH": "1", "MZM_MUSIC_21KHZ": "1"])
        var config = IniFile(text: "")
        sound.apply(config: &config)
        let back = SoundSettings(config: config)
        #expect(back.quietLowHealth && back.clearerMusic)
        #expect(back.arguments == ["--volume", "100"])
    }
}

@Suite struct ControlSettingsTests {
    @Test func defaultsMatchGbarecomp() {
        let controls = ControlSettings(config: IniFile(text: ""), keybinds: IniFile(text: ""))
        #expect(controls.keys[.a] == "X" && controls.keys[.b] == "Z" && controls.keys[.select] == "Right Shift")
        #expect(controls.hotkeys[.fullscreen] == "Alt+Return" && controls.hotkeys[.turbo] == "Tab")
    }

    @Test func roundTripsKeysAndShortcuts() {
        var config = IniFile(text: "[KeyMap]\nPause = Shift+P\n")
        var keybinds = IniFile(text: ControlSettings.defaultKeybinds, keyWidth: 6)
        var controls = ControlSettings(config: config, keybinds: keybinds)
        controls.keys[.a] = "Space"
        controls.hotkeys[.turbo] = ""
        controls.hotkeys[.windowBigger] = "Ctrl+Up"
        controls.apply(config: &config, keybinds: &keybinds)
        #expect(keybinds.text.contains("a      = Space"))
        #expect(config.value("Turbo", in: "KeyMap") == "")
        #expect(config.value("WindowBigger", in: "KeyMap") == "Ctrl+Up")
        #expect(config.value("Pause", in: "KeyMap") == "Shift+P")
        #expect(ControlSettings(config: config, keybinds: keybinds) == controls)
    }

    @Test func untouchedFilesStayTheSame() {
        var config = IniFile(text: "[KeyMap]\nFullscreen=Alt+Return\n")
        var keybinds = IniFile(text: "[player1]\na=x\n")
        let before = (config.text, keybinds.text)
        ControlSettings(config: config, keybinds: keybinds).apply(config: &config, keybinds: &keybinds)
        #expect(config.text == before.0 && keybinds.text == before.1)
    }

    @Test func padMappingReadsWhatTheGameSeeded() {
        let seeded = """
        ; Game Boy Advance controller mapping.

        [mapping]
        a           = a
        b           = b
        right2      = leftx+
        r           = none
        """
        var input = IniFile(text: seeded, keyWidth: 11)
        var pad = PadMapping(input: input)
        #expect(pad.sources[.a] == "a" && pad.sources[.r] == "none" && pad.sources[.l] == "leftshoulder")
        pad.sources[.a] = "b"
        pad.sources[.b] = "a"
        pad.apply(input: &input)
        #expect(input.text.contains("a           = b") && input.text.contains("right2      = leftx+"))
        #expect(PadMapping(input: input) == pad)
    }

    @Test func findsConflicts() {
        var controls = ControlSettings()
        controls.keys[.b] = "X"
        #expect(controls.buttons(sharingKeyOf: .a) == [.b])
        controls.keys[.l] = "F"
        #expect(controls.hotkeys(sharingKeyOf: .l) == [.displayPerf])
    }
}
