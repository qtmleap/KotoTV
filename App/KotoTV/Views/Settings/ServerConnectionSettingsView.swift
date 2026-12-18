import KotoTVCore
import SwiftUI

/// Sub-screen for editing server URL, testing connectivity, and toggling demo mode.
struct ServerConnectionSettingsView: View {
    @Environment(AppState.self) private var appState

    @State private var serverInput = ""
    @State private var isTesting = false
    @State private var connectionMessage: String?
    @State private var connectionSucceeded = false
    @State private var showWizardConfirmation = false
    @State private var pendingDemoToggleValue: Bool?

    private var trimmedInput: String {
        serverInput.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasURLChange: Bool {
        trimmedInput != appState.settings.serverURLString.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        @Bindable var settings = appState.settings

        Form {
            Section {
                HStack(spacing: 8) {
                    Circle()
                        .fill(settings.isDemoMode ? KotoTheme.signalBlue : KotoTheme.okGreen)
                        .frame(width: 8, height: 8)

                    TextField(
                        "",
                        text: $serverInput,
                        prompt: Text(verbatim: "https://kototv.example.com"),
                    )
                    #if os(iOS) || os(tvOS)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    #endif
                    .autocorrectionDisabled()
                    .font(.body.monospaced())
                    .foregroundStyle(settings.isDemoMode ? KotoTheme.textTertiary : .white)

                    if !settings.isDemoMode, !serverInput.isEmpty {
                        Button {
                            serverInput = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(KotoTheme.textTertiary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("URLをクリア")
                    }
                }

                Button {
                    connect()
                } label: {
                    HStack(spacing: 8) {
                        if isTesting {
                            ProgressView().controlSize(.small)
                        }
                        Text(
                            isTesting
                                ? String(localized: "接続を確認中…")
                                : (hasURLChange ? String(localized: "接続テストして保存") : String(localized: "現在の接続を確認")),
                        )
                    }
                }
                .disabled(settings.isDemoMode || isTesting || trimmedInput.isEmpty)

                if let connectionMessage {
                    Text(connectionMessage)
                        .font(.footnote)
                        .foregroundStyle(connectionSucceeded ? KotoTheme.okGreen : KotoTheme.warnAmber)
                }
            } header: {
                Text("KotoTV サーバー")
            } footer: {
                if settings.isDemoMode {
                    Text("デモモード中は URL 編集が無効です。実サーバーに接続するには下のデモモードをオフにしてください。")
                }
            }
            .disabled(settings.isDemoMode)
            .listRowBackground(KotoTheme.surface)

            Section("切り替え") {
                Toggle("デモモードを使用", isOn: Binding(
                    get: { settings.isDemoMode },
                    set: { newValue in
                        pendingDemoToggleValue = newValue
                    },
                ))
                .tint(KotoTheme.okGreen)

                Button("サーバー接続ウィザードを開く") {
                    showWizardConfirmation = true
                }
            }
            .listRowBackground(KotoTheme.surface)
        }
        #if !os(tvOS)
        .scrollContentBackground(.hidden)
        #endif
        .kotoReadableScrollWidth()
        .background(KotoTheme.canvas.ignoresSafeArea())
        .tint(KotoTheme.signalBlue)
        .navigationTitle("サーバー接続")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(KotoTheme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        #endif
        .alert(
            pendingDemoToggleValue == true
                ? String(localized: "デモモードに切り替えますか？")
                : String(localized: "実サーバー接続に戻しますか？"),
            isPresented: Binding(
                get: { pendingDemoToggleValue != nil },
                set: { if !$0 { pendingDemoToggleValue = nil } },
            ),
        ) {
            Button("キャンセル", role: .cancel) {
                pendingDemoToggleValue = nil
            }
            Button(pendingDemoToggleValue == true ? String(localized: "切り替え") : String(localized: "接続する")) {
                let target = pendingDemoToggleValue ?? false
                pendingDemoToggleValue = nil
                applyDemoModeToggle(target)
            }
        } message: {
            Text(
                pendingDemoToggleValue == true
                    ? String(localized: "サンプルデータで動作を確認するオフラインモードに切り替えます。")
                    : String(localized: "設定されたサーバー（\(appState.settings.serverURLString)）へ接続します。"),
            )
        }
        .confirmationDialog(
            "サーバー接続ウィザードを開きますか？",
            isPresented: $showWizardConfirmation,
            titleVisibility: .visible,
        ) {
            Button("接続ウィザードへ進む") {
                settings.hasCompletedSetup = false
            }
            Button("キャンセル", role: .cancel) {}
        } message: {
            Text("別のサーバーへの切り替えや、初回セットアップ・サインインをやり直せます。")
        }
        .onAppear {
            if serverInput.isEmpty {
                serverInput = settings.serverURLString
            }
        }
    }

    private func applyDemoModeToggle(_ enabled: Bool) {
        if enabled {
            Task { await appState.enterDemoMode() }
        } else {
            connect()
        }
    }

    private func connect() {
        isTesting = true
        connectionMessage = nil
        let target = trimmedInput
        Task {
            do {
                let outcome = try await appState.probeServer(urlString: target)
                switch outcome {
                    case .ready:
                        connectionSucceeded = true
                        connectionMessage = String(localized: "接続しました（\(appState.client.endpoint.displayHost)）")
                    case .needsAdminSetup, .needsAuthentication:
                        appState.settings.serverURLString = target
                        appState.settings.hasCompletedSetup = false
                }
            } catch {
                connectionSucceeded = false
                connectionMessage = error.localizedDescription
            }
            isTesting = false
        }
    }
}
