import Foundation
import ShaderKit

/// S-047: the profile's picture effect from ShaderKit, kept in effect.ini beside the game. Each effect
/// keeps its own values (`crt-arcade.scanlines = 0.5`), so switching back finds them as they were.
public struct EffectSettings: Equatable, Sendable {
    /// nil: no effect, the picture as the Display settings draw it.
    public var effectID: String?
    /// Keyed "<effect>.<parameter>".
    public var values: [String: Float] = [:]

    static let section = "Effect"
    static let valuesSection = "Values"

    public init(effectID: String? = nil, values: [String: Float] = [:]) {
        self.effectID = effectID
        self.values = values
    }

    public static func file(game: URL) -> URL { game.appending(path: "effect.ini") }
    /// Where the effect's program is written for the game to compile.
    public static func programFolder(game: URL) -> URL { game.appending(path: "effects") }

    public init(ini: IniFile) {
        let id = ini.value("effect", in: Self.section) ?? ""
        effectID = EffectCatalog.effect(id: id) == nil ? nil : id
        for (key, value) in ini.entries(in: Self.valuesSection) {
            if let v = Float(value), v.isFinite { values[key] = v }
        }
    }

    public func apply(ini: inout IniFile) {
        ini.set("effect", to: effectID ?? "", in: Self.section)
        for key in values.keys.sorted() {
            ini.set(key, to: String(format: "%g", Double(values[key]!)), in: Self.valuesSection)
        }
    }

    public var effect: Effect? { effectID.flatMap(EffectCatalog.effect(id:)) }

    /// The chosen effect's values by parameter, clamped, with defaults for the rest.
    public func values(for effect: Effect) -> [String: Float] {
        var chosen: [String: Float] = [:]
        for p in effect.parameters { chosen[p.id] = values["\(effect.id).\(p.id)"] }
        return Dictionary(uniqueKeysWithValues: zip(effect.parameters.map(\.id), effect.values(chosen)))
    }

    public mutating func set(_ value: Float, for parameter: EffectParameter, of effect: Effect) {
        values["\(effect.id).\(parameter.id)"] = min(max(value, parameter.range.lowerBound), parameter.range.upperBound)
    }

    public mutating func restoreDefaults(of effect: Effect) {
        for p in effect.parameters { values["\(effect.id).\(p.id)"] = nil }
    }

    public static func read(game: URL) -> EffectSettings { EffectSettings(ini: .read(file(game: game))) }

    public func write(game: URL) throws {
        let url = Self.file(game: game)
        let before = (try? String(contentsOf: url, encoding: .utf8))
        var ini = IniFile(text: "")
        apply(ini: &ini)
        try ini.write(to: url, unlessSameAs: before)
    }

    /// Writes the effect's program beside the game (fresh each launch, so a launcher update reaches
    /// it) and returns the variables the game reads; empty with no effect.
    public func environment(game: URL) throws -> [String: String] {
        guard let effect else { return [:] }
        let program = try effect.writeProgram(into: Self.programFolder(game: game))
        let ordered = values(for: effect)
        return ["GBARECOMP_METAL_EFFECT": program.path,
                "GBARECOMP_METAL_EFFECT_PARAMS": effect.valueList(ordered)]
    }
}

extension GameLaunch {
    /// The profile's picture effect as the variables the game reads; empty when there is none or it
    /// can't be written (the game then draws its picture as usual).
    public static func effectEnvironment(game: URL) -> [String: String] {
        (try? EffectSettings.read(game: game).environment(game: game)) ?? [:]
    }
}
