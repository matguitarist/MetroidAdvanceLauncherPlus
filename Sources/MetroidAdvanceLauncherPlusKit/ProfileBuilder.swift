import Foundation

/// Puts a freshly built game into a profile (S-004):
/// `<profiles>/<id>/game/` holds the game, `<profiles>/<id>/profile.json` says what it is.
/// Ported from SM Launcher Plus's ProfileBuilder: built in a staging folder, swapped in only when complete.
/// Only the executable, the libraries beside it (SDL2) and its `assets/` are copied; the build folder with the
/// generated code stays behind.
public enum ProfileBuilder {
    public enum Failure: Error, Equatable, Sendable {
        /// No game executable in the build folder.
        case missingExecutable
        /// Copying the files into place failed (disk full, permissions).
        case copyFailed(String)
    }

    /// What the launcher records about a profile, next to its game folder.
    public struct Info: Codable, Equatable, Sendable {
        /// The recipe the game was built from, "2026.12.02".
        public var version: String
        public var installedAt: Date
        /// The ROM the game was built from.
        public var romSHA1: String
        /// The game; absent in profiles made before Zero Mission (S-042), which are Fusion.
        public var game: Game?

        public init(game: Game? = nil, version: String, installedAt: Date = .now, romSHA1: String) {
            self.game = game
            self.version = version
            self.installedAt = installedAt
            self.romSHA1 = romSHA1
        }

        public static func read(from profile: URL) -> Info? {
            guard let data = try? Data(contentsOf: profile.appending(path: "profile.json")) else { return nil }
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try? decoder.decode(Info.self, from: data)
        }

        func write(to profile: URL) throws {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            try encoder.encode(self).write(to: profile.appending(path: "profile.json"), options: .atomic)
        }
    }

    /// Copies the built game in `build` (the executable and `assets/`) into `profile/game/` and writes
    /// `profile/profile.json`. `profile` is replaced only once the new game folder is complete.
    @discardableResult
    public static func install(build: URL, executable: String, profile: URL, info: Info) throws(Failure) -> URL {
        let fm = FileManager.default
        let binary = build.appending(path: executable)
        guard fm.isExecutableFile(atPath: binary.path) else { throw .missingExecutable }
        let staging = profile.deletingLastPathComponent().appending(path: profile.lastPathComponent + ".partial", directoryHint: .isDirectory)
        try? fm.removeItem(at: staging)
        var finished = false
        defer { if !finished { try? fm.removeItem(at: staging) } }
        let game = staging.appending(path: "game", directoryHint: .isDirectory)
        do {
            try fm.createDirectory(at: game, withIntermediateDirectories: true)
            try fm.copyItem(at: binary, to: game.appending(path: executable))
            for library in (try fm.contentsOfDirectory(atPath: build.path)) where library.hasSuffix(".dylib") {
                try fm.copyItem(at: build.appending(path: library), to: game.appending(path: library))
            }
            let assets = build.appending(path: "assets", directoryHint: .isDirectory)
            if fm.fileExists(atPath: assets.path) { try fm.copyItem(at: assets, to: game.appending(path: "assets")) }
            try fm.createDirectory(at: game.appending(path: "saves", directoryHint: .isDirectory), withIntermediateDirectories: true)
            try info.write(to: staging)
            if fm.fileExists(atPath: profile.path) { try fm.removeItem(at: profile) }
            try fm.moveItem(at: staging, to: profile)
        } catch {
            throw .copyFailed("\(error)")
        }
        finished = true
        return profile.appending(path: "game", directoryHint: .isDirectory)
    }

    /// Rebuild (S-031): swaps the new executable, libraries and `assets/` into an existing profile's
    /// `game/`, keeping everything else there (saves, config.ini, keybinds.ini, input.ini, logs).
    /// The new files are staged first; if a swap fails, the old ones are put back.
    @discardableResult
    public static func update(build: URL, executable: String, profile: URL, info: Info) throws(Failure) -> URL {
        let fm = FileManager.default
        let binary = build.appending(path: executable)
        guard fm.isExecutableFile(atPath: binary.path) else { throw .missingExecutable }
        let game = profile.appending(path: "game", directoryHint: .isDirectory)
        let staging = profile.appending(path: "game.partial", directoryHint: .isDirectory)
        let old = profile.appending(path: "game.old", directoryHint: .isDirectory)
        try? fm.removeItem(at: staging)
        try? fm.removeItem(at: old)
        defer { try? fm.removeItem(at: staging) }
        var names: [String] = []
        do {
            try fm.createDirectory(at: staging, withIntermediateDirectories: true)
            try fm.copyItem(at: binary, to: staging.appending(path: executable))
            names.append(executable)
            for library in (try fm.contentsOfDirectory(atPath: build.path)) where library.hasSuffix(".dylib") {
                try fm.copyItem(at: build.appending(path: library), to: staging.appending(path: library))
                names.append(library)
            }
            let assets = build.appending(path: "assets", directoryHint: .isDirectory)
            if fm.fileExists(atPath: assets.path) {
                try fm.copyItem(at: assets, to: staging.appending(path: "assets"))
                names.append("assets")
            }
            try fm.createDirectory(at: old, withIntermediateDirectories: true)
            try fm.createDirectory(at: game.appending(path: "saves", directoryHint: .isDirectory), withIntermediateDirectories: true)
        } catch {
            throw .copyFailed("\(error)")
        }
        var swapped: [String] = []
        do {
            for name in names {
                let current = game.appending(path: name)
                if fm.fileExists(atPath: current.path) { try fm.moveItem(at: current, to: old.appending(path: name)) }
                swapped.append(name)
                try fm.moveItem(at: staging.appending(path: name), to: current)
            }
            try info.write(to: profile)
        } catch {
            // Put the old game back as it was.
            for name in swapped {
                let current = game.appending(path: name), previous = old.appending(path: name)
                if fm.fileExists(atPath: previous.path) {
                    try? fm.removeItem(at: current)
                    try? fm.moveItem(at: previous, to: current)
                }
            }
            try? fm.removeItem(at: old)
            throw .copyFailed("\(error)")
        }
        try? fm.removeItem(at: old)
        return game
    }

    /// True when the file carries com.apple.quarantine. A game built on this Mac never does.
    public static func isQuarantined(_ file: URL) -> Bool {
        getxattr(file.path, "com.apple.quarantine", nil, 0, 0, XATTR_NOFOLLOW) >= 0
    }
}
