import KotoTVCore
import LicenseList
import QuantumLeapAppInfo
import SwiftUI
#if os(iOS)
import QuantumLeap
#endif

struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @State private var showClearCacheConfirmation = false
    @State private var showSignOutConfirmation = false

    @MainActor private static let appInfo = AppInfo()

    var body: some View {
        @Bindable var settings = appState.settings

        Form {
            // Identity header (non-interactive summary; device management lives in the section below)
            Section {
                SettingsProfileRow(
                    user: appState.currentUser,
                    isDemoMode: settings.isDemoMode,
                    healthLevel: appState.health?.overallLevel,
                )
            }
            .listRowBackground(KotoTheme.surface)

            // Server & device linking
            Section("接続とデバイス") {
                NavigationLink {
                    ServerConnectionSettingsView()
                } label: {
                    HStack(spacing: 12) {
                        SettingsIconBadge(systemName: "server.rack", color: KotoTheme.signalBlue)
                        Text("サーバー接続")
                        Spacer()
                        Text(settings.isDemoMode ? String(localized: "デモ") : appState.client.endpoint.displayHost)
                            .font(.body.monospacedDigit())
                            .foregroundStyle(KotoTheme.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                }

                NavigationLink {
                    AccountDevicesView()
                } label: {
                    HStack(spacing: 12) {
                        SettingsIconBadge(systemName: "key.radiowaves.forward.fill", color: .purple)
                        Text("Quick Connect とデバイス")
                        Spacer()
                        if !appState.activeSessions.isEmpty {
                            Text("\(appState.activeSessions.count)")
                                .font(.body.monospacedDigit())
                                .foregroundStyle(KotoTheme.textSecondary)
                        }
                    }
                }
            }
            .listRowBackground(KotoTheme.surface)

            // Display & playback preferences
            Section("表示と再生") {
                HStack(spacing: 12) {
                    SettingsIconBadge(systemName: "calendar", color: .pink)
                    Picker("番組表スタイル", selection: $settings.epgDisplayStyle) {
                        ForEach(EPGDisplayStyle.allCases) { style in
                            Text(style.shortName).tag(style)
                        }
                    }
                }

                HStack(spacing: 12) {
                    SettingsIconBadge(systemName: "sparkles.tv", color: .indigo)
                    Picker("デフォルト画質", selection: $settings.preferredQuality) {
                        ForEach(StreamQuality.allCases) { quality in
                            Text(quality.shortName).tag(quality)
                        }
                    }
                }

                HStack(spacing: 12) {
                    SettingsIconBadge(systemName: "film", color: .teal)
                    Picker("映像コーデック", selection: $settings.preferredCodec) {
                        ForEach(StreamCodec.allCases) { codec in
                            Text(codec.shortName).tag(codec)
                        }
                    }
                }

                HStack(spacing: 12) {
                    SettingsIconBadge(systemName: "waveform.path.ecg", color: .mint)
                    Toggle("ストリーム統計を表示", isOn: $settings.showDiagnosticsOverlay)
                        .tint(KotoTheme.okGreen)
                }
            }
            .listRowBackground(KotoTheme.surface)

            // Diagnostics & local cache
            Section("サーバーとキャッシュ") {
                NavigationLink {
                    ServerHealthView()
                } label: {
                    HStack(spacing: 12) {
                        SettingsIconBadge(systemName: "heart.text.square.fill", color: KotoTheme.okGreen)
                        Text("サーバーヘルス")
                        Spacer()
                        if let health = appState.health {
                            Text(health.overallLevel.displayName)
                                .font(.body)
                                .foregroundStyle(KotoTheme.statusColor(for: health.overallLevel))
                        }
                    }
                }

                if let version = appState.serverVersion {
                    HStack(spacing: 12) {
                        SettingsIconBadge(systemName: "cpu.fill", color: .gray)
                        Text("サーバーバージョン")
                        Spacer()
                        Text(version)
                            .font(.body.monospacedDigit())
                            .foregroundStyle(KotoTheme.textSecondary)
                    }
                }

                HStack(spacing: 12) {
                    SettingsIconBadge(systemName: "internaldrive.fill", color: .orange)
                    Text("ローカルキャッシュ")
                    Spacer()
                    Text(cacheSizeText)
                        .font(.body.monospacedDigit())
                        .foregroundStyle(KotoTheme.textSecondary)
                }

                Button(role: .destructive) {
                    showClearCacheConfirmation = true
                } label: {
                    Text("キャッシュを削除")
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                .disabled(appState.cacheStats.isEmpty)
            }
            .listRowBackground(KotoTheme.surface)

            // Version & automatically generated OSS licenses via QuantumLeap + cybozu/LicenseList
            #if os(iOS)
            QuantumLeap.Version {
                NavigationLink {
                    LicenseListView()
                        .licenseViewStyle(.withRepositoryAnchorLink)
                        .navigationTitle("ライセンス")
                } label: {
                    Text("ライセンス")
                }
            }
            .listRowBackground(KotoTheme.surface)
            #else
            Section("バージョン情報") {
                if let version = Self.appInfo.version {
                    LabeledContent("バージョン") {
                        Text(version).font(.body.monospacedDigit())
                    }
                }
                if let build = Self.appInfo.build {
                    LabeledContent("ビルド番号") {
                        Text(build).font(.body.monospacedDigit())
                    }
                }
                NavigationLink {
                    LicenseListView()
                        .licenseViewStyle(.withRepositoryAnchorLink)
                        .navigationTitle("ライセンス")
                } label: {
                    Text("ライセンス")
                }
            }
            .listRowBackground(KotoTheme.surface)
            #endif

            if appState.currentUser != nil || settings.isDemoMode {
                Section {
                    Button(role: .destructive) {
                        showSignOutConfirmation = true
                    } label: {
                        Text(settings.isDemoMode ? String(localized: "デモモードを終了") : String(localized: "サインアウト"))
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
                .listRowBackground(KotoTheme.surface)
            }
        }
        #if !os(tvOS)
        .scrollContentBackground(.hidden)
        #endif
        .kotoReadableScrollWidth()
        .contentMargins(.bottom, 28, for: .scrollContent)
        .background(KotoTheme.canvas.ignoresSafeArea())
        .tint(KotoTheme.signalBlue)
        .navigationTitle("設定")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(KotoTheme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        #endif
        .alert(
            "キャッシュを削除しますか？",
            isPresented: $showClearCacheConfirmation,
        ) {
            Button("キャンセル", role: .cancel) {}
            Button("削除", role: .destructive) {
                Task { await appState.clearLocalCache() }
            }
        } message: {
            Text("ローカルキャッシュ（\(cacheSizeText)）を削除します。サーバー上の録画データや予約は削除されません。")
        }
        .alert(
            settings.isDemoMode
                ? String(localized: "デモモードを終了しますか？")
                : String(localized: "サインアウトしますか？"),
            isPresented: $showSignOutConfirmation,
        ) {
            Button("キャンセル", role: .cancel) {}
            Button(
                settings.isDemoMode ? String(localized: "終了") : String(localized: "サインアウト"),
                role: .destructive,
            ) {
                Task { await appState.signOut() }
            }
        } message: {
            Text(
                settings.isDemoMode
                    ? String(localized: "サーバー接続画面に戻ります。")
                    : String(localized: "この端末からサインアウトし、サーバー接続画面に戻ります。"),
            )
        }
        .task {
            async let statsTask: Void = appState.refreshCacheStats()
            if appState.health == nil {
                async let healthTask: Void = appState.refreshHealth()
                _ = await (statsTask, healthTask)
            } else {
                await statsTask
            }
        }
    }

    private var cacheSizeText: String {
        KotoTVFormatters.byteCount(appState.cacheStats.totalBytes)
    }
}
