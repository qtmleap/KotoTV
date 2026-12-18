import KotoTVCore
import SwiftUI

/// Clean self-hosted TV server setup screen without nested card boxes.
struct ServerSetupView: View {
    @Environment(AppState.self) private var appState
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    @State private var urlInput = ""
    @State private var isTesting = false
    @State private var errorMessage: String?
    @State private var pendingAuth: (endpoint: ServerEndpoint, mode: ServerAuthStepView.Mode)?

    private struct QuickPreset: Identifiable {
        let id: String
        let label: String
        let url: String
    }

    private var presets: [QuickPreset] {
        #if DEBUG
        [
            QuickPreset(id: "mdns", label: "kototv.local", url: "http://kototv.local:11575"),
            QuickPreset(id: "local", label: "localhost", url: "http://127.0.0.1:11575"),
            QuickPreset(id: "lan", label: "LAN IP", url: "http://192.168.1.50:11575"),
        ]
        #else
        [
            QuickPreset(id: "mdns", label: "kototv.local", url: "http://kototv.local:11575"),
        ]
        #endif
    }

    var body: some View {
        ZStack {
            KotoTheme.canvas.ignoresSafeArea()

            RadialGradient(
                colors: [
                    KotoTheme.signalBlue.opacity(0.18),
                    Color.indigo.opacity(0.08),
                    .clear,
                ],
                center: .top,
                startRadius: 10,
                endRadius: 460,
            )
            .ignoresSafeArea()

            GeometryReader { proxy in
                ScrollView {
                    VStack(spacing: 28) {
                        if isRegularWidth {
                            Spacer(minLength: 24)
                        }

                        if let pending = pendingAuth {
                            ServerAuthStepView(
                                endpoint: pending.endpoint,
                                mode: pending.mode,
                                onBack: {
                                    withAnimation(.snappy) {
                                        pendingAuth = nil
                                        errorMessage = nil
                                    }
                                },
                            )
                            .frame(maxWidth: 460)
                            .padding(.top, isRegularWidth ? 0 : 20)
                            .transition(.opacity.combined(with: .move(edge: .trailing)))
                        } else {
                            if !isRegularWidth {
                                Spacer(minLength: 28)
                            }
                            headerSection
                            connectionSection
                                .frame(maxWidth: 460)
                        }

                        Button {
                            Task { await appState.enterDemoMode() }
                        } label: {
                            Text("サーバーなしで試す（デモモード）")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(KotoTheme.textSecondary)
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Spacer(minLength: 24)
                    }
                    .padding(.horizontal, 24)
                    .frame(maxWidth: .infinity, minHeight: isRegularWidth ? proxy.size.height : nil)
                }
            }
        }
        .onAppear {
            if urlInput.isEmpty {
                urlInput = appState.settings.serverURLString
            }
        }
    }

    private var isRegularWidth: Bool {
        #if os(iOS)
        horizontalSizeClass == .regular
        #else
        true
        #endif
    }

    private var headerSection: some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(KotoTheme.elevatedSurface)
                    .frame(width: 72, height: 72)
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.14), lineWidth: 1),
                    )

                Image(systemName: "tv.and.mediabox")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(spacing: 6) {
                Text("KotoTV サーバーに接続")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)

                Text("自宅の KotoTV サーバーに接続して\nライブ視聴と録画を楽しめます。")
                    .font(.subheadline)
                    .foregroundStyle(KotoTheme.textSecondary)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private var connectionSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("サーバー URL")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(KotoTheme.textSecondary)

                HStack(spacing: 8) {
                    TextField(
                        "",
                        text: $urlInput,
                        prompt: Text(verbatim: "https://kototv.example.com"),
                    )
                    .textFieldStyle(.plain)
                    #if os(iOS) || os(tvOS)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    #endif
                    .autocorrectionDisabled()
                    .font(.body.monospaced())
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(.white)

                    if !urlInput.isEmpty {
                        Button {
                            urlInput = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(KotoTheme.textTertiary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("URLをクリア")
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .background(
                    KotoTheme.surface,
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous),
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            errorMessage == nil ? KotoTheme.hairline : KotoTheme.warnAmber.opacity(0.8),
                            lineWidth: 1,
                        ),
                )
            }

            if !presets.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(presets) { preset in
                            Button {
                                urlInput = preset.url
                                errorMessage = nil
                            } label: {
                                Text(preset.label)
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(KotoTheme.textSecondary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(KotoTheme.surface, in: Capsule())
                                    .overlay(Capsule().strokeBorder(KotoTheme.hairline, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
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
                .background(
                    KotoTheme.warnAmber.opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous),
                )
            }

            Button {
                connect()
            } label: {
                HStack(spacing: 8) {
                    if isTesting {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.black)
                    }
                    Text(isTesting ? String(localized: "接続を確認中…") : String(localized: "サーバーに接続"))
                    if !isTesting {
                        Image(systemName: "arrow.right")
                            .font(.subheadline.weight(.bold))
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(GlassPillButtonStyle(prominent: true))
            .disabled(isTesting || urlInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .padding(.top, 4)
        }
    }

    private func connect() {
        isTesting = true
        errorMessage = nil
        let candidate = urlInput
        Task {
            do {
                let outcome = try await appState.probeServer(urlString: candidate)
                switch outcome {
                    case .ready:
                        break
                    case let .needsAdminSetup(endpoint):
                        withAnimation(.snappy) {
                            pendingAuth = (endpoint, .adminSetup)
                        }
                    case let .needsAuthentication(endpoint, quickConnectEnabled):
                        withAnimation(.snappy) {
                            pendingAuth = (endpoint, .signIn(quickConnectEnabled: quickConnectEnabled))
                        }
                }
            } catch {
                errorMessage = error.localizedDescription
            }
            isTesting = false
        }
    }
}
