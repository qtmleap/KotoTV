import KotoTVCore
import SwiftUI

/// Portrait iPhone companion deck shown beneath the docked 16:9 live video player.
/// Uses the same borderless list + underline network filter grammar as the TV tab.
struct LivePlayerPortraitDeckView: View {
    let channel: Channel
    let channels: [Channel]
    let onSelectChannel: (Channel) -> Void

    @State private var selectedType: ChannelType?

    private var availableTypes: [ChannelType] {
        ChannelType.allCases.filter { type in
            channels.contains { $0.type == type }
        }
    }

    private var filteredChannels: [Channel] {
        guard let selectedType else { return channels }
        return channels.filter { $0.type == selectedType }
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            VStack(spacing: 0) {
                broadcastSummary(now: context.date)

                Divider()
                    .overlay(KotoTheme.hairline)

                KotoNetworkFilterBar(
                    availableTypes: availableTypes,
                    selectedType: $selectedType,
                )
                .padding(.horizontal, KotoTheme.Metrics.gutter)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(KotoTheme.hairline).frame(height: 1)
                }

                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(filteredChannels.enumerated()), id: \.element.id) { index, item in
                            channelRow(item, now: context.date)
                            if index < filteredChannels.count - 1 {
                                Divider()
                                    .overlay(KotoTheme.hairline)
                                    .padding(.leading, 68)
                            }
                        }
                    }
                    .padding(.bottom, 24)
                }
            }
            .background(KotoTheme.canvas)
        }
    }

    private func broadcastSummary(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                LiveDotBadge()
                Text(channel.displayChannelNumber)
                    .font(.footnote.weight(.bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .fixedSize()
                Text(channel.name)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(KotoTheme.textSecondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let current = channel.currentProgram {
                    KotoRemainingTimeLabel(minutes: current.remainingMinutes(at: now))
                }
            }

            Text(channel.currentProgram?.title ?? channel.name)
                .font(.headline.weight(.bold))
                .foregroundStyle(.white)
                .lineLimit(2)

            if let current = channel.currentProgram {
                KotoProgressBar(progress: current.progress(at: now), height: 3)

                if let next = channel.nextProgram {
                    Text("次: \(KotoTVFormatters.shortTime(next.startAt)) \(next.title)")
                        .font(.footnote)
                        .foregroundStyle(KotoTheme.textSecondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, KotoTheme.Metrics.gutter)
        .padding(.vertical, 12)
        .background(KotoTheme.surface)
    }

    private func channelRow(_ item: Channel, now: Date) -> some View {
        let isCurrent = item.id == channel.id
        return Button {
            if !isCurrent {
                onSelectChannel(item)
            }
        } label: {
            HStack(spacing: 12) {
                KotoChannelNumberBadge(channel: item, size: .compact, isDimmed: !isCurrent)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(item.name)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(isCurrent ? .white : KotoTheme.textSecondary)
                            .lineLimit(1)
                        if isCurrent {
                            StateBadge(label: String(localized: "視聴中"), systemImage: "play.fill")
                        }
                        Spacer(minLength: 4)
                        if let program = item.currentProgram {
                            KotoRemainingTimeLabel(minutes: program.remainingMinutes(at: now))
                        }
                    }

                    Text(item.currentProgram?.title ?? String(localized: "番組情報なし"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, KotoTheme.Metrics.gutter)
            .padding(.vertical, 11)
            .background(isCurrent ? KotoTheme.signalBlue.opacity(0.14) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
