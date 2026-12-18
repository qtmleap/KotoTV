import AVKit
import KotoTVCore
import SwiftUI

struct RecordingPlayerView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var viewModel: RecordingPlayerViewModel
    @State private var showControls = true
    @State private var hideTask: Task<Void, Never>?

    private let rates: [Float] = [0.75, 1.0, 1.25, 1.5, 2.0]

    init(recording: Recording, client: any KotoTVClientProtocol) {
        _viewModel = State(initialValue: RecordingPlayerViewModel(recording: recording, client: client))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            NativeVideoPlayerView(
                player: viewModel.player,
                showsPlaybackControls: useSystemControls,
            )
            .ignoresSafeArea()
            #if !os(tvOS)
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showControls.toggle()
                }
                if showControls { scheduleAutoHide() }
            }
            #endif

            if case .starting = viewModel.state {
                VStack(spacing: 12) {
                    ProgressView().controlSize(.large).tint(.white)
                    Text("録画ストリームを準備中…")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.white.opacity(0.85))
                }
            }

            if case let .failed(message) = viewModel.state {
                VStack(spacing: 14) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.largeTitle)
                        .foregroundStyle(KotoTheme.warnAmber)
                    Text("録画を再生できませんでした")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(KotoTheme.textSecondary)
                        .multilineTextAlignment(.center)
                    HStack(spacing: 12) {
                        Button("再試行") { viewModel.start() }
                            .buttonStyle(GlassPillButtonStyle(prominent: true))
                        Button("閉じる") { closePlayer() }
                            .buttonStyle(GlassPillButtonStyle(prominent: false))
                    }
                }
                .padding(26)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }

            #if !os(tvOS)
            if showControls {
                customVODControls
                    .transition(.opacity)
            }
            #endif
        }
        .playerInteractiveDismiss(allowVerticalPullDown: true, onDismiss: closePlayer)
        #if os(iOS)
        .persistentSystemOverlays(!showControls ? .hidden : .automatic)
        #endif
        #if os(macOS)
        .frame(minWidth: 820, minHeight: 500)
        #endif
        .onAppear {
            viewModel.start()
            scheduleAutoHide()
        }
        .onDisappear {
            hideTask?.cancel()
            viewModel.stopAndRelease()
        }
    }

    private var useSystemControls: Bool {
        #if os(tvOS)
        true
        #else
        false
        #endif
    }

    private func rateLabel(_ rate: Float) -> String {
        switch rate {
            case 0.75: "0.75x"
            case 1.0: "1x"
            case 1.25: "1.25x"
            case 1.5: "1.5x"
            case 2.0: "2x"
            default: String(format: "%.2fx", rate)
        }
    }

    #if !os(tvOS)
    private var customVODControls: some View {
        VStack {
            ViewThatFits(in: .horizontal) {
                wideTopBar
                compactTopBar
            }
            .padding(.horizontal, KotoTheme.Metrics.gutter)
            .padding(.top, 12)
            .padding(.bottom, 24)
            .background(
                LinearGradient(colors: [Color.black.opacity(0.82), .clear], startPoint: .top, endPoint: .bottom),
            )

            Spacer()

            bottomControls
        }
    }

    private var wideTopBar: some View {
        HStack(spacing: 12) {
            closeButton
            titleInfo.layoutPriority(1)
            Spacer(minLength: 12)
            topTrailingActions
        }
    }

    private var compactTopBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                closeButton
                Spacer(minLength: 8)
                topTrailingActions
            }
            titleInfo
        }
    }

    private var closeButton: some View {
        Button {
            closePlayer()
        } label: {
            Image(systemName: "chevron.down")
                .font(.body.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("閉じる")
    }

    private var titleInfo: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(viewModel.recording.title)
                .font(.headline.weight(.bold))
                .foregroundStyle(.white)
                .lineLimit(1)
            Text(KotoTVFormatters.shortDateAndTime(viewModel.recording.startedAt))
                .font(.caption)
                .foregroundStyle(KotoTheme.textSecondary)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private var topTrailingActions: some View {
        #if os(iOS)
        AirPlayRoutePickerButton()
            .frame(width: 44, height: 44)
            .background(.ultraThinMaterial, in: Circle())
            .accessibilityLabel("AirPlay")
        #endif

        Menu {
            ForEach(rates, id: \.self) { rate in
                Button {
                    viewModel.setRate(rate)
                } label: {
                    let label = rateLabel(rate)
                    if viewModel.playbackRate == rate {
                        Label(label, systemImage: "checkmark")
                    } else {
                        Text(label)
                    }
                }
            }
        } label: {
            Text(rateLabel(viewModel.playbackRate))
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .frame(height: 44)
                .background(.ultraThinMaterial, in: Capsule())
                .fixedSize()
        }
    }

    private var bottomControls: some View {
        VStack(spacing: 14) {
            if viewModel.durationSec > 0 {
                VStack(spacing: 6) {
                    Slider(
                        value: Binding(
                            get: { viewModel.currentTimeSec },
                            set: { viewModel.seek(to: $0) },
                        ),
                        in: 0 ... max(viewModel.durationSec, 1),
                    )
                    .tint(.white)

                    HStack {
                        Text(KotoTVFormatters.durationLabel(seconds: viewModel.currentTimeSec))
                        Spacer()
                        Text(KotoTVFormatters.durationLabel(seconds: viewModel.durationSec))
                    }
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(KotoTheme.textSecondary)
                }
            }

            HStack(spacing: 16) {
                #if os(iOS)
                Color.clear.frame(width: 44, height: 44)
                #endif

                Spacer(minLength: 4)

                Button {
                    viewModel.seek(by: -10)
                    scheduleAutoHide()
                } label: {
                    Image(systemName: "gobackward.10")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("10秒戻る")

                Button {
                    viewModel.togglePlayPause()
                    scheduleAutoHide()
                } label: {
                    Image(systemName: viewModel.isPaused ? "play.fill" : "pause.fill")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.black)
                        .frame(width: 54, height: 54)
                        .background(Color.white, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(viewModel.isPaused ? String(localized: "再生") : String(localized: "一時停止"))

                Button {
                    viewModel.seek(by: 30)
                    scheduleAutoHide()
                } label: {
                    Image(systemName: "goforward.30")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("30秒進む")

                Spacer(minLength: 4)
            }
        }
        .padding(.horizontal, KotoTheme.Metrics.gutter)
        .padding(.top, 24)
        .padding(.bottom, 24)
        .background(
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0),
                    .init(color: Color.black.opacity(0.72), location: 0.35),
                    .init(color: Color.black.opacity(0.92), location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom,
            ),
        )
    }
    #endif

    private func scheduleAutoHide() {
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled, !viewModel.isPaused else { return }
            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.2)) { showControls = false }
            }
        }
    }

    private func closePlayer() {
        viewModel.stopAndRelease()
        appState.activeRecording = nil
        dismiss()
    }
}
