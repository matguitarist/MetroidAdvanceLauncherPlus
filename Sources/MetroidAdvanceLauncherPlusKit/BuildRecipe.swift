import Foundation

extension BuildRecipe {
    /// Fusion's recipe in this version of the launcher. 2026.12.09 takes GBALauncherKit 0.3.0's patch text
    /// (comments only, same code). Tested 2026-12-02 on Apple silicon: built with
    /// Apple clang, 12,000 frames FULLY_STATIC, played past the first save room (docs/research/recomp.md).
    public static let fusion = BuildRecipe(
        game: .fusion,
        version: "2026.12.09",
        sources: [
            Source(name: "MetroidFusionRecomp", repository: URL(string: "https://github.com/Zaxaerith/MetroidFusionRecomp")!, commit: "fba4e71d75be0f072d6af7b5e8c26d16b4a1e1be", path: ""),
        ] + gbarecompSources,
        patches: [
            Patch(name: "no-bios-check", diff: noBIOSCheck),
            Patch(name: "controller-mapping", diff: controllerMapping),
            Patch(name: "metal-effects", diff: metalEffects),
        ],
        generatorArguments: ["--config", "game.toml", "--config", "symbols/AMTE_symbols.toml",
                             "--symbols", "symbols/imported_symbols.tsv", "--data-symbols", "symbols/imported_data_symbols.tsv"],
        notes: """
        - Adds Metal display effects (Handheld LCD, CRT, Rounded pixels) in Settings › Effects.
        - Adds customizable controller button bindings in Settings › Controls.
        - Aligns shared GBA patches with GBALauncherKit.
        - Keeps your saves and settings when rebuilding.
        """
    )

    /// Zero Mission's recipe. 2026.12.03 adds the sprite colour fix (S-045); 2026.12.03.1 the low-health beep and 21 kHz music switches (S-046); 2026.12.09 GBALauncherKit 0.3.0's patch text (comments only). Tested 2026-12-02 on Apple silicon: 36,000 frames headless and the intro in a
    /// window, on the same gbarecomp as Fusion (docs/research/zero-mission.md).
    public static let zeroMission = BuildRecipe(
        game: .zeroMission,
        version: "2026.12.09",
        sources: [
            Source(name: "MetroidZeroMissionRecomp", repository: URL(string: "https://github.com/Zaxaerith/MetroidZeroMissionRecomp")!, commit: "3bf47cd6c9bc1e4b52409a4608d3da2310255e7d", path: ""),
        ] + gbarecompSources,
        patches: [
            Patch(name: "gbarecomp-scoped-frame-yield", diff: zeroMissionFramework),
            Patch(name: "no-bios", diff: zeroMissionNoBIOS),
            Patch(name: "controller-mapping", diff: controllerMapping),
            Patch(name: "metal-effects", diff: metalEffects),
            Patch(name: "obj-color-first-target", diff: objColorFirstTarget),
            Patch(name: "zero-mission-options", diff: zeroMissionOptions),
        ],
        romInSource: true,
        notes: """
        - Fixes sprite colours during screen fades.
        - Adds Clearer music (21 kHz) and a low-energy beep toggle in Settings › Sound.
        - Adds Metal display effects (Handheld LCD, CRT, Rounded pixels) in Settings › Effects.
        - Adds customizable controller button bindings in Settings › Controls.
        - Aligns shared GBA patches with GBALauncherKit.
        - Keeps your saves and settings when rebuilding.
        """
    )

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
