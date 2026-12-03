import Foundation
import ProcessKit
import Testing
@testable import MetroidAdvanceLauncherPlusKit

/// S-003. The bundled recipe and the pieces of the build that run without the network or a ROM.
@Suite struct BuildRecipeTests {
    @Test(arguments: Game.allCases)
    func theRecipePinsEverySourceOnce(game: Game) {
        let recipe = game.recipe
        #expect(recipe.game == game && recipe.title.name == game.port && recipe.title.path.isEmpty && recipe.executable == game.port)
        #expect(recipe.sources.allSatisfy { $0.commit.count == 40 && $0.commit.allSatisfy(\.isHexDigit) })
        #expect(Set(recipe.sources.map(\.path)).count == recipe.sources.count)
        #expect(recipe.sources.contains { $0.path == "gbarecomp" } && recipe.sources.contains { $0.path == ".deps/tomlplusplus" })
        // The title goes first: the others are checked out inside it.
        #expect(recipe.sources.first?.path == "")
    }

    @Test(arguments: Game.allCases)
    func theRecipeRoundTripsAsJSON(game: Game) throws {
        let data = try JSONEncoder().encode(game.recipe)
        #expect(try JSONDecoder().decode(BuildRecipe.self, from: data) == game.recipe)
    }

    /// S-041: what Zero Mission's build needs that Fusion's doesn't.
    @Test func zeroMissionBuildsOnFusionsFrameworkWithItsOwnPatches() {
        let zero = BuildRecipe.zeroMission, fusion = BuildRecipe.fusion
        #expect(zero.sources.dropFirst() == fusion.sources.dropFirst(), "the same gbarecomp, cores, recomp-ui and toml++")
        #expect(zero.romInSource && !fusion.romInSource)
        #expect(zero.generatorArguments == ["--config", "game.toml"] && fusion.generatorArguments.contains("symbols/AMTE_symbols.toml"))
        #expect(zero.folderName != fusion.folderName && zero.librariesKey == fusion.librariesKey)
        #expect(zero.patches.map(\.name) == ["gbarecomp-scoped-frame-yield", "no-bios", "controller-mapping", "metal-effects", "obj-color-first-target", "zero-mission-options"])
        let framework = zero.patches[0].diff, title = zero.patches[1].diff
        #expect(framework.hasPrefix("diff --git a/gbarecomp/") && framework.contains("DeferHeadlessFrameYield") && framework.hasSuffix("\n"))
        #expect(title.contains("hle = true") && title.contains("skip_intro = true") && title.contains("--bios-hle") && title.hasSuffix("\n"))
    }

    @Test func theToolsAndLibrariesArePinned() {
        let recipe = BuildRecipe.fusion
        for tool in [recipe.cmake, recipe.ninja] {
            #expect(tool.sha256.count == 64 && tool.sha256.allSatisfy(\.isHexDigit), "\(tool.name)")
            #expect(tool.url.scheme == "https" && tool.url.absoluteString.contains(tool.version))
        }
        #expect(recipe.libraries.map(\.source.name) == ["SDL2", "FreeType"])
        #expect(recipe.libraries.allSatisfy { $0.source.commit.count == 40 })
        // Any change to a pin or an option builds the libraries again, in a folder of their own.
        var changed = recipe
        changed.libraries[1].options.append("-DFT_DISABLE_ZLIB=ON")
        #expect(recipe.librariesKey.count == 12 && recipe.librariesKey == BuildRecipe.fusion.librariesKey && changed.librariesKey != recipe.librariesKey)
    }

    @Test func aToolInToolsIsReusedOnlyWhenItIsTheRecipesOne() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "BuildToolsTests-\(UUID())", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let tool = BuildRecipe.ninja
        #expect(BuildTools.toolState(tool, in: folder) == .missing)
        let home = folder.appending(path: tool.folderName, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        let executable = home.appending(path: tool.executable)
        try Data("#!/bin/sh\n".utf8).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
        #expect(BuildTools.toolState(tool, in: folder) == .mismatch, "no record of where it came from")
        try Data(String(repeating: "0", count: 64).utf8).write(to: home.appending(path: ".sha256"))
        #expect(BuildTools.toolState(tool, in: folder) == .mismatch, "another archive")
        try Data(tool.sha256.utf8).write(to: home.appending(path: ".sha256"))
        #expect(BuildTools.toolState(tool, in: folder) == .ready)
        try FileManager.default.removeItem(at: executable)
        #expect(BuildTools.toolState(tool, in: folder) == .mismatch, "its executable is gone")
    }

    @Test func onlyMacOSLibrariesAndTheGamesOwnAreAllowed() {
        let clean = """
        /x/MetroidFusionRecomp:
        \t/usr/lib/libz.1.dylib (compatibility version 1.0.0, current version 1.2.12)
        \t@rpath/libSDL2-2.0.0.dylib (compatibility version 3201.0.0, current version 3201.10.0)
        \t/System/Library/Frameworks/OpenGL.framework/Versions/A/OpenGL (compatibility version 1.0.0, current version 1.0.0)
        \t/usr/lib/libc++.1.dylib (compatibility version 1.0.0, current version 2200.32.0)
        """
        #expect(GameBuilder.outsideLibraries(otool: clean).isEmpty)
        let homebrew = clean + "\n\t/opt/homebrew/opt/freetype/lib/libfreetype.6.dylib (compatibility version 27.0.0, current version 27.7.0)"
        #expect(GameBuilder.outsideLibraries(otool: homebrew) == ["/opt/homebrew/opt/freetype/lib/libfreetype.6.dylib"])
    }

    @Test func buildingNeverHappensInAPathWithASpace() async throws {
        let caches = URL(fileURLWithPath: "/Users/sam/Library/Caches/MetroidAdvanceLauncherPlus")
        let temporary = URL(fileURLWithPath: "/var/folders/xy/T/MetroidAdvanceLauncherPlus")
        #expect(BuildTools.root(caches: caches, temporary: temporary) == caches)
        #expect(BuildTools.root(caches: URL(fileURLWithPath: "/Users/Sam Lee/Library/Caches/MetroidAdvanceLauncherPlus"), temporary: temporary) == temporary)
        // "Application Support" broke SDL2's install (2026-12-02): such a folder is refused before anything runs.
        let spaced = URL(fileURLWithPath: "/tmp/Application Support \(UUID())", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: spaced) }
        let builder = GameBuilder(recipe: .fusion, work: spaced, tools: .init(cmake: spaced, ninja: spaced, prefix: spaced))
        await #expect(throws: GameBuilder.Failure.pathWithSpace(spaced.path)) { try await builder.build(rom: spaced) }
    }

    @Test func ninjaProgressIsRead() {
        #expect(GameBuilder.ninjaProgress("[12/138] Building CXX object x.o") ?? (0, 0) == (12, 138))
        #expect(GameBuilder.ninjaProgress("[0/0] nothing") == nil)
        #expect(GameBuilder.ninjaProgress("-- Configuring done") == nil)
    }

    /// The title's CMakeLists.txt as it starts at the pinned commit.
    static let titleCMakeLists = """
    cmake_minimum_required(VERSION 3.20)
    project(MetroidFusionRecomp C CXX)
    set(CMAKE_C_STANDARD 11)
    set(CMAKE_CXX_STANDARD 20)
    set(CMAKE_CXX_STANDARD_REQUIRED ON)
    set(GBARECOMP_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/gbarecomp" CACHE PATH "Pinned project framework")
    set(GBARECOMP_GENERATED_BIOS_DIR "${CMAKE_CURRENT_SOURCE_DIR}/generated/bios" CACHE PATH "Local BIOS translation")
    set(GBARECOMP_TOMLPP_INCLUDE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/.deps/tomlplusplus" CACHE PATH "Pinned local toml++")
    set(RECOMP_UI_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/recomp-ui" CACHE PATH "Pinned launcher UI")
    set(GBARECOMP_SELFHEAL_RECOMPILE_DEFAULT OFF CACHE BOOL "Preview uses interpreter fallback without a compiler" FORCE)
    if(NOT EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/generated/cart/dispatch_table.cpp" OR
       NOT EXISTS "${GBARECOMP_GENERATED_BIOS_DIR}/bios_recompiled.cpp")
        message(FATAL_ERROR "Run tools/regen.ps1 first")
    endif()
    add_subdirectory("${GBARECOMP_ROOT}" framework EXCLUDE_FROM_ALL)
    # Do not bake this developer checkout into portable executables. Local
    """

    @Test func theNoBIOSPatchAppliesOnceToTheTitle() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "BuildRecipeTests-\(UUID())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data((Self.titleCMakeLists + "\n").utf8).write(to: folder.appending(path: "CMakeLists.txt"))
        _ = try Shell.runSync("/usr/bin/git", ["init", "-q"], options: Shell.Options(directory: folder)).check()
        var recipe = BuildRecipe.fusion
        recipe.patches = recipe.patches.filter { $0.name == "no-bios-check" }
        let builder = GameBuilder(recipe: recipe, work: folder.appending(path: "work"),
                                  tools: .init(cmake: URL(fileURLWithPath: "/x"), ninja: URL(fileURLWithPath: "/x"), prefix: URL(fileURLWithPath: "/x")))
        // The builder's source folder is <work>/source: point it at the fixture.
        try FileManager.default.createDirectory(at: builder.work, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: builder.source, withDestinationURL: folder)
        try await builder.applyPatches(log: { _ in })
        let patched = try String(contentsOf: folder.appending(path: "CMakeLists.txt"), encoding: .utf8)
        #expect(!patched.contains("bios_recompiled.cpp") && patched.contains("generated/cart/dispatch_table.cpp"))
        try await builder.applyPatches(log: { _ in })  // a second time is a no-op, not a failure
    }

    @Test func theControllerPatchAddsTheTableAndTurnsItOn() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "BuildRecipeTests-\(UUID())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder.appending(path: "gbarecomp"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        // gbarecomp's CMakeLists.txt around the place the patch goes, at the pinned commit (lines 610 to 620).
        let context = """
        line before
        endif()
        if(EMSCRIPTEN AND GBARECOMP_RUNTIME_UI_ROOT)
            message(FATAL_ERROR "The SDL_Renderer2 runtime UI is unavailable on wasm; use the HTML host controls")
        endif()
        if(GBARECOMP_WEB_HOST)
            target_sources(gbarecomp_runtime PRIVATE src/runtime/host_window_web.cpp)
            target_compile_definitions(gbarecomp_runtime PUBLIC GBARECOMP_WEB_HOST=1)
        line after

        """
        try Data(context.utf8).write(to: folder.appending(path: "gbarecomp/CMakeLists.txt"))
        _ = try Shell.runSync("/usr/bin/git", ["init", "-q"], options: Shell.Options(directory: folder)).check()
        var recipe = BuildRecipe.fusion
        recipe.patches = recipe.patches.filter { $0.name == "controller-mapping" }
        let builder = GameBuilder(recipe: recipe, work: folder.appending(path: "work"),
                                  tools: .init(cmake: URL(fileURLWithPath: "/x"), ninja: URL(fileURLWithPath: "/x"), prefix: URL(fileURLWithPath: "/x")))
        try FileManager.default.createDirectory(at: builder.work, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: builder.source, withDestinationURL: folder)
        try await builder.applyPatches(log: { _ in })
        let cmake = try String(contentsOf: folder.appending(path: "gbarecomp/CMakeLists.txt"), encoding: .utf8)
        #expect(cmake.contains("GBARECOMP_GBA_PAD_BINDS=1"))
        let table = try String(contentsOf: folder.appending(path: "recomp-ui/src/consoles/gba/gba_pad_binds.h"), encoding: .utf8)
        #expect(table.contains("kRuiGbaPadSpec") && table.contains("kRuiGbaKeyBits"))
        #expect(BuildRecipe.hasControllerMapping(version: BuildRecipe.fusion.version))
        #expect(!BuildRecipe.hasControllerMapping(version: "2026.12.02"))
    }

    @Test func metalEffectsPatchIsInBothRecipes() {
        for recipe in [BuildRecipe.fusion, .zeroMission] {
            let patch = recipe.patches.first { $0.name == "metal-effects" }
            #expect(patch?.diff.contains("b/gbarecomp/src/runtime/metal_effect.mm") == true)
            #expect(patch?.diff.contains("GBARECOMP_METAL_EFFECTS=1") == true)
            #expect(BuildRecipe.hasMetalEffects(version: recipe.version))
            // git apply calls a patch without its last newline corrupt.
            #expect(recipe.patches.allSatisfy { $0.diff.hasSuffix("\n") })
        }
        #expect(!BuildRecipe.hasMetalEffects(version: "2026.12.02.2"))
    }

    @Test func spriteColourFixIsZeroMissionsOnly() throws {
        let patch = try #require(BuildRecipe.zeroMission.patches.first { $0.name == "obj-color-first-target" })
        #expect(patch.diff.contains("b/gbarecomp/src/gba/gba_ppu.cpp"))
        #expect(patch.diff.contains("semitransparent_obj"))
        #expect(!BuildRecipe.fusion.patches.contains { $0.name == "obj-color-first-target" })
        #expect(BuildRecipe.hasSpriteColourFix(game: .zeroMission, version: BuildRecipe.zeroMission.version))
        #expect(!BuildRecipe.hasSpriteColourFix(game: .zeroMission, version: "2026.12.02.3"))
        #expect(!BuildRecipe.hasSpriteColourFix(game: .fusion, version: BuildRecipe.fusion.version))
    }

    @Test func retroAchievementsHashesAreMD5s() {
        for game in Game.allCases {
            #expect(game.retroAchievementsHash.count == 32 && game.retroAchievementsHash.allSatisfy(\.isHexDigit))
        }
        #expect(Game.fusion.retroAchievementsHash != Game.zeroMission.retroAchievementsHash)
    }

    @Test func zeroMissionOptionsHookOnlyWhatTheyName() throws {
        let patch = try #require(BuildRecipe.zeroMission.patches.first { $0.name == "zero-mission-options" })
        // Each hook is declared to the recompiler and read from its own variable.
        for hook in ["addr = 0x0800B868", "addr = 0x080028F4", "MZM_QUIET_LOW_HEALTH", "MZM_MUSIC_21KHZ"] {
            #expect(patch.diff.contains(hook))
        }
        // Data only: the 33 instrument bytes, never the folded sound-mode literal at 0x080027C8.
        #expect(!patch.diff.contains("0x27C8"))
        #expect(!BuildRecipe.fusion.patches.contains { $0.name == "zero-mission-options" })
        #expect(BuildRecipe.hasZeroMissionOptions(game: .zeroMission, version: BuildRecipe.zeroMission.version))
        #expect(!BuildRecipe.hasZeroMissionOptions(game: .zeroMission, version: "2026.12.03"))
        #expect(!BuildRecipe.hasZeroMissionOptions(game: .fusion, version: BuildRecipe.fusion.version))
    }
}
