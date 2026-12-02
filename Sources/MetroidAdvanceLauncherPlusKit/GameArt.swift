import Foundation
import ImageIO

/// The player's own pictures and manual for a game, from their emulation front-end's media folder (S-043).
/// Read where they are, never copied: the launcher ships no Nintendo art, and keeps none.
/// Layouts covered: ES-DE and EmulationStation (`<root>/<kind>/<name>.<ext>`, where root is the system's
/// folder, e.g. `~/Emulation/Media/gba`) and RetroArch's thumbnails (`Named_Boxarts`, `Named_Snaps`, …).
public struct GameArt: Equatable, Sendable {
    /// Fan art, else a screenshot: the Play page's backdrop.
    public var backdrop: URL?
    /// The game's logo (wheel, marquee): shown in place of the title.
    public var logo: URL?
    /// Box art, for the sidebar and the welcome page.
    public var box: URL?
    /// The manual, a PDF.
    public var manual: URL?

    public init(backdrop: URL? = nil, logo: URL? = nil, box: URL? = nil, manual: URL? = nil) {
        self.backdrop = backdrop
        self.logo = logo
        self.box = box
        self.manual = manual
    }

    public var isEmpty: Bool { backdrop == nil && logo == nil && box == nil && manual == nil }

    /// The folder names each kind goes by, in order of preference.
    static let backdropFolders = ["fanart", "screenshots", "titlescreens", "Named_Snaps", "Named_Titles"]
    static let logoFolders = ["logos", "wheel", "marquees", "Named_Logos"]
    static let boxFolders = ["2dboxes", "covers", "boxart", "box2dfront", "Named_Boxarts", "3dboxes"]
    static let manualFolders = ["manuals"]
    static let imageExtensions = ["png", "jpg", "jpeg", "heic", "webp"]

    /// Where front-ends keep Game Boy Advance media, in the player's home folder. Missing ones are skipped.
    public static func standardRoots(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [URL] {
        [
            "Emulation/Media/gba",
            "ES-DE/downloaded_media/gba",
            ".emulationstation/downloaded_media/gba",
            "Library/Application Support/RetroArch/thumbnails/Nintendo - Game Boy Advance",
        ].map { home.appending(path: $0, directoryHint: .isDirectory) }
    }

    /// The names a game's files may have: the player's ROM file name first (front-ends name media after
    /// it), then the game's release names. RetroArch writes &*/:`<>?\\| as _.
    static func names(for game: Game, romFile: String?) -> [String] {
        var names: [String] = []
        if let romFile {
            let stem = (romFile as NSString).deletingPathExtension
            if !stem.isEmpty { names.append(stem) }
        }
        names += game.releaseNames
        let retroArch = names.map { String($0.map { "&*/:`<>?\\|".contains($0) ? "_" : $0 }) }
        var seen = Set<String>()
        return (names + retroArch).filter { seen.insert($0).inserted }
    }

    /// The first root that has anything for the game wins, so art from two front-ends is never mixed.
    public static func find(for game: Game, romFile: String?, in roots: [URL]) -> GameArt {
        let names = names(for: game, romFile: romFile)
        for root in roots where FileManager.default.fileExists(atPath: root.path) {
            let art = GameArt(
                backdrop: first(in: root, folders: backdropFolders, names: names, extensions: imageExtensions),
                logo: first(in: root, folders: logoFolders, names: names, extensions: imageExtensions),
                box: first(in: root, folders: boxFolders, names: names, extensions: imageExtensions),
                manual: first(in: root, folders: manualFolders, names: names, extensions: ["pdf"]))
            if !art.isEmpty { return art }
        }
        return GameArt()
    }

    static func first(in root: URL, folders: [String], names: [String], extensions: [String]) -> URL? {
        let fm = FileManager.default
        for folder in folders {
            let dir = root.appending(path: folder, directoryHint: .isDirectory)
            guard fm.fileExists(atPath: dir.path) else { continue }
            for name in names {
                for ext in extensions {
                    let file = dir.appending(path: "\(name).\(ext)")
                    if fm.fileExists(atPath: file.path) { return file }
                }
            }
        }
        return nil
    }

    /// A picture decoded at most `maxPixels` on its long side, off the main thread, straight from the
    /// player's file. Nothing is written anywhere.
    public static func image(at url: URL, maxPixels: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
