import KotoTVCore
import SwiftUI

/// Handles Quick Connect (6-digit pairing), password sign-in, and initial admin setup for a probed server.
struct ServerAuthStepView: View {
    enum Mode: Equatable {
        case adminSetup
        case signIn(quickConnectEnabled: Bool)
    }

    private enum AuthTab: String, CaseIterable, Identifiable {
        case quickConnect
        case password

        var id: String { rawValue }

        var title: String {
            switch self {
                case .quickConnect: "Quick Connect"
                case .password: String(localized: "パスワード")
            }
        }
    }

    private enum AuthField: Hashable {
        case username
        case displayName
        case password
    }

    @Environment(AppState.self) private var appState

    let endpoint: ServerEndpoint
    let mode: Mode
    let onBack: () -> Void

    private let authClient: KotoTVAPIClient

    #if os(tvOS)
    @State private var selectedTab: AuthTab = .quickConnect
    #else
    @State private var selectedTab: AuthTab = .password
    #endif
    @State private var username = ""
    @State private var displayName = ""
    @State private var password = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @FocusState private var focusedField: AuthField?

    @State private var quickConnect: QuickConnectInitiateResponse?
    @State private var quickConnectStatus: QuickConnectState = .pending
    @State private var isInitiatingQC = false
    @State private var pollTask: Task<Void, Never>?

    init(endpoint: ServerEndpoint, mode: Mode, onBack: @escaping () -> Void) {
        self.endpoint = endpoint
        self.mode = mode
        self.onBack = onBack
        authClient = KotoTVAPIClient(endpoint: endpoint)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Button(action: onBack) {
                    Label("サーバー変更", systemImage: "chevron.left")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(KotoTheme.signalBlue)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer()

                Text(endpoint.displayHost)
                    .font(.footnote.monospaced())
                    .foregroundStyle(KotoTheme.textTertiary)
                    .lineLimit(1)
            }

            switch mode {
                case .adminSetup:
                    adminSetupSection
                case let .signIn(quickConnectEnabled):
                    if quickConnectEnabled {
                        Picker("認証方式", selection: $selectedTab) {
                            ForEach(AuthTab.allCases) { tab in
                                Text(tab.title).tag(tab)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    if quickConnectEnabled && selectedTab == .quickConnect {
                        quickConnectSection
                    } else {
                        passwordLoginSection
                    }
            }

            if let errorMessage {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                    Text(errorMessage)
                }
                .font(.footnote)
                .foregroundStyle(KotoTheme.warnAmber)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(KotoTheme.warnAmber.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .onDisappear {
            pollTask?.cancel()
        }
        .task(id: selectedTab) {
            if case .signIn(true) = mode, selectedTab == .quickConnect, quickConnect == nil {
                await startQuickConnect()
            }
        }
    }

    private var quickConnectSection: some View {
        VStack(spacing: 20) {
            VStack(spacing: 6) {
                Text("Quick Connect でサインイン")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.white)
                Text("ログイン済み端末の設定 › Quick Connect とデバイスで\n下の 6 桁コードを入力してください。")
                    .font(.footnote)
                    .foregroundStyle(KotoTheme.textSecondary)
                    .multilineTextAlignment(.center)
            }

            if isInitiatingQC {
                ProgressView("コードを発行中…")
                    .tint(.white)
                    .foregroundStyle(KotoTheme.textSecondary)
                    .frame(height: 92)
            } else if let qc = quickConnect {
                VStack(spacing: 12) {
                    Text(qc.formattedCode)
                        .font(.system(size: 44, weight: .bold, design: .monospaced))
                        .tracking(6)
                        .foregroundStyle(.white)
                        .textSelection(.enabled)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 16)
                        .background(KotoTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(KotoTheme.hairline, lineWidth: 1),
                        )
                        .accessibilityLabel(qc.code.map(String.init).joined(separator: "、"))

                    if quickConnectStatus == .expired {
                        Text("コードの有効期限が切れました")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(KotoTheme.warnAmber)
                    } else {
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            let remaining = max(0, Int(qc.expiresAt.timeIntervalSince(context.date)))
                            HStack(spacing: 8) {
                                ProgressView().controlSize(.mini).tint(KotoTheme.signalBlue)
                                Text("承認を待機中…（残り \(remaining / 60):\(String(format: "%02d", remaining % 60))）")
                                    .font(.footnote.monospacedDigit())
                                    .foregroundStyle(KotoTheme.textSecondary)
                            }
                        }
                    }
                }
            }

            if quickConnectStatus == .expired {
                Button {
                    Task { await startQuickConnect() }
                } label: {
                    Label("新しいコードを発行", systemImage: "arrow.clockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(GlassPillButtonStyle(prominent: true))
            } else {
                Button {
                    Task { await startQuickConnect() }
                } label: {
                    Label("新しいコードを発行", systemImage: "arrow.clockwise")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(KotoTheme.signalBlue)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var passwordLoginSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("アカウントでサインイン")
                .font(.title3.weight(.bold))
                .foregroundStyle(.white)

            inputField("ユーザー名", text: $username, field: .username) {
                focusedField = .password
            }
            inputField("パスワード", text: $password, field: .password) {
                if !username.isEmpty && !password.isEmpty && !isSubmitting {
                    submitLogin()
                }
            }

            Button {
                submitLogin()
            } label: {
                HStack(spacing: 8) {
                    if isSubmitting { ProgressView().controlSize(.small).tint(.black) }
                    Text(isSubmitting ? String(localized: "サインイン中…") : String(localized: "サインイン"))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(GlassPillButtonStyle(prominent: true))
            .disabled(isSubmitting || username.isEmpty || password.isEmpty)
            .padding(.top, 4)
        }
    }

    private var adminSetupSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("初期管理者アカウントを作成")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.white)
                Text("このサーバーにはまだユーザーが登録されていません。最初の管理者を作成してください。")
                    .font(.footnote)
                    .foregroundStyle(KotoTheme.textSecondary)
            }

            inputField("ユーザー名（英数字）", text: $username, field: .username) {
                focusedField = .displayName
            }
            inputField("表示名（例: 管理者）", text: $displayName, field: .displayName) {
                focusedField = .password
            }
            inputField("パスワード（8文字以上）", text: $password, field: .password) {
                if !username.isEmpty && !displayName.isEmpty && password.count >= 8 && !isSubmitting {
                    submitAdminSetup()
                }
            }

            Button {
                submitAdminSetup()
            } label: {
                HStack(spacing: 8) {
                    if isSubmitting { ProgressView().controlSize(.small).tint(.black) }
                    Text(isSubmitting ? String(localized: "作成中…") : String(localized: "管理者を作成して開始"))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(GlassPillButtonStyle(prominent: true))
            .disabled(isSubmitting || username.isEmpty || displayName.isEmpty || password.count < 8)
            .padding(.top, 4)
        }
        .onAppear {
            if username.isEmpty { username = "admin" }
        }
    }

    // MARK: - Input Helper

    private func inputField(
        _ placeholder: LocalizedStringKey,
        text: Binding<String>,
        field: AuthField,
        onSubmit: @escaping () -> Void,
    ) -> some View {
        let isPassword = field == .password
        let isNewPassword = isPassword && mode == .adminSetup
        let submitLabel: SubmitLabel = isPassword ? (isNewPassword ? .done : .go) : .next

        return Group {
            if isPassword {
                SecureField(placeholder, text: text)
                    .textContentType(isNewPassword ? .newPassword : .password)
            } else {
                TextField(placeholder, text: text)
                    .textContentType(field == .username ? .username : .name)
                    #if os(iOS) || os(tvOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .autocorrectionDisabled()
            }
        }
        .focused($focusedField, equals: field)
        .submitLabel(submitLabel)
        .onSubmit(onSubmit)
        .textFieldStyle(.plain)
        .font(.body)
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .background(KotoTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(KotoTheme.hairline, lineWidth: 1),
        )
    }
}

private extension ServerAuthStepView {
    func startQuickConnect() async {
        pollTask?.cancel()
        isInitiatingQC = true
        errorMessage = nil

        do {
            let initiated = try await authClient.initiateQuickConnect(device: DeviceIdentity.current())
            quickConnect = initiated
            if quickConnectStatus != .pending { quickConnectStatus = .pending }
            isInitiatingQC = false
            startPolling(secret: initiated.secret)
        } catch {
            isInitiatingQC = false
            errorMessage = error.localizedDescription
        }
    }

    func startPolling(secret: String) {
        pollTask?.cancel()
        let client = authClient
        pollTask = Task {
            var consecutiveErrors = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                if Task.isCancelled { break }
                do {
                    let status = try await client.pollQuickConnectStatus(secret: secret)
                    consecutiveErrors = 0
                    if quickConnectStatus != status.status { quickConnectStatus = status.status }
                    switch status.status {
                        case .authorized:
                            let tokenResponse = try await client.exchangeQuickConnect(secret: secret)
                            await appState.completeAuthentication(endpoint: endpoint, response: tokenResponse)
                            return
                        case .expired, .consumed:
                            return
                        case .pending:
                            continue
                    }
                } catch {
                    consecutiveErrors += 1
                    if consecutiveErrors >= 5 {
                        errorMessage = String(localized: "サーバーとの通信が不安定です。新しいコードを再発行してください。")
                        return
                    }
                }
            }
        }
    }

    func submitLogin() {
        isSubmitting = true
        errorMessage = nil
        let request = LoginRequest(username: username, password: password, device: DeviceIdentity.current())
        Task {
            do {
                let response = try await authClient.login(request)
                await appState.completeAuthentication(endpoint: endpoint, response: response)
            } catch {
                errorMessage = error.localizedDescription
            }
            isSubmitting = false
        }
    }

    func submitAdminSetup() {
        isSubmitting = true
        errorMessage = nil
        let request = SetupAdminRequest(
            username: username,
            displayName: displayName,
            password: password,
            device: DeviceIdentity.current(),
        )
        Task {
            do {
                let response = try await authClient.setupAdmin(request)
                await appState.completeAuthentication(endpoint: endpoint, response: response)
            } catch {
                errorMessage = error.localizedDescription
            }
            isSubmitting = false
        }
    }
}
