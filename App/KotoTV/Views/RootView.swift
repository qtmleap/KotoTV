import KotoTVCore
import SwiftUI

struct RootView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.scenePhase) private var scenePhase
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    var body: some View {
        @Bindable var bindableState = appState

        Group {
            if !appState.settings.hasCompletedSetup {
                ServerSetupView()
            } else {
                mainTabs(selection: $bindableState.selectedTab)
            }
        }
        .preferredColorScheme(.dark)
        .typesettingLanguage(Locale.Language(identifier: "ja"))
        #if os(macOS)
        .sheet(item: $bindableState.activeLiveChannel) { channel in
            LivePlayerView(
                channel: channel,
                client: appState.client,
                settings: appState.settings,
            )
            .environment(appState)
        }
        .sheet(item: $bindableState.activeRecording) { recording in
            RecordingPlayerView(
                recording: recording,
                client: appState.client,
            )
            .environment(appState)
        }
        #else
        .fullScreenCover(item: $bindableState.activeLiveChannel) { channel in
            LivePlayerView(
                channel: channel,
                client: appState.client,
                settings: appState.settings,
            )
            .environment(appState)
        }
        .fullScreenCover(item: $bindableState.activeRecording) { recording in
            RecordingPlayerView(
                recording: recording,
                client: appState.client,
            )
            .environment(appState)
        }
        #endif
        .task {
            guard appState.settings.hasCompletedSetup else { return }
            // Cache hydrate + network refresh start together; iPhone defers /api/health to the health screen.
            await appState.startSession(includeHealth: !isCompactPhoneLayout)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
                case .active: appState.sceneDidBecomeActive()
                case .background: appState.sceneDidEnterBackground()
                default: break
            }
        }
    }

    private var isCompactPhoneLayout: Bool {
        #if os(iOS)
        isPhoneIdiom || horizontalSizeClass == .compact
        #else
        false
        #endif
    }

    private var isPhoneIdiom: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .phone
        #else
        false
        #endif
    }

    @ViewBuilder
    private func mainTabs(selection: Binding<MainTab>) -> some View {
        if isPhoneIdiom {
            TabView(selection: selection) {
                Tab(MainTab.live.title, systemImage: MainTab.live.systemImage, value: MainTab.live) {
                    NavigationStack { ChannelListView() }
                }
                Tab(MainTab.epg.title, systemImage: MainTab.epg.systemImage, value: MainTab.epg) {
                    NavigationStack { EPGView() }
                }
                Tab(MainTab.recordings.title, systemImage: MainTab.recordings.systemImage, value: MainTab.recordings) {
                    NavigationStack { RecordingsView() }
                }
                Tab(MainTab.settings.title, systemImage: MainTab.settings.systemImage, value: MainTab.settings) {
                    NavigationStack { SettingsView() }
                }
            }
            .tint(KotoTheme.signalBlue)
        } else {
            TabView(selection: selection) {
                Tab(MainTab.live.title, systemImage: MainTab.live.systemImage, value: MainTab.live) {
                    NavigationStack { ChannelListView() }
                }
                Tab(MainTab.epg.title, systemImage: MainTab.epg.systemImage, value: MainTab.epg) {
                    NavigationStack { EPGView() }
                }

                TabSection("ライブラリ") {
                    Tab(String(localized: "録画済み"), systemImage: MainTab.recordings.systemImage, value: MainTab.recordings) {
                        NavigationStack { RecordingsView(lockedFilter: .recorded) }
                    }
                    Tab(MainTab.schedules.title, systemImage: MainTab.schedules.systemImage, value: MainTab.schedules) {
                        NavigationStack { RecordingsView(lockedFilter: .schedules) }
                    }
                }

                TabSection("システム") {
                    Tab(MainTab.serverHealth.title, systemImage: MainTab.serverHealth.systemImage, value: MainTab.serverHealth) {
                        NavigationStack { ServerHealthView() }
                    }
                    Tab(MainTab.settings.title, systemImage: MainTab.settings.systemImage, value: MainTab.settings) {
                        NavigationStack { SettingsView() }
                    }
                }
            }
            #if os(iOS) || os(macOS)
            .tabViewStyle(.sidebarAdaptable)
            #endif
            .tint(KotoTheme.signalBlue)
        }
    }
}

enum MainTab: String, CaseIterable, Identifiable, Hashable {
    case live
    case epg
    case recordings
    case schedules
    case serverHealth
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
            case .live: String(localized: "テレビ")
            case .epg: String(localized: "番組表")
            case .recordings: String(localized: "録画")
            case .schedules: String(localized: "予約")
            case .serverHealth: String(localized: "サーバーヘルス")
            case .settings: String(localized: "設定")
        }
    }

    var systemImage: String {
        switch self {
            case .live: "tv"
            case .epg: "calendar.day.timeline.left"
            case .recordings: "film.stack"
            case .schedules: "calendar.badge.clock"
            case .serverHealth: "heart.text.square"
            case .settings: "gearshape"
        }
    }
}
