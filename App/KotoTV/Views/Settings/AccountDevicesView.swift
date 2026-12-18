import KotoTVCore
import SwiftUI

/// Manage connected devices and approve Quick Connect requests from other devices (e.g. Apple TV).
struct AccountDevicesView: View {
    @Environment(AppState.self) private var appState

    @State private var showQuickConnectSheet = false
    @State private var toastMessage: String?
    @State private var toastTask: Task<Void, Never>?
    @State private var revokeError: String?
    @State private var pendingRevokeSession: UserSessionInfo?

    var body: some View {
        Form {
            quickConnectSection
            sessionsSection
        }
        #if !os(tvOS)
        .scrollContentBackground(.hidden)
        #endif
        #if os(iOS)
        .listSectionSpacing(22)
        #endif
        .kotoReadableScrollWidth()
        .background(KotoTheme.canvas.ignoresSafeArea())
        .tint(KotoTheme.signalBlue)
        .navigationTitle("Quick Connect とデバイス")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(KotoTheme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        #endif
        .refreshable {
            await appState.refreshSessions()
        }
        #if !os(iOS)
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button {
                    Task { await appState.refreshSessions() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
            }
        }
        #endif
        .sheet(isPresented: $showQuickConnectSheet) {
            QuickConnectOTPSheet { code in
                let res = try await appState.authorizeQuickConnect(code: code)
                let message = String(localized: "\(res.deviceName) を承認しました")
                showToast(message)
                return message
            }
        }
        .overlay(alignment: .bottom) {
            if let toastMessage {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(KotoTheme.okGreen)
                    Text(toastMessage)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(KotoTheme.hairline, lineWidth: 1))
                .shadow(color: .black.opacity(0.35), radius: 12, y: 4)
                .padding(.bottom, 16)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy(duration: 0.25), value: toastMessage)
        .onDisappear {
            toastTask?.cancel()
        }
        .alert(
            "このデバイスをサインアウトしますか？",
            isPresented: Binding(
                get: { pendingRevokeSession != nil },
                set: { if !$0 { pendingRevokeSession = nil } },
            ),
            presenting: pendingRevokeSession,
        ) { session in
            Button("キャンセル", role: .cancel) {
                pendingRevokeSession = nil
            }
            Button("サインアウト", role: .destructive) {
                revoke(session)
                pendingRevokeSession = nil
            }
        } message: { session in
            Text("\(session.deviceName)（\(session.platform)）のセッションを終了します。")
        }
        .task {
            await appState.refreshSessions()
        }
    }

    private var quickConnectSection: some View {
        Section {
            Button {
                showQuickConnectSheet = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "key.radiowaves.forward.fill")
                        .font(.body)
                        .foregroundStyle(KotoTheme.signalBlue)
                        .frame(width: 24, alignment: .center)
                    Text("コードを入力して承認")
                        .font(.body)
                        .foregroundStyle(KotoTheme.signalBlue)
                    Spacer()
                }
            }
        } footer: {
            Text("別の端末に表示された 6 桁コードを入力すると、パスワードなしでサインインできます。")
        }
        .listRowBackground(KotoTheme.surface)
    }

    private var sessionsSection: some View {
        Section {
            if let revokeError {
                Text(revokeError)
                    .font(.footnote)
                    .foregroundStyle(KotoTheme.warnAmber)
            }

            if appState.activeSessions.isEmpty {
                Text("接続中のデバイスはありません。")
                    .font(.body)
                    .foregroundStyle(KotoTheme.textSecondary)
            } else {
                ForEach(appState.activeSessions) { session in
                    sessionRow(session)
                        #if os(iOS)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            if !session.isCurrent {
                                Button(role: .destructive) {
                                    pendingRevokeSession = session
                                } label: {
                                    Label("サインアウト", systemImage: "rectangle.portrait.and.arrow.right")
                                }
                            }
                        }
                        #endif
                }
            }
        } header: {
            Text("接続中のデバイス")
        }
        .listRowBackground(KotoTheme.surface)
    }

    private func sessionRow(_ session: UserSessionInfo) -> some View {
        HStack(spacing: 12) {
            Image(systemName: iconName(for: session.platform))
                .font(.body)
                .foregroundStyle(session.isCurrent ? KotoTheme.signalBlue : KotoTheme.textSecondary)
                .frame(width: 24, alignment: .center)

            VStack(alignment: .leading, spacing: 2) {
                Text(session.deviceName)
                    .font(.body)
                    .foregroundStyle(.white)
                    .lineLimit(1)

                if session.isCurrent {
                    Text("この端末 · \(session.platform)")
                        .font(.footnote)
                        .foregroundStyle(KotoTheme.okGreen)
                } else {
                    Text("\(relativeLastUsed(session.lastUsedAt)) · \(session.platform)")
                        .font(.footnote)
                        .foregroundStyle(KotoTheme.textSecondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            if !session.isCurrent {
                Menu {
                    Button(role: .destructive) {
                        pendingRevokeSession = session
                    } label: {
                        Label("サインアウト", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(KotoTheme.textSecondary)
                        .frame(width: 44, height: 36)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("\(session.deviceName) の操作")
            }
        }
        .padding(.vertical, 2)
    }

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = .current
        formatter.unitsStyle = .short
        return formatter
    }()

    private func relativeLastUsed(_ date: Date) -> String {
        if abs(date.timeIntervalSinceNow) < 60 {
            return String(localized: "オンライン")
        }
        let relative = Self.relativeFormatter.localizedString(for: date, relativeTo: .now)
        return String(localized: "最終利用 \(relative)")
    }

    private func iconName(for platform: String) -> String {
        let lower = platform.lowercased()
        if lower.contains("tvos") { return "appletv" }
        if lower.contains("ipad") { return "ipad" }
        if lower.contains("ios") { return "iphone" }
        if lower.contains("mac") { return "laptopcomputer" }
        return "globe"
    }

    private func showToast(_ message: String) {
        toastTask?.cancel()
        toastMessage = message
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2.8))
            if !Task.isCancelled {
                toastMessage = nil
            }
        }
    }

    private func revoke(_ session: UserSessionInfo) {
        revokeError = nil
        Task {
            do {
                try await appState.revokeSession(session)
            } catch {
                revokeError = error.localizedDescription
            }
        }
    }
}
