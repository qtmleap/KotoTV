import AVKit
import KotoTVCore
import SwiftUI

/// Cinematic top/bottom HUD controls for theater/fullscreen `LivePlayerView`.
/// Keeps technical stream settings (quality, codec, diagnostics) inside the overflow menu.
struct LivePlayerControlsOverlay: View {
    let channel: Channel
    let codec: StreamCodec
    let quality: StreamQuality
    let isPaused: Bool
    let isMuted: Bool
    let showDiagnostics: Bool
    let onClose: () -> Void
    let onExitFullscreen: (() -> Void)?
    let onSelectQuality: (StreamQuality) -> Void
    let onSelectCodec: (StreamCodec) -> Void
    let onToggleDiagnostics: () -> Void
    let onToggleZapping: () -> Void
    let onZap: (Int) -> Void
    let onTogglePlayPause: () -> Void
    let onToggleMute: () -> Void

    var body: some View {
        VStack {
            topBar
            Spacer()
            bottomBar
        }
    }

    private var topBar: some View {
        ViewThatFits(in: .horizontal) {
            wideTopBar
            compactTopBar
        }
        .padding(.horizontal, KotoTheme.Metrics.gutter)
        .padding(.top, 12)
        .padding(.bottom, 24)
        .background(
            LinearGradient(
                colors: [Color.black.opacity(0.84), Color.black.opacity(0.38), .clear],
                startPoint: .top,
                endPoint: .bottom,
            ),
        )
    }

    private var wideTopBar: some View {
        HStack(spacing: 12) {
            closeButton
            channelInfo
                .layoutPriority(1)
            Spacer(minLength: 12)
            #if os(iOS)
            airPlayButton
            #endif
            overflowMenu
            zappingButton(compact: false)
        }
    }

    private var compactTopBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                closeButton
                Spacer(minLength: 8)
                #if os(iOS)
                airPlayButton
                #endif
                overflowMenu
                zappingButton(compact: true)
            }
            channelInfo
        }
    }

    private var closeButton: some View {
        Button(action: onClose) {
            Image(systemName: "chevron.down")
                .font(.body.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("閉じる")
    }

    private var channelInfo: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                LiveDotBadge()
                Text("\(channel.type.shortLabel) \(channel.displayChannelNumber)")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.88))
                    .lineLimit(1)
                    .fixedSize()
                Text(channel.name)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(KotoTheme.textSecondary)
                    .lineLimit(1)
            }

            Text(channel.currentProgram?.title ?? channel.name)
                .font(.headline.weight(.bold))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
    }

    #if os(iOS)
    private var airPlayButton: some View {
        AirPlayRoutePickerButton()
            .frame(width: 44, height: 44)
            .background(.ultraThinMaterial, in: Circle())
            .accessibilityLabel("AirPlay")
    }
    #endif

    private func zappingButton(compact: Bool) -> some View {
        Button(action: onToggleZapping) {
            Group {
                if compact {
                    Image(systemName: "list.bullet.rectangle.portrait")
                        .font(.body.weight(.semibold))
                        .frame(width: 44, height: 44)
                        .background(.ultraThinMaterial, in: Circle())
                } else {
                    HStack(spacing: 6) {
                        Image(systemName: "list.bullet.rectangle.portrait")
                        Text("選局")
                            .font(.caption.weight(.bold))
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(.ultraThinMaterial, in: Capsule())
                    .fixedSize()
                }
            }
            .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("選局")
    }

    private var bottomBar: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let current = channel.currentProgram {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 12) {
                        Text(KotoTVFormatters.timeRange(start: current.startAt, end: current.endAt))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(KotoTheme.textSecondary)
                            .fixedSize()
                        Spacer()
                        if let next = channel.nextProgram {
                            Text("次: \(KotoTVFormatters.shortTime(next.startAt)) \(next.title)")
                                .font(.caption)
                                .foregroundStyle(KotoTheme.textSecondary)
                                .lineLimit(1)
                        }
                    }

                    KotoProgressBar(progress: current.progress(), height: 4)
                }
            }

            HStack(spacing: 12) {
                Button { onZap(-1) } label: {
                    Text("CH−")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 44)
                        .background(.ultraThinMaterial, in: Capsule())
                        .fixedSize()
                }
                .buttonStyle(.plain)
                .help("前のチャンネル")
                .accessibilityLabel("前のチャンネル")

                Button(action: onTogglePlayPause) {
                    Image(systemName: isPaused ? "play.fill" : "pause.fill")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.black)
                        .frame(width: 48, height: 48)
                        .background(Color.white, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isPaused ? String(localized: "再生") : String(localized: "一時停止"))

                Button { onZap(1) } label: {
                    Text("CH+")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 44)
                        .background(.ultraThinMaterial, in: Capsule())
                        .fixedSize()
                }
                .buttonStyle(.plain)
                .help("次のチャンネル")
                .accessibilityLabel("次のチャンネル")

                Spacer()

                Button(action: onToggleMute) {
                    Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isMuted ? String(localized: "ミュート解除") : String(localized: "ミュート"))

                if let onExitFullscreen {
                    Button(action: onExitFullscreen) {
                        Image(systemName: "arrow.down.right.and.arrow.up.left")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("全画面を終了")
                }
            }
        }
        .padding(.horizontal, KotoTheme.Metrics.gutter)
        .padding(.top, 28)
        .padding(.bottom, 22)
        .background(
            LinearGradient(
                colors: [.clear, Color.black.opacity(0.45), Color.black.opacity(0.88)],
                startPoint: .top,
                endPoint: .bottom,
            ),
        )
    }

    private var overflowMenu: some View {
        Menu {
            Section("画質 (\(quality.shortName))") {
                ForEach(StreamQuality.allCases) { item in
                    Button { onSelectQuality(item) } label: {
                        if quality == item {
                            Label(item.displayName, systemImage: "checkmark")
                        } else {
                            Text(item.displayName)
                        }
                    }
                }
            }

            Section("コーデック (\(codec.shortName))") {
                ForEach(StreamCodec.allCases) { item in
                    Button { onSelectCodec(item) } label: {
                        if codec == item {
                            Label(item.displayName, systemImage: "checkmark")
                        } else {
                            Text(item.displayName)
                        }
                    }
                }
            }

            Section {
                Button(action: onToggleDiagnostics) {
                    Label(
                        showDiagnostics
                            ? String(localized: "ストリーム情報を隠す")
                            : String(localized: "ストリーム情報を表示"),
                        systemImage: "waveform.path.ecg",
                    )
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.body.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: Circle())
        }
        .accessibilityLabel("詳細設定")
    }
}

#if os(iOS)
struct AirPlayRoutePickerButton: UIViewRepresentable {
    func makeUIView(context _: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.tintColor = .white
        picker.activeTintColor = UIColor(KotoTheme.signalBlue)
        picker.prioritizesVideoDevices = true
        return picker
    }

    func updateUIView(_: AVRoutePickerView, context _: Context) {}
}
#endif
