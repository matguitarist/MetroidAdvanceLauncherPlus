import Foundation

/// How the launcher starts MetroidFusionRecomp (S-005).
public enum GameLaunch {
    /// Straight into the game with the player's ROM and the profile's save, skipping the game's own
    /// launcher. `--bios-hle` runs gbarecomp's BIOS stand-in, so no BIOS file is needed (research [V]).
    public static func arguments(rom: URL, save: URL, extra: [String] = []) -> [String] {
        ["--rom", rom.path, "--bios-hle", "--save", save.path, "--no-launcher"] + extra
    }

    /// The game reads only a plain .gba on disk. A plain file is passed where it is. One in a .zip or
    /// .7z is unpacked into a private folder under `root` (mode 700) for this run only; `discard`
    /// deletes it when the game quits. The owner's rule: never a lasting copy (CLAUDE.md).
    public struct ROMFile: Sendable, Equatable {
        /// The path to pass with --rom.
        public var url: URL
        /// The private folder holding the temporary copy, nil when the ROM is passed in place.
        public var temporaryFolder: URL?

        public func discard() {
            if let temporaryFolder { try? FileManager.default.removeItem(at: temporaryFolder) }
        }
    }

    public enum ROMProblem: Error, Equatable, Sendable {
        /// The ROM isn't where it was (moved, renamed, disk unplugged).
        case missing
        /// It's there but no longer the checked ROM.
        case changed
        /// The temporary copy couldn't be written.
        case unwritable
    }

    /// Prepares the ROM for one run, or for a build. `rom.sha1` is the hash it had when it was checked.
    public static func prepareROM(_ rom: ROMCheck.ROM, root: URL) async throws(ROMProblem) -> ROMFile {
        let fm = FileManager.default
        guard fm.fileExists(atPath: rom.url.path) else { throw .missing }
        if rom.kind == .file {
            return ROMFile(url: rom.url, temporaryFolder: nil)
        }
        guard let bytes = try? await ROMCheck.read(rom.member, in: rom.url, kind: rom.kind) else { throw .missing }
        guard ROMCheck.sha1(bytes) == rom.sha1 else { throw .changed }

        let folder = root.appending(path: "rom-\(UUID().uuidString)", directoryHint: .isDirectory)
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let file = folder.appending(path: SupportedROM.fileName)
            guard fm.createFile(atPath: file.path, contents: bytes, attributes: [.posixPermissions: 0o600]) else { throw ROMProblem.unwritable }
            return ROMFile(url: file, temporaryFolder: folder)
        } catch {
            try? fm.removeItem(at: folder)
            throw .unwritable
        }
    }

    /// Removes temporary ROM folders a crash or a forced quit left behind. Called at launch.
    public static func removeLeftoverROMs(in root: URL) {
        let fm = FileManager.default
        for folder in (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        where folder.lastPathComponent.hasPrefix("rom-") {
            try? fm.removeItem(at: folder)
        }
    }
}
