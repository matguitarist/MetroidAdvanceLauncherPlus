import Foundation
import ProcessKit
import Synchronization

/// Builds a game's port (`recipe.game`) from the player's ROM on this Mac (S-003): fetches the recipe's sources,
/// applies our patches, generates the game's code from the ROM with gbarecomp's `gba_recompile`, and
/// compiles it with CMake and Ninja. Nothing leaves the Mac; the generated code stays in `work`.
///
/// Folders, all under `work` (`<builds>/<game>-<recipe version>/`):
/// - `source/`     the title with its sources inside, kept for the next build of the same recipe
/// - `generator/`  the `gba_recompile` build, kept too
/// - `game/`       the game's build; holds code generated from the ROM, removed by `cleanUp`
public struct GameBuilder: Sendable {
    public enum Step: Int, CaseIterable, Sendable, Comparable {
        case sources, generate, compile, check

        public static func < (a: Step, b: Step) -> Bool { a.rawValue < b.rawValue }
    }

    public enum Failure: Error, Equatable, Sendable {
        /// Apple's Command Line Tools aren't on this Mac (S-002).
        case missingTools([String])
        /// A downloaded tool isn't the file the recipe names, or didn't unpack.
        case damagedTool(String)
        /// A library didn't build; its last lines are in the log.
        case library(String, String)
        /// The built game needs a library from outside macOS and its own folder, such as Homebrew's.
        case linksOutside([String])
        /// The build folder's path has a space, which build scripts don't survive.
        case pathWithSpace(String)
        /// git couldn't fetch a source: no connection, or GitHub refused.
        case fetch(String)
        /// A download got no answer at all: offline, or a firewall (LuLu, Little Snitch) holding the app back.
        case timedOut(String)
        /// A source isn't at the recipe's commit after fetching it.
        case wrongCommit(String)
        /// A patch doesn't apply to the title.
        case patch(String)
        /// A build command failed; its last lines are in the log.
        case command(Step, String)
        /// The built game didn't pass its headless run.
        case smokeTest(String)
    }

    /// Where the tools and libraries are (S-002): `BuildTools.prepare` gives one.
    public struct Toolchain: Equatable, Sendable {
        public var cmake: URL
        public var ninja: URL
        /// Where SDL2 and FreeType are installed.
        public var prefix: URL

        public init(cmake: URL, ninja: URL, prefix: URL) {
            self.cmake = cmake
            self.ninja = ninja
            self.prefix = prefix
        }

        public var sdl2Include: URL { prefix.appending(path: "include/SDL2", directoryHint: .isDirectory) }
        public var sdl2Library: URL { prefix.appending(path: "lib/libSDL2.dylib") }
        /// The file the game loads at run time, copied next to it.
        public var sdl2Runtime: URL { prefix.appending(path: "lib/\(GameBuilder.sdl2Runtime)") }

        /// True when xcrun finds clang, from the Command Line Tools or from Xcode.
        /// (Xcode keeps it in a toolchain folder, not under `xcode-select -p`.)
        public static func hasCommandLineTools() -> Bool {
            guard let output = try? Shell.runSync("/usr/bin/xcrun", ["--find", "clang"], options: Shell.Options(timeout: .seconds(20))),
                  output.succeeded else { return false }
            return FileManager.default.isExecutableFile(atPath: output.text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    /// SDL2's library as the game links it (`@rpath/libSDL2-2.0.0.dylib`).
    public static let sdl2Runtime = "libSDL2-2.0.0.dylib"

    public var recipe: BuildRecipe
    public var work: URL
    public var tools: Toolchain
    /// Compile jobs; the Mac's performance cores by default.
    public var jobs: Int

    public init(recipe: BuildRecipe, work: URL, tools: Toolchain, jobs: Int = max(2, ProcessInfo.processInfo.activeProcessorCount - 2)) {
        self.recipe = recipe
        self.work = work
        self.tools = tools
        self.jobs = jobs
    }

    public var source: URL { work.appending(path: "source", directoryHint: .isDirectory) }
    var generatorBuild: URL { work.appending(path: "generator", directoryHint: .isDirectory) }
    public var gameBuild: URL { work.appending(path: "game", directoryHint: .isDirectory) }
    /// An empty folder for gbarecomp's generated BIOS code: with BIOS HLE there is none.
    var emptyBIOS: URL { work.appending(path: "no-bios", directoryHint: .isDirectory) }

    /// What the app hears while the build runs.
    public struct Progress: Sendable {
        public var step: @Sendable (Step) -> Void
        /// Compiled files of total, from Ninja's `[12/138]` lines.
        public var compiled: @Sendable (Int, Int) -> Void
        /// Every line the tools print, for the log.
        public var line: @Sendable (String) -> Void

        public init(step: @escaping @Sendable (Step) -> Void = { _ in }, compiled: @escaping @Sendable (Int, Int) -> Void = { _, _ in },
                    line: @escaping @Sendable (String) -> Void = { _ in }) {
            self.step = step
            self.compiled = compiled
            self.line = line
        }
    }

    /// Runs every step and returns the folder holding the built game (its executable and `assets/`).
    /// `rom` must be a plain .gba file (`GameLaunch.prepareROM` gives one).
    public func build(rom: URL, cancel: Shell.CancelFlag? = nil, progress: Progress = Progress()) async throws -> URL {
        guard !work.path.contains(" ") else { throw Failure.pathWithSpace(work.path) }
        progress.step(.sources)
        try await fetchSources(cancel: cancel, log: progress.line)
        try await applyPatches(log: progress.line)

        // Zero Mission's CMake reads the ROM from the title's folder: a link, never a copy, gone after the build.
        let romLink = source.appending(path: recipe.game.fileName)
        if recipe.romInSource {
            try? FileManager.default.removeItem(at: romLink)
            try FileManager.default.createSymbolicLink(at: romLink, withDestinationURL: rom)
        }
        defer { if recipe.romInSource { try? FileManager.default.removeItem(at: romLink) } }

        progress.step(.generate)
        try await buildGenerator(cancel: cancel, log: progress.line)
        try await generate(rom: rom, cancel: cancel, log: progress.line)

        progress.step(.compile)
        try await compile(cancel: cancel, progress: progress)

        progress.step(.check)
        try await checkLinks()
        try await smokeTest(rom: rom, cancel: cancel, log: progress.line)
        return gameBuild
    }

    // MARK: Sources

    /// Each source at its commit: fetched with `--depth 1` the first time, left alone when it's already there.
    func fetchSources(cancel: Shell.CancelFlag?, log: @escaping @Sendable (String) -> Void) async throws {
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        for item in recipe.sources {
            let folder = item.path.isEmpty ? source : source.appending(path: item.path, directoryHint: .isDirectory)
            try await Self.checkout(item, into: folder, keepsFiles: item.path.isEmpty, cancel: cancel, log: log)
        }
    }

    /// One source at its commit in `folder`. A folder already at that commit is left alone; anything else
    /// is fetched fresh. `keepsFiles` keeps the folder's other files (the title holds the other sources).
    static func checkout(_ item: BuildRecipe.Source, into folder: URL, keepsFiles: Bool = false, cancel: Shell.CancelFlag?,
                         log: @escaping @Sendable (String) -> Void) async throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: folder.appending(path: ".git").path),
           (try? await git(["rev-parse", "HEAD"], in: folder))?.text.trimmingCharacters(in: .whitespacesAndNewlines) == item.commit {
            return
        }
        log("Fetching \(item.name) at \(item.commit.prefix(10))")
        // A fresh, empty repository: a half-fetched one from a cancelled build is started over.
        if keepsFiles {
            try? fm.removeItem(at: folder.appending(path: ".git"))
        } else {
            try? fm.removeItem(at: folder)
        }
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            try await git(["init", "-q"], in: folder)
            try await git(["fetch", "-q", "--depth", "1", item.repository.absoluteString, item.commit], in: folder, cancel: cancel, timeout: .seconds(600))
            try await git(["checkout", "-q", "-f", "FETCH_HEAD"], in: folder)
        } catch let error as ShellError {
            throw Failure.fetch("\(item.name): \(error.output?.errorText.trimmingCharacters(in: .whitespacesAndNewlines) ?? "\(error)")")
        }
        let head = try await git(["rev-parse", "HEAD"], in: folder).text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard head == item.commit else { throw Failure.wrongCommit(item.name) }
    }

    /// Our patches, each applied once: one that already applied (it reverses cleanly) is skipped.
    func applyPatches(log: @escaping @Sendable (String) -> Void) async throws {
        for patch in recipe.patches {
            let file = work.appending(path: "\(patch.name).diff")
            try Data(patch.diff.utf8).write(to: file)
            if (try? await Self.git(["apply", "--reverse", "--check", file.path], in: source)) != nil { continue }
            do {
                try await Self.git(["apply", file.path], in: source)
                log("Applied \(patch.name)")
            } catch {
                throw Failure.patch(patch.name)
            }
        }
    }

    @discardableResult
    static func git(_ arguments: [String], in folder: URL, cancel: Shell.CancelFlag? = nil, timeout: Duration = .seconds(60)) async throws -> Shell.Output {
        try await Shell.run("/usr/bin/git", arguments, options: Shell.Options(directory: folder, timeout: timeout, cancel: cancel)).check()
    }

    // MARK: Build

    /// CMake's settings every configure gets.
    var commonCMake: [String] {
        BuildTools.commonCMake(ninja: tools.ninja) + ["-DGBARECOMP_TOMLPP_INCLUDE_DIR=\(source.appending(path: ".deps/tomlplusplus").path)"]
    }

    /// Removes a build folder CMake set up with other tools (an earlier launcher used Homebrew's):
    /// CMake can't switch tools in place.
    func forgetOtherTools(_ build: URL) {
        let cache = (try? String(contentsOf: build.appending(path: "CMakeCache.txt"), encoding: .utf8)) ?? ""
        if !cache.isEmpty, !cache.contains("CMAKE_MAKE_PROGRAM:FILEPATH=\(tools.ninja.path)") {
            try? FileManager.default.removeItem(at: build)
        }
    }

    var recompiler: URL { generatorBuild.appending(path: "gba_recompile") }

    func buildGenerator(cancel: Shell.CancelFlag?, log: @escaping @Sendable (String) -> Void) async throws {
        forgetOtherTools(generatorBuild)
        if FileManager.default.isExecutableFile(atPath: recompiler.path) { return }
        try await run(.generate, tools.cmake, ["-S", source.appending(path: "gbarecomp").path, "-B", generatorBuild.path] + commonCMake, cancel: cancel, log: log)
        try await run(.generate, tools.cmake, ["--build", generatorBuild.path, "--target", "gba_recompile", "--parallel", "\(jobs)"], cancel: cancel, log: log)
    }

    /// The game's code from the ROM, into the title's `generated/cart` where its CMakeLists looks.
    func generate(rom: URL, cancel: Shell.CancelFlag?, log: @escaping @Sendable (String) -> Void) async throws {
        let cart = source.appending(path: "generated/cart", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: cart)
        try await run(.generate, recompiler, ["--rom", rom.path] + recipe.generatorArguments + ["--out", cart.path, "--max-functions", "65536"],
                      directory: source, cancel: cancel, log: log)
    }

    func compile(cancel: Shell.CancelFlag?, progress: Progress) async throws {
        try FileManager.default.createDirectory(at: emptyBIOS, withIntermediateDirectories: true)
        forgetOtherTools(gameBuild)
        try await run(.compile, tools.cmake, ["-S", source.path, "-B", gameBuild.path] + commonCMake + [
            "-DGBARECOMP_ROOT=\(source.appending(path: "gbarecomp").path)",
            "-DGBARECOMP_BIOS_IMPLEMENTATION=HLE",
            "-DGBARECOMP_GENERATED_BIOS_DIR=\(emptyBIOS.path)",
            "-DCMAKE_PREFIX_PATH=\(tools.prefix.path)",
            "-DSDL2_INCLUDE_DIR=\(tools.sdl2Include.path)",
            "-DSDL2_LIBRARY=\(tools.sdl2Library.path)",
            "-DSDL2_DLL=\(tools.sdl2Library.path)",
            // The game finds SDL2 next to itself, and nowhere else.
            "-DCMAKE_SKIP_BUILD_RPATH=ON",
            // FreeType is static and uses macOS's zlib; Fusion's CMake links it, Zero Mission's doesn't.
            "-DCMAKE_EXE_LINKER_FLAGS=-Wl,-rpath,@executable_path -lz",
        ], cancel: cancel, log: progress.line)
        try await run(.compile, tools.cmake, ["--build", gameBuild.path, "--target", recipe.executable, "--parallel", "\(jobs)"],
                      cancel: cancel, log: { line in
            if let counts = Self.ninjaProgress(line) { progress.compiled(counts.0, counts.1) }
            progress.line(line)
        })
        let runtime = gameBuild.appending(path: Self.sdl2Runtime)
        try? FileManager.default.removeItem(at: runtime)
        try FileManager.default.copyItem(at: tools.sdl2Runtime, to: runtime)
    }

    /// The libraries a game executable loads, from `otool -L`'s output, that aren't macOS's or next to it.
    public static func outsideLibraries(otool output: String) -> [String] {
        output.split(separator: "\n").dropFirst().compactMap { line in
            let path = line.trimmingCharacters(in: .whitespaces).components(separatedBy: " (").first ?? ""
            let allowed = ["/usr/lib/", "/System/Library/", "@rpath/", "@executable_path/"]
            return path.isEmpty || allowed.contains(where: path.hasPrefix) ? nil : path
        }
    }

    /// The game must load only macOS's libraries and the SDL2 beside it, so it keeps working whatever
    /// else is installed on this Mac.
    func checkLinks() async throws {
        let output = try await Shell.run("/usr/bin/otool", ["-L", gameBuild.appending(path: recipe.executable).path]).check()
        let outside = Self.outsideLibraries(otool: output.text)
        guard outside.isEmpty else { throw Failure.linksOutside(outside) }
    }

    /// "[12/138] Building CXX object ..." -> (12, 138).
    static func ninjaProgress(_ line: String) -> (Int, Int)? {
        guard line.hasPrefix("["), let close = line.firstIndex(of: "]") else { return nil }
        let parts = line[line.index(after: line.startIndex)..<close].split(separator: "/")
        guard parts.count == 2, let done = Int(parts[0]), let total = Int(parts[1]), total > 0 else { return nil }
        return (done, total)
    }

    /// 600 frames with no window: the game boots, runs and quits with 0.
    func smokeTest(rom: URL, cancel: Shell.CancelFlag?, log: @escaping @Sendable (String) -> Void) async throws {
        let scratch = work.appending(path: "smoke", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: scratch)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let output = try await Shell.run(gameBuild.appending(path: recipe.executable).path,
                                         GameLaunch.arguments(rom: rom, save: scratch.appending(path: "smoke.sav"), extra: ["--no-window", "--frames", "600"]),
                                         options: Shell.Options(directory: scratch, stderr: .merged, timeout: .seconds(120), cancel: cancel,
                                                                onLine: { line in if line.contains("coverage") { log(line) } }))
        guard output.succeeded else {
            throw Failure.smokeTest(output.lines.suffix(3).joined(separator: "\n"))
        }
    }

    /// Runs one tool, every line to `log`; a failure keeps the last lines.
    func run(_ step: Step, _ tool: URL, _ arguments: [String], directory: URL? = nil, cancel: Shell.CancelFlag?,
             log: @escaping @Sendable (String) -> Void) async throws {
        let environment = ["PATH": BuildTools.path(ninja: tools.ninja)]
        let tail = TailLines(keep: 6)
        let output = try await Shell.run(tool.path, arguments, options: Shell.Options(
            directory: directory ?? work, environment: environment, stdout: .capture, stderr: .merged,
            timeout: .seconds(3600), cancel: cancel, onLine: { line in
                tail.add(line)
                log(line)
            }))
        if output.cancelled { throw CancellationError() }
        guard output.succeeded else {
            throw Failure.command(step, tail.lines.joined(separator: "\n"))
        }
    }

    /// The last lines a tool printed, kept for the failure message.
    final class TailLines: Sendable {
        private let state = Mutex<[String]>([])
        let keep: Int

        init(keep: Int) { self.keep = keep }

        func add(_ line: String) {
            state.withLock { lines in
                lines.append(line)
                if lines.count > keep { lines.removeFirst(lines.count - keep) }
            }
        }

        var lines: [String] { state.withLock { $0 } }
    }

    /// Removes what was generated from the ROM and the game's build files once the game is in a profile.
    /// The sources and `gba_recompile` stay for the next build.
    public func cleanUp() {
        let fm = FileManager.default
        try? fm.removeItem(at: gameBuild)
        try? fm.removeItem(at: source.appending(path: "generated", directoryHint: .isDirectory))
    }
}
