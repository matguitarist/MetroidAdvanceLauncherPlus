import Foundation

/// The exact sources Metroid Advance Launcher Plus builds the game from (S-003): one commit of each repository,
/// our patches, and a version the player sees. A recipe is tested on the owner's Mac before it ships
/// (S-034); newer ones will come from this repo's releases (S-030).
public struct BuildRecipe: Codable, Equatable, Sendable {
    /// One repository at one commit, checked out at `path` inside the title's folder ("" for the title).
    public struct Source: Codable, Equatable, Sendable {
        public var name: String
        public var repository: URL
        public var commit: String
        public var path: String

        public init(name: String, repository: URL, commit: String, path: String) {
            self.name = name
            self.repository = repository
            self.commit = commit
            self.path = path
        }
    }

    /// A change we make to the title, as a unified diff applied at its root with `git apply`.
    public struct Patch: Codable, Equatable, Sendable {
        public var name: String
        public var diff: String

        public init(name: String, diff: String) {
            self.name = name
            self.diff = diff
        }
    }

    /// The game it builds (S-041).
    public var game: Game
    /// "2026.12.02": the day the recipe was tested.
    public var version: String
    public var sources: [Source]
    public var patches: [Patch]
    /// The build tools (S-002).
    public var cmake: Tool
    public var ninja: Tool
    /// Libraries the game links, built from source so it never needs Homebrew (S-002).
    public var libraries: [Library]
    /// What `gba_recompile` gets besides the ROM and the output folder, with paths from the title's folder.
    public var generatorArguments: [String]
    /// True when the title's CMake reads the ROM from its own folder (Zero Mission's does, to find its
    /// stack variants). A link to the player's ROM goes there for the build and is removed after.
    public var romInSource: Bool

    public init(game: Game, version: String, sources: [Source], patches: [Patch], generatorArguments: [String] = ["--config", "game.toml"],
                romInSource: Bool = false, cmake: Tool = BuildRecipe.cmake, ninja: Tool = BuildRecipe.ninja,
                libraries: [Library] = BuildRecipe.bundledLibraries) {
        self.game = game
        self.generatorArguments = generatorArguments
        self.romInSource = romInSource
        self.version = version
        self.sources = sources
        self.patches = patches
        self.cmake = cmake
        self.ninja = ninja
        self.libraries = libraries
    }

    /// The title's own repository, checked out first; the others go inside it.
    public var title: Source { sources.first { $0.path.isEmpty } ?? sources[0] }

    /// The game's executable, as CMake builds it.
    public var executable: String { game.port }

    /// The build folder's name: one per game and recipe.
    public var folderName: String { "\(game.rawValue)-\(version)" }
}

extension BuildRecipe {
    /// Fusion's recipe in this version of the launcher. Tested 2026-12-02 on Apple silicon: built with
    /// Apple clang, 12,000 frames FULLY_STATIC, played past the first save room (docs/research/recomp.md).
    public static let fusion = BuildRecipe(
        game: .fusion,
        version: "2026.12.02.3",
        sources: [
            Source(name: "MetroidFusionRecomp", repository: URL(string: "https://github.com/Zaxaerith/MetroidFusionRecomp")!, commit: "fba4e71d75be0f072d6af7b5e8c26d16b4a1e1be", path: ""),
        ] + sharedSources,
        patches: [
            Patch(name: "no-bios-check", diff: noBIOSCheck),
            Patch(name: "controller-mapping", diff: controllerMapping),
            Patch(name: "metal-effects", diff: metalEffects),
        ],
        generatorArguments: ["--config", "game.toml", "--config", "symbols/AMTE_symbols.toml",
                             "--symbols", "symbols/imported_symbols.tsv", "--data-symbols", "symbols/imported_data_symbols.tsv"]
    )

    /// Zero Mission's recipe. 2026.12.03 adds the sprite colour fix (S-045); 2026.12.03.1 the low-health beep and 21 kHz music switches (S-046). Tested 2026-12-02 on Apple silicon: 36,000 frames headless and the intro in a
    /// window, on the same gbarecomp as Fusion (docs/research/zero-mission.md).
    public static let zeroMission = BuildRecipe(
        game: .zeroMission,
        version: "2026.12.03.1",
        sources: [
            Source(name: "MetroidZeroMissionRecomp", repository: URL(string: "https://github.com/Zaxaerith/MetroidZeroMissionRecomp")!, commit: "3bf47cd6c9bc1e4b52409a4608d3da2310255e7d", path: ""),
        ] + sharedSources,
        patches: [
            Patch(name: "gbarecomp-scoped-frame-yield", diff: zeroMissionFramework),
            Patch(name: "no-bios", diff: zeroMissionNoBIOS),
            Patch(name: "controller-mapping", diff: controllerMapping),
            Patch(name: "metal-effects", diff: metalEffects),
            Patch(name: "obj-color-first-target", diff: objColorFirstTarget),
            Patch(name: "zero-mission-options", diff: zeroMissionOptions),
        ],
        romInSource: true
    )

    /// gbarecomp and what it needs, the same for both games.
    static let sharedSources: [Source] = [
            Source(name: "gbarecomp", repository: URL(string: "https://github.com/mstan/gbarecomp")!, commit: "63af0aecbd9bf644d1a1c006c1d82bbc6ea9ea71", path: "gbarecomp"),
            Source(name: "arm-recomp-core", repository: URL(string: "https://github.com/mstan/arm-recomp-core")!, commit: "ef8e2778364ee6d618ebe255a8bf656756d35fdd", path: "gbarecomp/external/arm-recomp-core"),
            Source(name: "rbengine", repository: URL(string: "https://github.com/RetroPortingToolKit/rbengine")!, commit: "2a03e73693acee0fb78076ea058642c931bef12e", path: "gbarecomp/external/rbengine"),
            Source(name: "recomp-net", repository: URL(string: "https://github.com/RetroPortingToolKit/recomp-net")!, commit: "8c76fb643339144a3a84d5ba8f5defe6250dcd26", path: "gbarecomp/external/recomp-net"),
            Source(name: "recomp-audio-core", repository: URL(string: "https://github.com/mstan/recomp-audio-core")!, commit: "40d04b4eedb93a154160c6afc0be624cc0ee7501", path: "gbarecomp/external/shared-cores/recomp-audio-core"),
            Source(name: "recomp-diagnostics-core", repository: URL(string: "https://github.com/mstan/recomp-diagnostics-core")!, commit: "7ffe0fb430004d3e25e84440cc2198543b3842cf", path: "gbarecomp/external/shared-cores/recomp-diagnostics-core"),
            Source(name: "recomp-input-core", repository: URL(string: "https://github.com/mstan/recomp-input-core")!, commit: "9eb46f920365d14f544c28b653cfe07e21687670", path: "gbarecomp/external/shared-cores/recomp-input-core"),
            Source(name: "recomp-mod-core", repository: URL(string: "https://github.com/mstan/recomp-mod-core")!, commit: "7bf874d692243bba04edba9c277bb6b28153a5d8", path: "gbarecomp/external/shared-cores/recomp-mod-core"),
            Source(name: "recomp-persistence-core", repository: URL(string: "https://github.com/mstan/recomp-persistence-core")!, commit: "6d5d4a17284a1871087d6c06575c505b8de29ba2", path: "gbarecomp/external/shared-cores/recomp-persistence-core"),
            Source(name: "recomp-presentation-core", repository: URL(string: "https://github.com/mstan/recomp-presentation-core")!, commit: "44f71f7c556f5954b1f499250c57586d0488c1fd", path: "gbarecomp/external/shared-cores/recomp-presentation-core"),
            Source(name: "recomp-ui", repository: URL(string: "https://github.com/mstan/recomp-ui")!, commit: "6374aae201b930c97425718249f5d39b2275ca13", path: "recomp-ui"),
            Source(name: "toml++", repository: URL(string: "https://github.com/marzer/tomlplusplus")!, commit: "30172438cee64926dc41fdd9c11fb3ba5b2ba9de", path: ".deps/tomlplusplus"),
    ]

    /// The title refuses to configure without code generated from a real BIOS. With gbarecomp's
    /// BIOS HLE there is none, so only the cartridge check stays.
    static let noBIOSCheck = """
    diff --git a/CMakeLists.txt b/CMakeLists.txt
    index 4163e9d..d108d99 100644
    --- a/CMakeLists.txt
    +++ b/CMakeLists.txt
    @@ -8,8 +8,7 @@ set(GBARECOMP_GENERATED_BIOS_DIR "${CMAKE_CURRENT_SOURCE_DIR}/generated/bios" CA
     set(GBARECOMP_TOMLPP_INCLUDE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/.deps/tomlplusplus" CACHE PATH "Pinned local toml++")
     set(RECOMP_UI_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/recomp-ui" CACHE PATH "Pinned launcher UI")
     set(GBARECOMP_SELFHEAL_RECOMPILE_DEFAULT OFF CACHE BOOL "Preview uses interpreter fallback without a compiler" FORCE)
    -if(NOT EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/generated/cart/dispatch_table.cpp" OR
    -   NOT EXISTS "${GBARECOMP_GENERATED_BIOS_DIR}/bios_recompiled.cpp")
    +if(NOT EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/generated/cart/dispatch_table.cpp")
         message(FATAL_ERROR "Run tools/regen.ps1 first")
     endif()
     add_subdirectory("${GBARECOMP_ROOT}" framework EXCLUDE_FROM_ALL)

    """
}
