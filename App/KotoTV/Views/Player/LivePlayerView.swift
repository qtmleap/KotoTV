import AVKit
import KotoTVCore
import SwiftUI
#if os(iOS)
import UIKit
#endif

struct LivePlayerView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    @State private var viewModel: LivePlayerViewModel
    @State private var showControls = true
    @State private var showZappingDrawer = false
    @State private var showDiagnostics: Bool
    @State private var isForcedFullscreen = false
    @State private var hideControlsTask: Task<Void, Never>?

    init(
        channel: Channel,
        client: any KotoTVClientProtocol,
        settings: AppSettings,
    ) {
        _viewModel = State(
            initialValue: LivePlayerViewModel(
                channel: channel,
                client: client,
                codec: settings.preferredCodec,
                quality: settings.preferredQuality,
            ),
        )
        _showDiagnostics = State(initialValue: settings.showDiagnosticsOverlay)
    }

    var body: some View {
        GeometryReader { proxy in
            let portraitPhone = isPortraitCompact(proxy.size) && !isForcedFullscreen
            Group {
                if portraitPhone {
                    portraitPhoneLayout
                } else {
                    theaterLayout(canExitFullscreen: isForcedFullscreen || isPhoneDevice)
                }
            }
            #if os(iOS)
            .statusBarHidden(!portraitPhone && !showControls)
            .persistentSystemOverlays(!portraitPhone && !showControls ? .hidden : .automatic)
            #endif
        }
        .playerInteractiveDismiss(
            allowVerticalPullDown: !showZappingDrawer,
            isEnabled: !showZappingDrawer,
            onDismiss: closePlayer,
        )
        #if os(macOS)
        .frame(minWidth: 820, minHeight: 500)
        #endif
        .onAppear {
            viewModel.start()
            scheduleAutoHide()
        }
        .onDisappear {
            hideControlsTask?.cancel()
            viewModel.stopAndRelease()
        }
        #if os(macOS) || os(iOS)
        .onKeyPress(.upArrow) {
            zap(offset: -1)
            return .handled
        }
        .onKeyPress(.downArrow) {
            zap(offset: 1)
            return .handled
        }
        .onKeyPress(.space) {
            viewModel.togglePlayPause()
            revealControlsTemporarily()
            return .handled
        }
        #endif
    }

    private var liveChannel: Channel {
        appState.channel(for: viewModel.currentChannel.id) ?? viewModel.currentChannel
    }

    private func isPortraitCompact(_ size: CGSize) -> Bool {
        #if os(iOS)
        horizontalSizeClass == .compact && size.height > size.width
        #else
        false
        #endif
    }

    private var isPhoneDevice: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .phone
        #else
        false
        #endif
    }

    private var portraitPhoneLayout: some View {
        VStack(spacing: 0) {
            ZStack {
                Color.black

                NativeVideoPlayerView(
                    player: viewModel.player,
                    showsPlaybackControls: false,
                )
                .contentShape(Rectangle())
                .onTapGesture { toggleControls() }

                if case .starting = viewModel.state {
                    loadingOverlay
                }

                if case let .failed(message) = viewModel.state {
                    errorOverlay(message)
                }

                if showControls {
                    LivePlayerPortraitStageOverlay(
                        codec: viewModel.codec,
                        quality: viewModel.quality,
                        isPaused: viewModel.isPaused,
                        isMuted: viewModel.isMuted,
                        showDiagnostics: showDiagnostics,
                        onClose: closePlayer,
                        onEnterFullscreen: enterFullscreen,
                        onSelectQuality: selectQuality,
                        onSelectCodec: selectCodec,
                        onToggleDiagnostics: toggleDiagnostics,
                        onTogglePlayPause: togglePlayPause,
                        onToggleMute: toggleMute,
                    )
                    .transition(.opacity.animation(.easeInOut(duration: 0.2)))
                }

                if showDiagnostics, let info = viewModel.streamInfo {
                    VStack {
                        Spacer()
                        HStack {
                            StreamDiagnosticsBadge(info: info)
                            Spacer()
                        }
                        .padding(10)
                    }
                    .allowsHitTesting(false)
                }
            }
            .aspectRatio(16 / 9, contentMode: .fit)

            LivePlayerPortraitDeckView(
                channel: liveChannel,
                channels: appState.channels,
                onSelectChannel: selectChannel,
            )
        }
        .background(Color.black.ignoresSafeArea())
    }

    private func theaterLayout(canExitFullscreen: Bool) -> some View {
        ZStack {
            Color.black.ignoresSafeArea()

            NativeVideoPlayerView(
                player: viewModel.player,
                showsPlaybackControls: false,
            )
            .ignoresSafeArea()
            #if !os(tvOS)
            .contentShape(Rectangle())
            .onTapGesture { toggleControls() }
            #endif

            if case .starting = viewModel.state {
                loadingOverlay
            }

            if case let .failed(message) = viewModel.state {
                errorOverlay(message)
            }

            if showControls {
                LivePlayerControlsOverlay(
                    channel: liveChannel,
                    codec: viewModel.codec,
                    quality: viewModel.quality,
                    isPaused: viewModel.isPaused,
                    isMuted: viewModel.isMuted,
                    showDiagnostics: showDiagnostics,
                    onClose: closePlayer,
                    onExitFullscreen: canExitFullscreen ? { exitFullscreen() } : nil,
                    onSelectQuality: selectQuality,
                    onSelectCodec: selectCodec,
                    onToggleDiagnostics: toggleDiagnostics,
                    onToggleZapping: {
                        withAnimation(.snappy) { showZappingDrawer.toggle() }
                    },
                    onZap: zap(offset:),
                    onTogglePlayPause: togglePlayPause,
                    onToggleMute: toggleMute,
                )
                .transition(.opacity.animation(.easeInOut(duration: 0.22)))
            }

            if showDiagnostics, let info = viewModel.streamInfo {
                VStack {
                    HStack {
                        StreamDiagnosticsBadge(info: info)
                        Spacer()
                    }
                    .padding(.top, showControls ? 86 : 20)
                    .padding(.horizontal, KotoTheme.Metrics.gutter)
                    Spacer()
                }
                .allowsHitTesting(false)
            }

            if showZappingDrawer {
                zappingDrawerBackdrop
            }
        }
    }

    private var zappingDrawerBackdrop: some View {
        GeometryReader { proxy in
            HStack(spacing: 0) {
                Color.black.opacity(0.35)
                    .ignoresSafeArea()
                    #if !os(tvOS)
                    .onTapGesture {
                        withAnimation(.snappy) { showZappingDrawer = false }
                    }
                    #endif

                ZappingOverlayView(
                    channels: appState.channels,
                    currentChannel: viewModel.currentChannel,
                    onSelect: { channel in
                        selectChannel(channel)
                        withAnimation(.snappy) { showZappingDrawer = false }
                    },
                    onClose: {
                        withAnimation(.snappy) { showZappingDrawer = false }
                    },
                )
                .frame(width: min(360, proxy.size.width * 0.86))
            }
        }
        .transition(.move(edge: .trailing).combined(with: .opacity))
    }

    private var loadingOverlay: some View {
        ProgressView()
            .controlSize(.large)
            .tint(.white)
    }

    private func errorOverlay(_ message: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.title)
                .foregroundStyle(KotoTheme.warnAmber)
            Text("映像を再生できませんでした")
                .font(.headline)
                .foregroundStyle(.white)
            Text(message)
                .font(.caption)
                .foregroundStyle(KotoTheme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
            HStack(spacing: 12) {
                Button("再試行") { viewModel.start() }
                    .buttonStyle(GlassPillButtonStyle(prominent: true))
                Button("閉じる") { closePlayer() }
                    .buttonStyle(GlassPillButtonStyle(prominent: false))
            }
        }
        .padding(22)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

// MARK: - Actions

private extension LivePlayerView {
    func selectQuality(_ quality: StreamQuality) {
        appState.settings.preferredQuality = quality
        viewModel.updateStreamProfile(codec: viewModel.codec, quality: quality)
    }

    func selectCodec(_ codec: StreamCodec) {
        appState.settings.preferredCodec = codec
        viewModel.updateStreamProfile(codec: codec, quality: viewModel.quality)
    }

    func toggleDiagnostics() {
        showDiagnostics.toggle()
        scheduleAutoHide()
    }

    func enterFullscreen() {
        withAnimation(.easeInOut(duration: 0.2)) {
            isForcedFullscreen = true
        }
        revealControlsTemporarily()
    }

    func exitFullscreen() {
        withAnimation(.easeInOut(duration: 0.2)) {
            isForcedFullscreen = false
        }
        revealControlsTemporarily()
    }

    func togglePlayPause() {
        viewModel.togglePlayPause()
        scheduleAutoHide()
    }

    func toggleMute() {
        viewModel.toggleMute()
        scheduleAutoHide()
    }

    func selectChannel(_ channel: Channel) {
        appState.settings.recordRecentChannel(channel.id)
        viewModel.switchChannel(channel)
        scheduleAutoHide()
    }

    func zap(offset: Int) {
        let list = appState.channels
        guard let index = list.firstIndex(where: { $0.id == viewModel.currentChannel.id }),
              !list.isEmpty
        else { return }
        let nextChannel = list[(index + offset + list.count) % list.count]
        selectChannel(nextChannel)
        revealControlsTemporarily()
    }

    func toggleControls() {
        withAnimation(.easeInOut(duration: 0.2)) { showControls.toggle() }
        if showControls { scheduleAutoHide() }
    }

    func revealControlsTemporarily() {
        withAnimation(.easeInOut(duration: 0.2)) { showControls = true }
        scheduleAutoHide()
    }

    func scheduleAutoHide() {
        hideControlsTask?.cancel()
        hideControlsTask = Task {
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled, !showZappingDrawer, !viewModel.isPaused else { return }
            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.25)) { showControls = false }
            }
        }
    }

    func closePlayer() {
        viewModel.stopAndRelease()
        appState.activeLiveChannel = nil
        dismiss()
    }
}
