import KotoTVCore
import SwiftUI

/// Minimal floating HUD rendered over the 16:9 video stage in iPhone portrait mode.
/// Keeps technical stream settings (quality, codec, diagnostics) tucked inside the overflow menu.
struct LivePlayerPortraitStageOverlay: View {
    let codec: StreamCodec
    let quality: StreamQuality
    let isPaused: Bool
    let isMuted: Bool
    let showDiagnostics: Bool
    let onClose: () -> Void
    let onEnterFullscreen: () -> Void
    let onSelectQuality: (StreamQuality) -> Void
    let onSelectCodec: (StreamCodec) -> Void
    let onToggleDiagnostics: () -> Void
    let onTogglePlayPause: () -> Void
    let onToggleMute: () -> Void

    var body: some View {
        VStack {
            HStack(spacing: 8) {
                Button(action: onClose) {
                    Image(systemName: "chevron.down")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("閉じる")

                Spacer(minLength: 4)

                #if os(iOS)
                AirPlayRoutePickerButton()
                    .frame(width: 44, height: 44)
                    .background(.ultraThinMaterial, in: Circle())
                    .accessibilityLabel("AirPlay")
                #endif

                overflowMenu
            }

            Spacer()

            HStack(spacing: 10) {
                Button(action: onTogglePlayPause) {
                    Image(systemName: isPaused ? "play.fill" : "pause.fill")
                        .font(.body.weight(.bold))
                        .foregroundStyle(.black)
                        .frame(width: 44, height: 44)
                        .background(Color.white, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isPaused ? String(localized: "再生") : String(localized: "一時停止"))

                Spacer()

                Button(action: onToggleMute) {
                    Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isMuted ? String(localized: "ミュート解除") : String(localized: "ミュート"))

                Button(action: onEnterFullscreen) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("全画面表示")
            }
        }
        .padding(10)
        .background(
            LinearGradient(
                colors: [Color.black.opacity(0.65), .clear, Color.black.opacity(0.65)],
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
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: Circle())
        }
        .accessibilityLabel("詳細設定")
    }
}
