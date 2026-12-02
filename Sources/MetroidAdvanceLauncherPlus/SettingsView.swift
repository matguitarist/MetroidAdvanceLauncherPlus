import AppKit
import MetroidAdvanceLauncherPlusKit
import SwiftUI

/// The Settings window (Command-Comma). One tab per topic, at most about
/// six. Each tab is a grouped Form that sizes to its content, so the
/// window grows to fit and shows no scroll bar it does not need.
struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.settingsTab) {
            ForEach(SettingsTab.allCases) { tab in
                page(tab)
                    .tabItem { Label(tab.title, systemImage: tab.symbol) }
                    .tag(tab)
            }
        }
        .noInitialFocus()
    }

    @ViewBuilder
    private func page(_ tab: SettingsTab) -> some View {
        Form {
            switch tab {
            case .general: GeneralSettings()
            case .appearance: AppearanceSettings()
            case .updates: UpdateSettings()
            }
        }
        .formStyle(.grouped)
        .fitsContent()
        .frame(width: 520)
    }
}

/// The Settings tabs. Snapshot mode walks through every case.
enum SettingsTab: String, CaseIterable, Identifiable {
    case general, appearance, updates

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: String(localized: "General")
        case .appearance: String(localized: "Appearance")
        case .updates: String(localized: "Updates")
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .appearance: "paintpalette"
        case .updates: "arrow.triangle.2.circlepath"
        }
    }
}

struct GeneralSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Section("Language") {
            Picker("Language", selection: $model.language) {
                Text("System (\(AppLanguage.systemName))").tag(AppLanguage.system)
                // Every language the app is translated into, each named in itself.
                ForEach(AppLanguage.available, id: \.self) { language in
                    Text(verbatim: language.name).tag(language)
                }
            }
            if model.language != AppLanguage.atLaunch {
                HStack {
                    Text("The new language applies after a restart.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Restart Now") { AppLanguage.relaunch() }
                }
            }
        }
        DataFolderSection()
        AboutSection()
    }
}

/// Settings › General's Data Folder (S-013): where profiles, builds and logs live, and Move… to another drive.
/// Ported from SM Launcher Plus. The database stays in Application Support.
struct DataFolderSection: View {
    @Environment(AppModel.self) private var model
    @State private var choosing = false
    @State private var size: Int64?

    var body: some View {
        let folder = DataFolder.url
        Section {
            LabeledContent("Location") {
                Text(verbatim: folder.path(percentEncoded: false).replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                    .truncationMode(.middle)
                    .lineLimit(1)
                    .textSelection(.enabled)
                    .help(folder.path(percentEncoded: false))
            }
            LabeledContent("Size") {
                Text(size.map { $0.formatted(.byteCount(style: .file).locale(.app)) } ?? String(localized: "Calculating…"))
            }
            if let move = model.dataMove {
                ProgressView(value: Double(move.done), total: Double(max(move.total, 1))) {
                    Text("Moving the data folder…")
                }
            }
            if DataFolder.isMissing {
                Label("The disk with the data folder isn't connected. Connect it, then reopen Metroid Advance Launcher Plus.", systemImage: "externaldrive.badge.exclamationmark")
                    .symbolRenderingMode(.multicolor)
            }
            if let error = model.dataMoveError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
            }
            HStack {
                Spacer()
                Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([folder]) }
                    .help("Show the data folder in Finder")
                    .disabled(DataFolder.isMissing)
                Button("Move…") { choosing = true }
                    .help("Move profiles, saves and builds to another folder, such as an external drive")
                    .disabled(model.game != nil || model.install != nil || model.dataMove != nil || DataFolder.isMissing)
            }
        } header: {
            Text("Data Folder")
        } footer: {
            Text(footer)
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.folder]) { result in
            guard case .success(let parent) = result else { return }
            Task {
                await model.moveDataFolder(into: parent)
                await measure()
            }
        }
        .task { await measure() }
    }

    private var footer: String {
        if model.game != nil { return String(localized: "Quit the game to move the data folder.") }
        if model.install != nil { return String(localized: "Wait for the build to finish to move the data folder.") }
        return String(localized: "Profiles with their saves, and logs. Moving copies them, checks the copy, then deletes the old folder.")
    }

    private func measure() async {
        size = await Task.detached(priority: .utility) { DataFolder.size() }.value
    }
}

/// Settings > General's About (S-008): the launcher, the recipe, and credit for the game and its framework with their licenses.
struct AboutSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Section {
            LabeledContent("Metroid Advance Launcher Plus", value: UpdateSettings.version)
            LabeledContent(Credits.gameName) {
                Text(model.currentProfile.map { String(localized: "Built \($0.gameVersion)") } ?? String(localized: "Not built yet"))
            }
            LabeledContent("Made by") {
                Text(verbatim: "\(Credits.gameAuthor), on gbarecomp by \(Credits.frameworkAuthor)")
            }
            LabeledContent("License") {
                Link(Credits.frameworkLicenseName, destination: Credits.frameworkLicense)
            }
            HStack {
                Link("Game Project", destination: Credits.project)
                Spacer()
                Link("gbarecomp Framework", destination: Credits.framework)
                Spacer()
                Link("Metroid Fusion Decomp", destination: Credits.decomp)
            }
        } header: {
            Text("About")
        } footer: {
            Text("Metroid Advance Launcher Plus ships no game files. It builds MetroidFusionRecomp on this Mac from your own ROM, which stays where it is. Unofficial: not affiliated with Nintendo or the game's authors.")
        }
    }
}

/// The About panel's credits (S-008), with links to the game, its framework and their licenses.
enum AboutCredits {
    @MainActor static func credits(gameVersion: String?) -> [AboutPanel.Credit] {
        let built = gameVersion.map { String(localized: "\(Credits.gameName) built from recipe \($0)") } ?? String(localized: "\(Credits.gameName) not built yet")
        return [
            .text(built + "\n" + String(localized: "The game is by \(Credits.gameAuthor), built on ") + "gbarecomp by \(Credits.frameworkAuthor)."),
            .links([(Credits.gameName, Credits.project), ("MIT", Credits.license), ("gbarecomp", Credits.framework),
                    (Credits.frameworkLicenseName, Credits.frameworkLicense)]),
            .text(String(localized: "Metroid Advance Launcher Plus ships no game files. Your ROM stays where it is.")),
        ]
    }

    @MainActor static func make(gameVersion: String?) -> NSAttributedString { AboutPanel.text(credits(gameVersion: gameVersion)) }

    @MainActor static func show(gameVersion: String?) { AboutPanel.show(credits(gameVersion: gameVersion)) }
}

/// Settings > Updates: Sparkle's automatic checks.
struct UpdateSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Section("Automatic Updates") {
            Toggle(isOn: $model.checksForUpdates) {
                Text("Check for updates automatically")
                Text(updatesNote)
            }
            .disabled(!Updater.shared.isAvailable)
            LabeledContent("Version \(Self.version)") {
                Button("Check Now") { Updater.shared.checkForUpdates() }
                    .disabled(!Updater.shared.isAvailable)
            }
        }
    }

    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?" }

    private var updatesNote: String {
        guard Updater.shared.isAvailable else { return String(localized: "Updates are off in this build.") }
        guard let last = Updater.shared.lastCheck else { return String(localized: "Looks once a day for a new version on GitHub.") }
        return String(localized: "Looks once a day for a new version on GitHub. Last checked \(last.formatted(.relative(presentation: .named))).")
    }
}
