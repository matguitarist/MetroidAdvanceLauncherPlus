import Foundation

/// A battery save from another emulator, brought into a profile (S-006, S-044). Both games keep 32 KiB of
/// SRAM, written as-is by mGBA, RetroArch and the ports alike, so the file is used unchanged.
public enum SaveImport {
    public static let size = 32_768

    public enum Problem: Error, Equatable, Sendable {
        case unreadable
        /// Not 32 KiB, with the size it has.
        case wrongSize(Int)
    }

    /// The save's bytes, when it's the right size.
    public static func read(_ url: URL) throws(Problem) -> Data {
        guard let data = try? Data(contentsOf: url) else { throw .unreadable }
        guard data.count == size else { throw .wrongSize(data.count) }
        return data
    }

    /// Writes the save over the profile's, atomically. Back the old one up first (SaveBackup).
    public static func install(_ data: Data, as saveFile: URL) throws {
        try FileManager.default.createDirectory(at: saveFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: saveFile, options: .atomic)
    }

    /// Where the player's emulators keep a save for this game: next to the ROM, then the usual save
    /// folders. Only files that exist and are 32 KiB, newest first.
    public static func candidates(for game: Game, rom: URL?, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [URL] {
        var folders: [URL] = []
        if let rom { folders.append(rom.deletingLastPathComponent()) }
        folders += [
            "Emulation/Saves/gba",
            "ES-DE/saves/gba",
            "Library/Application Support/RetroArch/saves",
            "Library/Application Support/RetroArch/saves/mGBA",
            "Library/Application Support/OpenEmu/mGBA/Battery Saves",
        ].map { home.appending(path: $0, directoryHint: .isDirectory) }
        let names = GameArt.names(for: game, romFile: rom?.lastPathComponent)
        let fm = FileManager.default
        var found: [URL] = []
        for folder in folders {
            for name in names {
                for ext in ["srm", "sav"] {
                    let file = folder.appending(path: "\(name).\(ext)")
                    let size = (try? fm.attributesOfItem(atPath: file.path)[.size] as? NSNumber)?.intValue
                    if size == Self.size, !found.contains(file) { found.append(file) }
                }
            }
        }
        func modified(_ url: URL) -> Date { (try? fm.attributesOfItem(atPath: url.path)[.modificationDate] as? Date) ?? .distantPast }
        return found.sorted { modified($0) > modified($1) }
    }
}
