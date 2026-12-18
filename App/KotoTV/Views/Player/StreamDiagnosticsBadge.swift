import KotoTVCore
import SwiftUI

struct StreamDiagnosticsBadge: View {
    let info: StreamInfo

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(info.codec.shortName)
                    .font(.caption2.weight(.bold).monospaced())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(KotoTheme.signalBlue.opacity(0.28), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .foregroundStyle(KotoTheme.signalBlue)

                Text(info.resolution)
                    .font(.caption2.weight(.semibold).monospaced())
                    .foregroundStyle(.white)

                Text(info.hwAccel.displayName)
                    .font(.caption2.weight(.bold).monospaced())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(KotoTheme.okGreen.opacity(0.22), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .foregroundStyle(KotoTheme.okGreen)
            }

            HStack(spacing: 12) {
                metric("BITRATE", "\(info.bitrate) kbps")
                metric("FPS", String(format: "%.1f", info.fps))
                metric("BUF", String(format: "%.1fs", info.bufferSec))
                metric("VIEW", "\(info.viewerCount)")
                if info.droppedFrames > 0 {
                    metric("DROP", "\(info.droppedFrames)", tint: KotoTheme.warnAmber)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.black.opacity(0.68), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(KotoTheme.hairline, lineWidth: 1),
        )
    }

    private func metric(_ label: String, _ value: String, tint: Color = .white) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.caption2.weight(.bold).monospaced())
                .foregroundStyle(KotoTheme.textTertiary)
            Text(value)
                .font(.caption2.weight(.semibold).monospacedDigit())
                .foregroundStyle(tint)
        }
    }
}

/// Isolated reader of `viewModel.streamInfo` so 1Hz diagnostics updates only re-evaluate this view,
/// never `LivePlayerView.body` or the channel deck.
struct LiveDiagnosticsOverlay: View {
    let viewModel: LivePlayerViewModel
    let isPortrait: Bool
    let showControls: Bool

    var body: some View {
        if let info = viewModel.streamInfo {
            if isPortrait {
                VStack {
                    Spacer()
                    HStack {
                        StreamDiagnosticsBadge(info: info)
                        Spacer()
                    }
                    .padding(10)
                }
                .allowsHitTesting(false)
            } else {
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
        }
    }
}
