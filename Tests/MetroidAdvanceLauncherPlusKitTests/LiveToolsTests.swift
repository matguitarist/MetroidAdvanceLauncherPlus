import Foundation
import Testing
@testable import MetroidAdvanceLauncherPlusKit

/// S-002 against the real downloads, only when asked: FUSION_LIVE=1 swift test --filter LiveToolsTests
@Suite struct LiveToolsTests {
    @Test func theRecipesToolsDownloadAndUnpack() async throws {
        guard ProcessInfo.processInfo.environment["FUSION_LIVE"] == "1" else { return }
        let folder = FileManager.default.temporaryDirectory.appending(path: "LiveToolsTests-\(UUID())", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let start = Date.now
        let ninja = try await BuildTools.tool(BuildRecipe.ninja, in: folder, log: { print($0) })
        let cmake = try await BuildTools.tool(BuildRecipe.cmake, in: folder, log: { print($0) })
        print("downloaded in \(Date.now.timeIntervalSince(start)) s")
        #expect(FileManager.default.isExecutableFile(atPath: ninja.path) && FileManager.default.isExecutableFile(atPath: cmake.path))
        #expect(BuildTools.toolState(BuildRecipe.cmake, in: folder) == .ready)
    }
}
