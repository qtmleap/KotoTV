import KotoTVCore
import SwiftUI

#if !os(tvOS)
/// Seek bar + elapsed/total labels.
///
/// This is the only view that reads `viewModel.currentTimeSec`, so the 0.5s playback-time
/// updates never invalidate `RecordingPlayerView.body` (menus, `ViewThatFits`, video layer).
/// While dragging only the local `dragTimeSec` changes; a single `seek(to:)` is issued on release.
struct RecordingScrubberView: View {
    let viewModel: RecordingPlayerViewModel

    @State private var dragTimeSec: Double = 0
    @State private var isDragging = false

    var body: some View {
        let duration = viewModel.durationSec
        if duration > 0 {
            let shownTime = isDragging ? dragTimeSec : viewModel.currentTimeSec
            VStack(spacing: 6) {
                Slider(
                    value: Binding(
                        get: { shownTime },
                        set: { dragTimeSec = $0 },
                    ),
                    in: 0 ... max(duration, 1),
                    onEditingChanged: handleEditingChanged,
                )
                .tint(.white)

                HStack {
                    Text(KotoTVFormatters.durationLabel(seconds: shownTime))
                    Spacer()
                    Text(KotoTVFormatters.durationLabel(seconds: duration))
                }
                .font(.caption2.monospacedDigit())
                .foregroundStyle(KotoTheme.textSecondary)
            }
        }
    }

    private func handleEditingChanged(_ editing: Bool) {
        if editing {
            dragTimeSec = viewModel.currentTimeSec
            isDragging = true
            viewModel.isScrubbing = true
        } else {
            viewModel.seek(to: dragTimeSec)
            isDragging = false
            viewModel.isScrubbing = false
        }
    }
}
#endif
