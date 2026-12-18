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
            playerLayout(portrait: portraitPhone, width: proxy.size.width)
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
            viewModel.setDiagnosticsEnabled(showDiagnostics)
            viewModel.start()
            scheduleAutoHide()
        }
        .onChange(of: showDiagnostics) { _, enabled in
            viewModel.setDiagnosticsEnabled(enabled)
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

    /// Single view tree for both layouts: the `NativeVideoPlayerView` keeps its structural identity when the
    /// device rotates or fullscreen toggles, so `AVPlayerViewController` (and PiP) is never re-created.
    private func playerLayout(portrait: Bool, width: CGFloat) -> some View {
        VStack(spacing: 0) {
            videoStage(portrait: portrait)
                .frame(maxWidth: .infinity, maxHeight: portrait ? width * 9 / 16 : .infinity)

            if portrait {
                LivePlayerPortraitDeckView(
                    channel: liveChannel,
                    channels: appState.channels,
                    onSelectChannel: selectChannel,
                )
            }
        }
        .background(Color.black.ignoresSafeArea())
    }

    private func videoStage(portrait: Bool) -> some View {
        ZStack {
            Color.black.ignoresSafeArea(edges: portrait ? [] : .all)

            NativeVideoPlayerView(
                player: viewModel.player,
                showsPlaybackControls: false,
            )
            .ignoresSafeArea(edges: portrait ? [] : .all)
            #if !os(tvOS)
            .contentShape(Rectangle())
            .onTapGesture { toggleControls() }
            #endif

            if viewModel.showsLoading {
                loadingOverlay
            }

            if case let .failed(message) = viewModel.state {
                errorOverlay(message)
            }

            // Controls stay in the tree and are faded, so AirPlay picker / Menus are not re-created per toggle.
            controlsOverlay(portrait: portrait)
                .opacity(showControls ? 1 : 0)
                .allowsHitTesting(showControls)
                .accessibilityHidden(!showControls)

            if showDiagnostics {
                LiveDiagnosticsOverlay(viewModel: viewModel, isPortrait: portrait, showControls: showControls)
            }

            if showZappingDrawer, !portrait {
                zappingDrawerBackdrop
            }
        }
    }

    @ViewBuilder
    private func controlsOverlay(portrait: Bool) -> some View {
        if portrait {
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
        } else {
            LivePlayerControlsOverlay(
                channel: liveChannel,
                codec: viewModel.codec,
                quality: viewModel.quality,
                isPaused: viewModel.isPaused,
                isMuted: viewModel.isMuted,
                showDiagnostics: showDiagnostics,
                onClose: closePlayer,
                onExitFullscreen: (isForcedFullscreen || isPhoneDevice) ? { exitFullscreen() } : nil,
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
            withAnimation(.easeInOut(duration: 0.25)) { showControls = false }
        }
    }

    func closePlayer() {
        viewModel.stopAndRelease()
        appState.activeLiveChannel = nil
        dismiss()
    }
}
