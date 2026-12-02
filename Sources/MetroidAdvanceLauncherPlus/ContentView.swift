import AppKit
import AppTestKit
import LogKitUI
import MetroidAdvanceLauncherPlusKit
import SwiftData
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            List(selection: $model.sidebar) {
                Section("Games") {
                    ForEach(SidebarItem.games) { item in
                        Label(item.title, systemImage: item.symbol).tag(item)
                    }
                }
                Section {
                    ForEach(SidebarItem.others) { item in
                        Label(item.title, systemImage: item.symbol).tag(item)
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200)
        } detail: {
            Group {
                switch model.sidebar ?? .fusion {
                case .fusion: PlayPage(game: .fusion)
                case .zeroMission: PlayPage(game: .zeroMission)
                case .profiles: ProfilesPage()
                case .log: LogPage()
                }
            }
            .id(model.dataFolderMoves)  // pages that hold a path into the data folder start over after a move (S-013)
        }
        .noInitialFocus()
        .modifier(ProfileDialogs())
        .task {
            model.load()
            SeedData.addIfRequested(model: model)
            SelfTest.runIfRequested(model: model)
            Snapshot.runIfRequested(model: model, openSettings: openSettings)
        }
    }
}

/// The sidebar. Snapshot mode walks through every case; rawValue names the PNG.
/// "play" stays Fusion's page name, as before Zero Mission.
enum SidebarItem: String, CaseIterable, Identifiable {
    case fusion = "play"
    case zeroMission = "play-zero-mission"
    case profiles, log

    var id: String { rawValue }

    init(_ game: Game) {
        switch game {
        case .fusion: self = .fusion
        case .zeroMission: self = .zeroMission
        }
    }

    /// The game whose Play page this is.
    var game: Game? {
        switch self {
        case .fusion: .fusion
        case .zeroMission: .zeroMission
        case .profiles, .log: nil
        }
    }

    static var games: [SidebarItem] { allCases.filter { $0.game != nil } }
    static var others: [SidebarItem] { allCases.filter { $0.game == nil } }

    var title: String {
        switch self {
        case .fusion: Game.fusion.name
        case .zeroMission: Game.zeroMission.name
        case .profiles: String(localized: "Profiles")
        case .log: String(localized: "Log")
        }
    }

    var symbol: String {
        switch self {
        case .fusion, .zeroMission: "play.fill"
        case .profiles: "square.stack"
        case .log: "doc.text.magnifyingglass"
        }
    }
}

/// A game's Play page: the welcome page until it's built, the build progress while it builds (S-042).
struct PlayPage: View {
    @Environment(AppModel.self) private var model
    let game: Game
    // Read so the page redraws when a profile is added.
    @Query private var profiles: [Profile]

    var body: some View {
        Group {
            if let install = model.install, install.game == game {
                InstallPage(state: install)
            } else if !model.forceWelcome, profiles.contains(where: { $0.game == game }), let profile = model.currentProfile {
                ProfileSummary(profile: profile)
            } else {
                WelcomePage()
            }
        }
        .navigationTitle(game.name)
    }
}

/// A built profile: name, recipe, last played, and Play (S-005).
struct ProfileSummary: View {
    @Environment(AppModel.self) private var model
    let profile: Profile

    var body: some View {
        @Bindable var model = model
        VStack(spacing: Space.xxl) {
            VStack(spacing: Space.sm) {
                Text(profile.name)
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                Text("\(profile.game.port), built \(profile.gameVersion)")
                    .foregroundStyle(.secondary)
            }
            playControls
            VStack(spacing: Space.sm) {
                Text(PlayStats.summary(lastPlayed: profile.lastPlayedAt, playTime: profile.playTime))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if let failure = model.lastGameFailure, failure.profile == profile.uuid, !model.isPlaying {
                    FailureBanner(failure: failure)
                }
                if let failure = model.playFailure, !model.isPlaying {
                    Label(failure.message, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .multilineTextAlignment(.center)
                    if failure.needsROM {
                        Button("Choose…") { model.forceWelcome = true; model.showChooser = true }
                    }
                }
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([profile.gameFolder]) }
                    .buttonStyle(.borderless)
            }
        }
        .padding(Space.section)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .confirmationDialog("Stop the game?", isPresented: $model.confirmStop) {
            Button("Stop", role: .destructive) { model.stopGame() }
            Button("Keep Playing", role: .cancel) {}
        } message: {
            Text("Progress since your last save is lost.")
        }
        .sheet(item: $model.logSheet) { item in
            LogSheet(item: item)
        }
        .onChange(of: model.lastGameFailure) { _, failure in
            if failure != nil { AccessibilityNotification.Announcement(String(localized: "The game stopped unexpectedly")).post() }
        }
        .onChange(of: model.playFailure) { _, failure in
            if let failure { AccessibilityNotification.Announcement(failure.message).post() }
        }
    }

    @ViewBuilder var playControls: some View {
        if let startedAt = model.playStartedAt {
            VStack(spacing: Space.sm) {
                HStack(spacing: Space.md) {
                    Button("Playing…", systemImage: "gamecontroller.fill") {}
                        .buttonStyle(.borderedProminent)
                        .controlSize(.extraLarge)
                        .disabled(true)
                    Button("Stop") { model.confirmStop = true }
                        .controlSize(.extraLarge)
                        .help("Stop the game (⌘.)")
                }
                TimelineView(.periodic(from: startedAt, by: 1)) { context in
                    Text(PlayStats.clock(context.date.timeIntervalSince(startedAt)))
                        .font(.title3.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(Text("Playing for \(PlayStats.playTime(context.date.timeIntervalSince(startedAt)))"))
                }
            }
        } else {
            Button("Play", systemImage: "play.fill") { Task { await model.play() } }
                .buttonStyle(.borderedProminent)
                .controlSize(.extraLarge)
                .keyboardShortcut(.defaultAction)
                .help("Start \(profile.game.name) (⌘R)")
        }
    }
}

/// The game quit with an error: inline on the Play page, not an alert (S-007).
struct FailureBanner: View {
    @Environment(AppModel.self) private var model
    let failure: GameFailure

    var body: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            Label {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text("The game stopped unexpectedly")
                        .font(.headline)
                    Text(failure.newCrashFiles.isEmpty
                         ? String(localized: "It quit with code \(failure.status).")
                         : String(localized: "It quit with code \(failure.status) and left a crash report."))
                        .foregroundStyle(.secondary)
                    if let error = model.reportError {
                        Text(error).foregroundStyle(.orange)
                    }
                }
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
            }
            HStack(spacing: Space.md) {
                Button("Show Log") { model.showGameLog() }
                    .help("Read what the game wrote before it stopped")
                Button("Report a Problem") { model.reportProblem() }
                    .help("Save the log and the game's diagnostics to a zip on your Desktop, without your ROM")
            }
            .padding(.leading, Space.xxl)
        }
        .padding(Space.lg)
        .frame(width: 480, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(.separator, lineWidth: 1))
        .accessibilityElement(children: .contain)
    }
}

/// "Last played 1 hour ago · 2 hr, 14 min in total". Ported from AM2R Launcher Plus.
enum PlayStats {
    static func summary(lastPlayed: Date?, playTime: Double) -> String {
        guard let lastPlayed else { return String(localized: "Never played") }
        let when = lastPlayed.formatted(.relative(presentation: .named).locale(.app))
        return String(localized: "Last played \(when) · \(Self.playTime(playTime)) in total")
    }

    /// "2 hours ago", or "Never" (the Profiles list).
    static func lastPlayed(_ date: Date?) -> String {
        date.map { $0.formatted(.relative(presentation: .named).locale(.app)) } ?? String(localized: "Never")
    }

    /// "2 hr, 14 min", "less than a minute"
    static func playTime(_ seconds: Double) -> String {
        seconds < 60 ? String(localized: "less than a minute")
            : Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated).locale(.app))
    }

    /// "0:12:34" for the running timer.
    static func clock(_ seconds: Double) -> String {
        Duration.seconds(max(0, seconds)).formatted(.time(pattern: .hourMinuteSecond))
    }
}

/// What the launcher did, line by line.
struct LogPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        LogViewer(model: model.logViewer, options: LogViewerOptions(
            emptyTitle: String(localized: "No Activity Yet"),
            emptyMessage: String(localized: "What Metroid Advance Launcher Plus does is written here: builds, and each time the game starts or stops.")
        ))
        .navigationTitle("Log")
    }
}

/// Seed mode for snapshots: a chosen ROM (only its path; there is no file), two profiles, and a few log lines.
enum SeedData {
    static func addIfRequested(model: AppModel) {
        guard TestRun.isSeeded() else { return }
        for game in Game.allCases where model.rom(for: game) == nil {
            let url = URL(fileURLWithPath: "/Users/Shared/ROMs/\(game.romName).zip")
            model.context.insert(RomSource(rom: ROMCheck.ROM(url: url, game: game, kind: .zip, member: game.fileName, sha1: game.sha1)))
            try? model.context.save()
        }
        if !model.profiles.contains(where: { $0.game == .zeroMission }) {
            let profile = Profile(name: "Metroid Zero Mission", gameVersion: "2026.12.02", game: .zeroMission)
            profile.installedAt = Date(timeIntervalSince1970: 1_795_200_000)
            profile.lastPlayedAt = Date.now.addingTimeInterval(-26 * 3600)
            profile.playTime = 3720
            model.context.insert(profile)
            try? model.context.save()
        }
        if !model.profiles.contains(where: { $0.game == .fusion }) {
            let profile = Profile(name: "Metroid Fusion", gameVersion: "2026.12.02")
            profile.installedAt = Date(timeIntervalSince1970: 1_795_100_000)
            profile.lastPlayedAt = Date.now.addingTimeInterval(-2 * 3600)
            profile.playTime = 8040
            model.context.insert(profile)
            try? model.context.save()
        }
        if model.profiles.count == 2 {
            let practice = Profile(name: "Practice", gameVersion: "2026.12.02")
            practice.installedAt = Date(timeIntervalSince1970: 1_794_500_000)
            practice.lastPlayedAt = Date.now.addingTimeInterval(-5 * 86400)
            practice.playTime = 1260
            model.context.insert(practice)
            try? model.context.save()
        }
        let log = model.log
        log.post(.info, "Checked the ROM: Metroid Fusion (USA)", source: "ROM")
        log.post(.info, "Building MetroidFusionRecomp, recipe 2026.12.02", source: "Build")
        log.post(.debug, "[96/138] Building CXX object CMakeFiles/MetroidFusionRecomp.dir/generated/cart/recompiled_003.cpp.o", source: "Build")
        log.post(.info, "Metroid Fusion 2026.12.02 is ready", source: "Build")
        log.post(.info, "Started the game", source: "Play")
        log.post(.error, "The game ended after 81 s with status 134", source: "Play")
    }

    /// A short made-up game log in the game's own style, for the log sheet snapshot.
    static func gameLog() -> URL {
        let folder = DataFolder.url.appending(path: "Logs/seed", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "2026-12-02T13-45-37.log")
        try? """
        cpu_backend=static-recompiled
        host_window: renderer=metal flags=0x0000000a vsync=no scaler=nearest
        host_window: open display=0 mode=2560x1440@60Hz
        host_window: controller=Wireless Controller id=0 gyro=unavailable
        [gbarecomp:runtime] present-in-place ON
        host_window: presentation drawable=960x640 output=960x640 window=960x640
        runtime_arm: generated call-return stack overflow at return_pc=0x08000BB2
        self_heal_recompile=DISABLED (build default)

        """.write(to: file, atomically: true, encoding: .utf8)
        return file
    }
}
