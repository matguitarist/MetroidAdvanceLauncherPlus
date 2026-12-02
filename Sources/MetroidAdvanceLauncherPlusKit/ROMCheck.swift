import ArchiveKit
import CryptoKit
import Foundation

/// Recognizes the player's own ROM of one of the games (S-001, S-040): a .gba file, or a .zip or .7z holding one.
/// The ROM is read where it is, into memory; nothing is unpacked to disk or copied.
/// Ported from SM Launcher Plus's ROMCheck, with the GBA header instead of the SNES one.
public enum ROMCheck {
    public enum Kind: String, Codable, Sendable { case file, zip, sevenZip = "7z" }

    /// A checked, supported ROM.
    public struct ROM: Equatable, Sendable {
        public var url: URL
        public var game: Game
        public var kind: Kind
        /// The ROM's name inside the archive, or "" for a plain file.
        public var member: String
        public var sha1: String

        public init(url: URL, game: Game = .fusion, kind: Kind, member: String, sha1: String) {
            self.url = url
            self.game = game
            self.kind = kind
            self.member = member
            self.sha1 = sha1
        }
    }

    /// Why a file isn't the supported ROM. The app turns each into a sentence (Models.swift).
    public enum Problem: Error, Equatable, Sendable {
        /// Not a .gba, .zip or .7z, or no GBA header inside.
        case notROM
        case unreadable
        case zipWithoutROM
        case zipWithSeveralROMs
        /// Smaller than a header, or larger than the biggest GBA cartridge.
        case wrongSize
        /// A GBA ROM of another game, with its internal title.
        case otherGame(String)
        /// One of the games, but another region (Europe, Japan, China).
        case otherVersion(Game)
        /// One of the games, USA, but not the original bytes.
        case patched(Game)

        /// The game when the file is one of ours but not the supported copy (yellow on the welcome page);
        /// nil when it isn't recognized at all (red).
        public var game: Game? {
            switch self {
            case .patched(let game), .otherVersion(let game): game
            default: nil
            }
        }
    }

    static let romExtensions: Set<String> = ["gba", "agb", "bin"]
    /// The largest GBA cartridge; anything bigger isn't read.
    static let maxBytes = 32 * 1024 * 1024

    /// Checks a .gba, .zip or .7z file.
    public static func check(_ url: URL) async throws(Problem) -> ROM {
        let ext = url.pathExtension.lowercased()
        if romExtensions.contains(ext) {
            guard let size = fileSize(url) else { throw .unreadable }
            guard size <= maxBytes else { throw .wrongSize }
            guard let data = try? Data(contentsOf: url) else { throw .unreadable }
            let found = try identify(data)
            return ROM(url: url, game: found.game, kind: .file, member: "", sha1: found.sha1)
        }
        guard let kind: Kind = ext == "zip" ? .zip : ext == "7z" ? .sevenZip : nil else { throw .notROM }
        let entries: [String]
        do { entries = kind == .zip ? try Zip.names(url) : try await AnyArchive.names(url) } catch { throw .unreadable }
        let roms = entries.filter { ($0 as NSString).pathExtension.lowercased() == "gba" && !$0.hasPrefix("__MACOSX/") }
        guard !roms.isEmpty else { throw .zipWithoutROM }
        guard roms.count == 1 else { throw .zipWithSeveralROMs }
        let data: Data
        do { data = try await read(roms[0], in: url, kind: kind) } catch ArchiveError.tooLarge { throw .wrongSize } catch { throw .unreadable }
        let found = try identify(data)
        return ROM(url: url, game: found.game, kind: kind, member: roms[0], sha1: found.sha1)
    }

    /// One member of a .zip or .7z, read into memory (ArchiveKit's `tooLarge` past `maxBytes`); the file itself for a plain one.
    static func read(_ member: String, in url: URL, kind: Kind) async throws -> Data {
        switch kind {
        case .file: try Data(contentsOf: url)
        case .zip: try await Zip.read(member, from: url, limit: maxBytes)
        case .sevenZip: try await AnyArchive.read(member, from: url, limit: maxBytes)
        }
    }

    /// Checks a ROM's bytes and returns its game and SHA-1. `supported` is each game's hash to accept;
    /// tests pass the hash of a made-up ROM.
    public static func identify(_ data: Data, supported: [Game: String] = Dictionary(uniqueKeysWithValues: Game.allCases.map { ($0, $0.sha1) }))
        throws(Problem) -> (game: Game, sha1: String) {
        guard data.count >= 0xC0, data.count <= maxBytes else { throw .wrongSize }
        let hash = sha1(data)
        if let game = Game.allCases.first(where: { data.count == $0.size && supported[$0] == hash }) { return (game, hash) }

        let header = Header(data)
        guard header.isValid else { throw .notROM }
        // Other releases share the first three letters: AMTP, AMTJ, BMXP, BMXJ, …
        if let game = Game.with(gameCode: header.gameCode) {
            throw header.gameCode == game.gameCode ? .patched(game) : .otherVersion(game)
        }
        throw .otherGame(header.title.isEmpty ? header.gameCode : header.title)
    }

    /// The SHA-1 of the bytes, in lowercase hex, as the title's game.toml writes it.
    public static func sha1(_ data: Data) -> String {
        Insecure.SHA1.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// The GBA cartridge header: a 12-byte title at 0xA0, a 4-letter game code at 0xAC, the fixed
    /// byte 0x96 at 0xB2, and a complement check over 0xA0...0xBC at 0xBD.
    struct Header {
        var title = ""
        var gameCode = ""
        var isValid = false

        init(_ data: Data) {
            let base = data.startIndex
            guard data.count >= 0xC0 else { return }
            func text(_ range: Range<Int>) -> String {
                String(decoding: data[(base + range.lowerBound)..<(base + range.upperBound)].map { (0x20...0x7E).contains($0) ? $0 : 0x20 }, as: UTF8.self)
                    .trimmingCharacters(in: .whitespaces)
            }
            title = text(0xA0..<0xAC)
            gameCode = text(0xAC..<0xB0)
            var sum = 0
            for i in 0xA0...0xBC { sum &-= Int(data[base + i]) }
            let complement = UInt8(truncatingIfNeeded: sum &- 0x19)
            isValid = data[base + 0xB2] == 0x96 && data[base + 0xBD] == complement
        }
    }

    private static func fileSize(_ url: URL) -> Int? {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue
    }
}
