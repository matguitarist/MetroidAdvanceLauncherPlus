import Foundation
import ProcessKit
import Synchronization

/// Builds MetroidFusionRecomp from the player's ROM on this Mac (S-003): fetches the recipe's sources,
/// applies our patches, generates the game's code from the ROM with gbarecomp's `gba_recompile`, and
/// compiles it with CMake and Ninja. Nothing leaves the Mac; the generated code stays in `work`.
///
/// Folders, all under `work` (`<data>/Builds/<recipe version>/`):
/// - `source/`     the title with its sources inside, kept for the next build of the same recipe
/// - `generator/`  the `gba_recompile` build, kept too
/// - `game/`       the game's build; holds code generated from the ROM, removed by `cleanUp`
public struct GameBuilder: Sendable {
    public enum Step: Int, CaseIterable, Sendable, Comparable {
        case sources, generate, compile, check

        public static func < (a: Step, b: Step) -> Bool { a.rawValue < b.rawValue }
    }

    public enum Failure: Error, Equatable, Sendable {
        /// Apple's Command Line Tools, CMake, Ninja or SDL2 aren't on this Mac (S-002), by name.
        case missingTools([String])
        /// git couldn't fetch a source: no connection, or GitHub refused.
        case fetch(String)
        /// A source isn't at the recipe's commit after fetching it.
        case wrongCommit(String)
        /// A patch doesn't apply to the title.
        case patch(String)
        /// A build command failed; its last lines are in the log.
        case command(Step, String)
        /// The built game didn't pass its headless run.
        case smokeTest(String)
    }

    /// Where the tools are. S-002 will fetch CMake and Ninja and ship SDL2; until then they come
    /// from Homebrew (`Toolchain.locate()`).
    public struct Toolchain: Equatable, Sendable {
        public var cmake: URL
        public var ninja: URL
        public var sdl2Include: URL
        public var sdl2Library: URL

        public init(cmake: URL, ninja: URL, sdl2Include: URL, sdl2Library: URL) {
            self.cmake = cmake
            self.ninja = ninja
            self.sdl2Include = sdl2Include
            self.sdl2Library = sdl2Library
        }

        /// Finds the tools, or says which are missing. `roots` are where SDL2 may be installed.
        public static func locate(roots: [URL] = [URL(fileURLWithPath: "/opt/homebrew/opt/sdl2"), URL(fileURLWithPath: "/usr/local/opt/sdl2")]) throws(Failure) -> Toolchain {
            var missing: [String] = []
            if !hasCommandLineTools() { missing.append("Command Line Tools") }
            let cmake = Shell.locate("cmake")
            if cmake == nil { missing.append("CMake") }
            let ninja = Shell.locate("ninja")
            if ninja == nil { missing.append("Ninja") }
            let sdl = roots.first { FileManager.default.fileExists(atPath: $0.appending(path: "include/SDL2/SDL.h").path) }
            if sdl == nil { missing.append("SDL2") }
            guard missing.isEmpty, let cmake, let ninja, let sdl else { throw .missingTools(missing) }
            return Toolchain(cmake: cmake, ninja: ninja, sdl2Include: sdl.appending(path: "include/SDL2"),
                             sdl2Library: sdl.appending(path: "lib/libSDL2.dylib"))
        }

        /// True when xcrun finds clang, from the Command Line Tools or from Xcode.
        /// (Xcode keeps it in a toolchain folder, not under `xcode-select -p`.)
        public static func hasCommandLineTools() -> Bool {
            guard let output = try? Shell.runSync("/usr/bin/xcrun", ["--find", "clang"], options: Shell.Options(timeout: .seconds(20))),
                  output.succeeded else { return false }
            return FileManager.default.isExecutableFile(atPath: output.text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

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

    /// Runs every step and returns the folder holding the built game (`MetroidFusionRecomp` and `assets/`).
    /// `rom` must be a plain .gba file (`GameLaunch.prepareROM` gives one).
    public func build(rom: URL, cancel: Shell.CancelFlag? = nil, progress: Progress = Progress()) async throws -> URL {
        progress.step(.sources)
        try await fetchSources(cancel: cancel, log: progress.line)
        try await applyPatches(log: progress.line)

        progress.step(.generate)
        try await buildGenerator(cancel: cancel, log: progress.line)
        try await generate(rom: rom, cancel: cancel, log: progress.line)

        progress.step(.compile)
        try await compile(cancel: cancel, progress: progress)

        progress.step(.check)
        try await smokeTest(rom: rom, cancel: cancel, log: progress.line)
        return gameBuild
    }

    // MARK: Sources

    /// Each source at its commit: fetched with `--depth 1` the first time, left alone when it's already there.
    func fetchSources(cancel: Shell.CancelFlag?, log: @escaping @Sendable (String) -> Void) async throws {
        let fm = FileManager.default
        try fm.createDirectory(at: source, withIntermediateDirectories: true)
        for item in recipe.sources {
            let folder = item.path.isEmpty ? source : source.appending(path: item.path, directoryHint: .isDirectory)
            if (try? await git(["rev-parse", "HEAD"], in: folder))?.text.trimmingCharacters(in: .whitespacesAndNewlines) == item.commit,
               fm.fileExists(atPath: folder.appending(path: ".git").path) {
                continue
            }
            log("Fetching \(item.name) at \(item.commit.prefix(10))")
            // A fresh, empty repository: a half-fetched one from a cancelled build is started over.
            if item.path.isEmpty {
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
    }

    /// Our patches, each applied once: one that already applied (it reverses cleanly) is skipped.
    func applyPatches(log: @escaping @Sendable (String) -> Void) async throws {
        for patch in recipe.patches {
            let file = work.appending(path: "\(patch.name).diff")
            try Data(patch.diff.utf8).write(to: file)
            if (try? await git(["apply", "--reverse", "--check", file.path], in: source)) != nil { continue }
            do {
                try await git(["apply", file.path], in: source)
                log("Applied \(patch.name)")
            } catch {
                throw Failure.patch(patch.name)
            }
        }
    }

    @discardableResult
    func git(_ arguments: [String], in folder: URL, cancel: Shell.CancelFlag? = nil, timeout: Duration = .seconds(60)) async throws -> Shell.Output {
        try await Shell.run("/usr/bin/git", arguments, options: Shell.Options(directory: folder, timeout: timeout, cancel: cancel)).check()
    }

    // MARK: Build

    /// CMake's settings every configure gets.
    var commonCMake: [String] {
        ["-G", "Ninja", "-DCMAKE_BUILD_TYPE=Release", "-DCMAKE_MAKE_PROGRAM=\(tools.ninja.path)",
         "-DGBARECOMP_TOMLPP_INCLUDE_DIR=\(source.appending(path: ".deps/tomlplusplus").path)"]
    }

    var recompiler: URL { generatorBuild.appending(path: "gba_recompile") }

    func buildGenerator(cancel: Shell.CancelFlag?, log: @escaping @Sendable (String) -> Void) async throws {
        if FileManager.default.isExecutableFile(atPath: recompiler.path) { return }
        try await run(.generate, tools.cmake, ["-S", source.appending(path: "gbarecomp").path, "-B", generatorBuild.path] + commonCMake, cancel: cancel, log: log)
        try await run(.generate, tools.cmake, ["--build", generatorBuild.path, "--target", "gba_recompile", "--parallel", "\(jobs)"], cancel: cancel, log: log)
    }

    /// The game's code from the ROM, into the title's `generated/cart` where its CMakeLists looks.
    func generate(rom: URL, cancel: Shell.CancelFlag?, log: @escaping @Sendable (String) -> Void) async throws {
        let cart = source.appending(path: "generated/cart", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: cart)
        let symbols = source.appending(path: "symbols", directoryHint: .isDirectory)
        try await run(.generate, recompiler, [
            "--rom", rom.path, "--config", source.appending(path: "game.toml").path,
            "--config", symbols.appending(path: "AMTE_symbols.toml").path,
            "--symbols", symbols.appending(path: "imported_symbols.tsv").path,
            "--data-symbols", symbols.appending(path: "imported_data_symbols.tsv").path,
            "--out", cart.path, "--max-functions", "65536",
        ], directory: source, cancel: cancel, log: log)
    }

    func compile(cancel: Shell.CancelFlag?, progress: Progress) async throws {
        try FileManager.default.createDirectory(at: emptyBIOS, withIntermediateDirectories: true)
        try await run(.compile, tools.cmake, ["-S", source.path, "-B", gameBuild.path] + commonCMake + [
            "-DGBARECOMP_BIOS_IMPLEMENTATION=HLE",
            "-DGBARECOMP_GENERATED_BIOS_DIR=\(emptyBIOS.path)",
            "-DSDL2_INCLUDE_DIR=\(tools.sdl2Include.path)",
            "-DSDL2_LIBRARY=\(tools.sdl2Library.path)",
            "-DSDL2_DLL=\(tools.sdl2Library.path)",
        ], cancel: cancel, log: progress.line)
        try await run(.compile, tools.cmake, ["--build", gameBuild.path, "--target", BuildRecipe.executable, "--parallel", "\(jobs)"],
                      cancel: cancel, log: { line in
            if let counts = Self.ninjaProgress(line) { progress.compiled(counts.0, counts.1) }
            progress.line(line)
        })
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
        let output = try await Shell.run(gameBuild.appending(path: BuildRecipe.executable).path,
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
        let environment = ["PATH": "\(tools.ninja.deletingLastPathComponent().path):\(Shell.standardPATH)"]
        let tail = TailLines(keep: 6)
        let output = try await Shell.run(tool.path, arguments, options: Shell.Options(
            directory: directory ?? work, environment: environment, stdout: .discard, stderr: .merged,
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
