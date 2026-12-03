import Foundation

extension BuildRecipe.Source {
    /// The pinned commit on its project's site, for About (S-008).
    public var commitURL: URL { repository.appending(path: "commit").appending(path: commit) }
    public var shortCommit: String { String(commit.prefix(7)) }
}

extension BuildRecipe {
    /// Everything a build fetches, once each, in the order About lists it: both games' sources, then
    /// what they share, then the libraries built from source beside them (S-008).
    public static var allSources: [Source] {
        var seen = Set<String>()
        return (fusion.sources + zeroMission.sources + bundledLibraries.map(\.source)).filter { seen.insert($0.name).inserted }
    }
}
