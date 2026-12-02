import CryptoKit
import DownloadKit
import Foundation
import ProcessKit

/// What the build needs beyond Apple's Command Line Tools (S-002), pinned like the sources:
/// CMake and Ninja as their official release binaries checked against SHA-256, and SDL2 and FreeType
/// built once from their own sources with them. The game then depends only on macOS and the SDL2
/// library that sits next to it, never on Homebrew.
///
/// Everything goes in `<data>/Tools/`:
/// - `cmake-4.5.1/`, `ninja-1.13.2/`   unpacked releases, each with a `.sha256` of the archive it came from
/// - `src/<name>/`                     library sources and their build folders
/// - `libs-<key>/`                     the built libraries; `key` changes with any pin or option
extension BuildRecipe {
    /// A tool downloaded as an archive from its project's releases.
    public struct Tool: Codable, Equatable, Sendable {
        public var name: String
        public var version: String
        public var url: URL
        public var sha256: String
        /// The executable inside the unpacked archive.
        public var executable: String

        public init(name: String, version: String, url: URL, sha256: String, executable: String) {
            self.name = name
            self.version = version
            self.url = url
            self.sha256 = sha256
            self.executable = executable
        }

        public var folderName: String { "\(name)-\(version)" }
    }

    /// A library built from source at a commit, with its CMake options.
    public struct Library: Codable, Equatable, Sendable {
        public var source: Source
        public var options: [String]

        public init(source: Source, options: [String]) {
            self.source = source
            self.options = options
        }
    }

    public static let cmake = Tool(
        name: "cmake", version: "4.5.1",
        url: URL(string: "https://github.com/Kitware/CMake/releases/download/v4.5.1/cmake-4.5.1-macos-universal.tar.gz")!,
        sha256: "e1fb288543e4eb2a410e385ecebc64323bda51f0205782f2b094ccd5d572ca2d",
        executable: "cmake-4.5.1-macos-universal/CMake.app/Contents/bin/cmake")

    public static let ninja = Tool(
        name: "ninja", version: "1.13.2",
        url: URL(string: "https://github.com/ninja-build/ninja/releases/download/v1.13.2/ninja-mac.zip")!,
        sha256: "c99048673aa765960a99cf10c6ddb9f1fad506099ff0a0e137ad8960a88f321b",
        executable: "ninja")

    public static let bundledLibraries: [Library] = [
        Library(source: Source(name: "SDL2", repository: URL(string: "https://github.com/libsdl-org/SDL")!,
                               commit: "5d249570393f7a37e037abf22cd6012a4cc56a71", path: "SDL2"),
                // A library the game finds next to itself (@rpath), with nothing of the tests.
                options: ["-DSDL_SHARED=ON", "-DSDL_STATIC=OFF", "-DSDL_TEST=OFF", "-DCMAKE_INSTALL_NAME_DIR=@rpath"]),
        Library(source: Source(name: "FreeType", repository: URL(string: "https://github.com/freetype/freetype")!,
                               commit: "37515cf56ba3349656049edbed89ffc6f6466f2d", path: "FreeType"),
                // Linked into the game. Only zlib, which macOS has; HVF needs Apple's private SDK.
                options: ["-DBUILD_SHARED_LIBS=OFF", "-DFT_DISABLE_BZIP2=ON", "-DFT_DISABLE_PNG=ON", "-DFT_DISABLE_HARFBUZZ=ON",
                          "-DFT_DISABLE_BROTLI=ON", "-DFT_DISABLE_HVF=ON", "-DFT_REQUIRE_ZLIB=ON"]),
    ]

    /// Names the built libraries' folder: the same pins and options give the same folder.
    public var librariesKey: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = (try? encoder.encode(libraries)) ?? Data()
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined().prefix(12).description
    }
}

public enum BuildTools {
    /// Where building happens: `caches` (~/Library/Caches/<app>), or `temporary` when that path has a space.
    /// Build scripts don't all survive one: SDL2's install loses its own library in "Application Support".
    public static func root(caches: URL, temporary: URL) -> URL {
        caches.path.contains(" ") ? temporary : caches
    }

    /// The oldest macOS the game and its libraries are built for.
    public static let deploymentTarget = "14.0"

    /// CMake settings every build gets: Ninja, Release, Apple silicon, and never a library from Homebrew.
    static func commonCMake(ninja: URL) -> [String] {
        ["-G", "Ninja", "-DCMAKE_BUILD_TYPE=Release", "-DCMAKE_MAKE_PROGRAM=\(ninja.path)",
         "-DCMAKE_OSX_ARCHITECTURES=arm64", "-DCMAKE_OSX_DEPLOYMENT_TARGET=\(deploymentTarget)",
         "-DCMAKE_IGNORE_PREFIX_PATH=/opt/homebrew;/usr/local"]
    }

    /// The PATH the build tools run with: Ninja and the system, nothing else.
    static func path(ninja: URL) -> String { "\(ninja.deletingLastPathComponent().path):/usr/bin:/bin:/usr/sbin:/sbin" }

    /// Gets every tool and library the recipe needs into `folder`, reusing what's there and checked.
    public static func prepare(recipe: BuildRecipe, folder: URL, cancel: Shell.CancelFlag? = nil,
                               log: @escaping @Sendable (String) -> Void = { _ in }) async throws -> GameBuilder.Toolchain {
        guard GameBuilder.Toolchain.hasCommandLineTools() else { throw GameBuilder.Failure.missingTools(["Command Line Tools"]) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let cmake = try await tool(recipe.cmake, in: folder, log: log)
        let ninja = try await tool(recipe.ninja, in: folder, log: log)
        let prefix = try await libraries(recipe, cmake: cmake, ninja: ninja, in: folder, cancel: cancel, log: log)
        return GameBuilder.Toolchain(cmake: cmake, ninja: ninja, prefix: prefix)
    }

    /// The tool's executable: reused when its folder came from the recipe's archive, downloaded otherwise.
    static func tool(_ tool: BuildRecipe.Tool, in folder: URL, log: @escaping @Sendable (String) -> Void) async throws -> URL {
        let fm = FileManager.default
        let home = folder.appending(path: tool.folderName, directoryHint: .isDirectory)
        let executable = home.appending(path: tool.executable)
        switch toolState(tool, in: folder) {
        case .ready: return executable
        case .mismatch:
            log("\(tool.folderName) in Tools isn't the one the recipe names; downloading it again")
            try? fm.removeItem(at: home)
        case .missing:
            try? fm.removeItem(at: home)
        }
        log("Downloading \(tool.folderName)")
        let archive = folder.appending(path: "downloads/\(tool.url.lastPathComponent)")
        defer { try? fm.removeItem(at: archive) }
        do {
            try await Download.file(tool.url, to: archive, sha256: tool.sha256,
                                    options: DownloadOptions(userAgent: "MetroidAdvanceLauncherPlus", retry: .standard))
        } catch DownloadError.checksumMismatch {
            throw GameBuilder.Failure.damagedTool(tool.folderName)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .timedOut {
            throw GameBuilder.Failure.timedOut(tool.folderName)
        } catch {
            throw GameBuilder.Failure.fetch("\(tool.folderName): \(error)")
        }
        let partial = folder.appending(path: tool.folderName + ".partial", directoryHint: .isDirectory)
        try? fm.removeItem(at: partial)
        try fm.createDirectory(at: partial, withIntermediateDirectories: true)
        // macOS's tar (bsdtar) reads .tar.gz and .zip alike.
        let unpacked = try await Shell.run("/usr/bin/tar", ["-xf", archive.path, "-C", partial.path],
                                           options: Shell.Options(stderr: .merged, timeout: .seconds(300)))
        guard unpacked.succeeded, fm.isExecutableFile(atPath: partial.appending(path: tool.executable).path) else {
            try? fm.removeItem(at: partial)
            throw GameBuilder.Failure.damagedTool(tool.folderName)
        }
        try Data(tool.sha256.utf8).write(to: partial.appending(path: ".sha256"))
        try fm.moveItem(at: partial, to: home)
        return executable
    }

    public enum ToolState: Equatable, Sendable { case ready, mismatch, missing }

    /// Whether `Tools/` already holds this tool as the recipe names it.
    public static func toolState(_ tool: BuildRecipe.Tool, in folder: URL) -> ToolState {
        let home = folder.appending(path: tool.folderName, directoryHint: .isDirectory)
        guard FileManager.default.fileExists(atPath: home.path) else { return .missing }
        let recorded = (try? String(contentsOf: home.appending(path: ".sha256"), encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard recorded == tool.sha256, FileManager.default.isExecutableFile(atPath: home.appending(path: tool.executable).path) else { return .mismatch }
        return .ready
    }

    /// The folder the libraries are installed in, built once per `librariesKey`.
    static func libraries(_ recipe: BuildRecipe, cmake: URL, ninja: URL, in folder: URL, cancel: Shell.CancelFlag?,
                          log: @escaping @Sendable (String) -> Void) async throws -> URL {
        let fm = FileManager.default
        guard !folder.path.contains(" ") else { throw GameBuilder.Failure.pathWithSpace(folder.path) }
        let prefix = folder.appending(path: "libs-\(recipe.librariesKey)", directoryHint: .isDirectory)
        let complete = prefix.appending(path: ".complete")
        if fm.fileExists(atPath: complete.path) { return prefix }
        // A half-built folder from a cancelled build starts over.
        try? fm.removeItem(at: prefix)
        let sources = folder.appending(path: "src", directoryHint: .isDirectory)
        try fm.createDirectory(at: sources, withIntermediateDirectories: true)
        let environment = ["PATH": path(ninja: ninja)]
        for library in recipe.libraries {
            let name = library.source.name
            let source = sources.appending(path: library.source.path, directoryHint: .isDirectory)
            let build = sources.appending(path: library.source.path + "-build", directoryHint: .isDirectory)
            try await GameBuilder.checkout(library.source, into: source, cancel: cancel, log: log)
            try? fm.removeItem(at: build)
            log("Building \(name)")
            for arguments in [["-S", source.path, "-B", build.path, "-DCMAKE_INSTALL_PREFIX=\(prefix.path)"] + commonCMake(ninja: ninja) + library.options,
                              ["--build", build.path],
                              ["--install", build.path]] {
                let tail = GameBuilder.TailLines(keep: 6)
                let output = try await Shell.run(cmake.path, arguments, options: Shell.Options(
                    directory: folder, environment: environment, stdout: .capture, stderr: .merged, timeout: .seconds(1800), cancel: cancel,
                    onLine: { line in tail.add(line); log(line) }))
                if output.cancelled { throw CancellationError() }
                guard output.succeeded else { throw GameBuilder.Failure.library(name, tail.lines.joined(separator: "\n")) }
            }
            try? fm.removeItem(at: build)
        }
        try Data(recipe.librariesKey.utf8).write(to: complete)
        return prefix
    }
}
