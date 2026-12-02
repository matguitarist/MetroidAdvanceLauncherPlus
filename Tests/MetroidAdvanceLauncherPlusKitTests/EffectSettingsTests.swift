import Foundation
import ShaderKit
import Testing
@testable import MetroidAdvanceLauncherPlusKit

struct EffectSettingsTests {
    private func tempGame() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "EffectSettingsTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func noEffectByDefaultAndNoVariables() throws {
        let game = try tempGame()
        defer { try? FileManager.default.removeItem(at: game) }
        #expect(EffectSettings.read(game: game) == EffectSettings())
        #expect(GameLaunch.effectEnvironment(game: game).isEmpty)
    }

    @Test func roundTripKeepsEachEffectsValues() throws {
        let game = try tempGame()
        defer { try? FileManager.default.removeItem(at: game) }
        let crt = try #require(EffectCatalog.effect(id: "crt-arcade"))
        let lcd = try #require(EffectCatalog.effect(id: "lcd-grid"))
        var settings = EffectSettings(effectID: "crt-arcade")
        settings.set(0.25, for: crt.parameters[0], of: crt)
        settings.set(9, for: lcd.parameters[0], of: lcd)        // clamped to 1
        try settings.write(game: game)
        let read = EffectSettings.read(game: game)
        #expect(read == settings)
        #expect(read.values(for: crt)[crt.parameters[0].id] == 0.25)
        #expect(read.values(for: lcd)[lcd.parameters[0].id] == 1)
        var reset = read
        reset.restoreDefaults(of: crt)
        #expect(reset.values(for: crt)[crt.parameters[0].id] == crt.parameters[0].defaultValue)
    }

    @Test func unknownEffectReadsAsNone() throws {
        let game = try tempGame()
        defer { try? FileManager.default.removeItem(at: game) }
        try Data("[Effect]\neffect = gone\n".utf8).write(to: EffectSettings.file(game: game))
        #expect(EffectSettings.read(game: game).effectID == nil)
    }

    @Test func environmentWritesTheProgramAndValues() throws {
        let game = try tempGame()
        defer { try? FileManager.default.removeItem(at: game) }
        let lcd = try #require(EffectCatalog.effect(id: "lcd-grid"))
        var settings = EffectSettings(effectID: "lcd-grid")
        settings.set(0.75, for: lcd.parameters[0], of: lcd)
        try settings.write(game: game)
        let env = GameLaunch.effectEnvironment(game: game)
        let path = try #require(env["GBARECOMP_METAL_EFFECT"])
        #expect(path == EffectSettings.programFolder(game: game).appending(path: "lcd-grid.metal").path)
        #expect(try String(contentsOfFile: path, encoding: .utf8) == lcd.program)
        #expect(env["GBARECOMP_METAL_EFFECT_PARAMS"] == "0.75,0.35,1.15")
    }
}
