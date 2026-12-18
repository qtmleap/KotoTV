import KotoTVCore
import SwiftUI

struct RootView: View {
    @Environment(AppState.self) private var appState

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
            if appState.settings.hasCompletedSetup {
                await appState.hydrateFromCache()
                await appState.refreshAll()
                appState.startRecordingEventListener()
            }
        }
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
