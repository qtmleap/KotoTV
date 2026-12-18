import KotoTVCore
import SwiftUI

/// Borderless high-density recording row for iPhone, aligned with `CompactChannelRowView`.
struct RecordingCompactRowView: View {
    let recording: Recording
    let channel: Channel?
    let thumbnailURL: URL?

    var body: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                RemoteThumbnailImage(url: thumbnailURL) {
                    KotoStationBackdrop(type: channel?.type ?? .gr)
                }

                LinearGradient(
                    colors: [.clear, Color.black.opacity(0.65)],
                    startPoint: .top,
                    endPoint: .bottom,
                )

                if recording.status == .recording {
                    LiveDotBadge(label: "REC")
                        .scaleEffect(0.85, anchor: .topLeading)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(6)
                }

                if let duration = recording.durationSec {
                    Text(KotoTVFormatters.localizedDurationLabel(seconds: duration))
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.black.opacity(0.75), in: Capsule())
                        .padding(5)
                }
            }
            .frame(width: 120, height: 68)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text(recording.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                HStack(spacing: 6) {
                    if let channel {
                        Text(channel.name)
                            .lineLimit(1)
                        Text("·")
                    }
                    Text(KotoTVFormatters.shortDateAndTime(recording.startedAt))
                        .monospacedDigit()
                }
                .font(.footnote)
                .foregroundStyle(KotoTheme.textSecondary)
                .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

/// 16:9 cinematic recording card for iPad, macOS, and tvOS grid layouts.
struct RecordingCardView: View {
    let recording: Recording
    let channel: Channel?
    let thumbnailURL: URL?

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            RemoteThumbnailImage(url: thumbnailURL) {
                KotoStationBackdrop(type: channel?.type ?? .gr)
            }

            LinearGradient(
                colors: [.clear, Color.black.opacity(0.35), Color.black.opacity(0.92)],
                startPoint: .top,
                endPoint: .bottom,
            )

            VStack {
                HStack {
                    if recording.status == .recording {
                        LiveDotBadge(label: "REC")
                    } else if recording.status == .failed {
                        Text("失敗")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(KotoTheme.warnAmber, in: Capsule())
                    }
                    Spacer()
                    if let duration = recording.durationSec {
                        Text(KotoTVFormatters.localizedDurationLabel(seconds: duration))
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(.black.opacity(0.65), in: Capsule())
                    }
                }
                .padding(12)
                Spacer()
            }

            VStack(alignment: .leading, spacing: 4) {
                if let channel {
                    Text(channel.name)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.75))
                }
                Text(recording.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                HStack(spacing: 8) {
                    Text(KotoTVFormatters.shortDateAndTime(recording.startedAt))
                    if let size = recording.sizeBytes {
                        Text("· \(KotoTVFormatters.byteCount(size))")
                    }
                }
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.white.opacity(0.72))
            }
            .padding(12)
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(KotoTheme.hairline, lineWidth: 1),
        )
    }
}

/// Borderless schedule row aligned with `RecordingCompactRowView`.
struct RecordingScheduleRowView: View {
    let schedule: RecordingSchedule
    let channel: Channel?
    var showDate = true
    let onRequestCancel: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    statusBadge(schedule.status)
                    if let channel {
                        Text("\(channel.type.shortLabel) · \(channel.name)")
                            .font(.footnote)
                            .foregroundStyle(KotoTheme.textSecondary)
                            .lineLimit(1)
                    }
                }

                Text(schedule.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)

                let timeLabel = KotoTVFormatters.timeRange(start: schedule.startAt, end: schedule.endAt)
                Text(showDate ? "\(KotoTVFormatters.shortDate(schedule.startAt)) \(timeLabel)" : timeLabel)
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(KotoTheme.textTertiary)

                if schedule.status == .recording {
                    TimelineView(.everyMinute) { context in
                        let total = max(1, schedule.endAt.timeIntervalSince(schedule.startAt))
                        let elapsed = max(0, min(total, context.date.timeIntervalSince(schedule.startAt)))
                        KotoProgressBar(progress: elapsed / total)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if schedule.status == .pending {
                Menu {
                    Button(role: .destructive, action: onRequestCancel) {
                        Label("予約を取り消す", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(KotoTheme.textSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("\(schedule.title)の操作")
            }
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }

    private func statusBadge(_ status: ScheduleStatus) -> some View {
        let color: Color = switch status {
            case .recording: KotoTheme.liveCrimson
            case .pending: KotoTheme.signalBlue
            case .completed: KotoTheme.okGreen
            case .failed: KotoTheme.warnAmber
            case .cancelled: KotoTheme.textTertiary
        }

        return Text(status.displayName)
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(color.opacity(0.88), in: Capsule())
            .fixedSize()
    }
}
