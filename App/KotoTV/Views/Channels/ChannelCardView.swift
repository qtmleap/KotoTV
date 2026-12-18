import KotoTVCore
import SwiftUI

/// Borderless high-density channel row separated by hairline dividers (no Box-in-Box).
/// Uses a strict 2-tier typographic scale: `.body` title + `.footnote` metadata.
struct CompactChannelRowView: View {
    let channel: Channel
    var now: Date = .now

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            KotoChannelNumberBadge(channel: channel, size: .standard)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(channel.name)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(KotoTheme.textSecondary)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    if let current = channel.currentProgram {
                        KotoRemainingTimeLabel(minutes: current.remainingMinutes(at: now))
                    }
                }

                Text(channel.currentProgram?.title ?? String(localized: "番組情報なし"))
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                if let current = channel.currentProgram {
                    KotoProgressBar(progress: current.progress(at: now), height: 2.5)
                }

                if let next = channel.nextProgram {
                    Text("次: \(KotoTVFormatters.shortTime(next.startAt)) \(next.title)")
                        .font(.footnote)
                        .foregroundStyle(KotoTheme.textTertiary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}

/// Compact quick-resume item for recently watched channels (>= 44pt tap target).
struct RecentChannelChipView: View {
    let channel: Channel

    var body: some View {
        HStack(spacing: 8) {
            KotoChannelNumberBadge(channel: channel, size: .compact)

            VStack(alignment: .leading, spacing: 2) {
                Text(channel.name)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(channel.currentProgram?.title ?? "")
                    .font(.footnote)
                    .foregroundStyle(KotoTheme.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: 148, alignment: .leading)
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 48)
        .background(KotoTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Live channel card for grid mode using consistent station-type backdrop & canonical number badge.
struct ChannelCardView: View {
    let channel: Channel
    var now: Date = .now
    var compact: Bool = false

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            KotoStationBackdrop(type: channel.type)

            VStack(alignment: .leading, spacing: compact ? 6 : 8) {
                HStack(spacing: 6) {
                    KotoChannelNumberBadge(channel: channel, size: .compact)

                    Text(channel.name)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)

                    Spacer(minLength: 0)
                }

                Spacer(minLength: 4)

                Text(channel.currentProgram?.title ?? String(localized: "番組情報なし"))
                    .font(compact ? .subheadline.weight(.bold) : .headline.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: !compact)

                if let current = channel.currentProgram {
                    KotoProgressBar(progress: current.progress(at: now), height: 3)

                    HStack(spacing: 4) {
                        Text(KotoTVFormatters.shortTime(current.startAt))
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(KotoTheme.textSecondary)
                            .lineLimit(1)
                        Spacer(minLength: 2)
                        KotoRemainingTimeLabel(minutes: current.remainingMinutes(at: now))
                    }
                }

                if !compact, let next = channel.nextProgram {
                    Text("次: \(KotoTVFormatters.shortTime(next.startAt)) \(next.title)")
                        .font(.caption)
                        .foregroundStyle(KotoTheme.textTertiary)
                        .lineLimit(1)
                }
            }
            .padding(compact ? 11 : 14)
        }
        .aspectRatio(compact ? 16 / 12 : 16 / 9.4, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(KotoTheme.hairline, lineWidth: 1),
        )
    }
}
