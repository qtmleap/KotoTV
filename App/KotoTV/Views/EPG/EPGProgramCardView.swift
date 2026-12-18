import KotoTVCore
import SwiftUI

struct EPGProgramCardView: View {
    let program: Program
    let isReserved: Bool
    /// Whether this card's channel is the one currently being watched. The "currently watching"
    /// outline is only drawn while the program is on air (evaluated per minute).
    var isOnWatchedChannel = false
    let onSelect: () -> Void

    var body: some View {
        let accent = program.genres.first.map(KotoTheme.genreAccent)
        let cardWidth = min(max(CGFloat(program.durationMinutes) * 3.8, 224), 320)

        Button(action: onSelect) {
            // Only the time-dependent state (LIVE / ended / progress) re-evaluates each minute.
            TimelineView(.everyMinute) { context in
                let now = context.date
                let isLive = program.isLive(at: now)
                let isEnded = program.endAt <= now
                let isCurrentlyWatching = isOnWatchedChannel && isLive

                cardContent(isLive: isLive, accent: accent, progress: isLive ? program.progress(at: now) : nil)
                    .padding(14)
                    .frame(width: cardWidth, height: 148, alignment: .topLeading)
                    .background(
                        isLive ? KotoTheme.elevatedSurface : KotoTheme.surface,
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous),
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(
                                isCurrentlyWatching ? KotoTheme.signalBlue.opacity(0.85) : KotoTheme.hairline,
                                lineWidth: isCurrentlyWatching ? 1.5 : 1,
                            ),
                    )
                    .opacity(isEnded ? 0.46 : 1.0)
            }
        }
        #if os(tvOS)
        .buttonStyle(.card)
        #else
        .buttonStyle(.plain)
        #endif
    }

    private func cardContent(isLive: Bool, accent: Color?, progress: Double?) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                if isLive {
                    LiveDotBadge()
                }

                Text(KotoTVFormatters.timeRange(start: program.startAt, end: program.endAt))
                    .font(.footnote.weight(.medium).monospacedDigit())
                    .foregroundStyle(KotoTheme.textSecondary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if isReserved {
                    Image(systemName: "record.circle.fill")
                        .font(.caption)
                        .foregroundStyle(KotoTheme.liveCrimson)
                }
            }

            Text(program.title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
                .multilineTextAlignment(.leading)

            if let desc = program.description, !desc.isEmpty {
                Text(desc)
                    .font(.caption)
                    .foregroundStyle(KotoTheme.textSecondary)
                    .lineLimit(isLive ? 1 : 2)
                    .multilineTextAlignment(.leading)
            }

            Spacer(minLength: 0)

            HStack(spacing: 6) {
                if let firstGenre = program.genres.first, let accent {
                    Circle()
                        .fill(accent)
                        .frame(width: 6, height: 6)
                    Text(firstGenre)
                        .font(.caption2)
                        .foregroundStyle(KotoTheme.textTertiary)
                        .lineLimit(1)
                }
                Spacer()
                Text("\(program.durationMinutes)分")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(KotoTheme.textTertiary)
            }

            if let progress {
                KotoProgressBar(progress: progress)
            }
        }
    }
}
