import KotoTVCore
import SwiftUI

/// Slide-over glass zapping panel for seamless channel switching during live playback.
struct ZappingOverlayView: View {
    let channels: [Channel]
    let currentChannel: Channel
    var isSheet: Bool = false
    let onSelect: (Channel) -> Void
    let onClose: () -> Void

    @State private var selectedType: ChannelType?

    private var availableTypes: [ChannelType] {
        ChannelType.allCases.filter { type in
            channels.contains { $0.type == type }
        }
    }

    private var filtered: [Channel] {
        guard let selectedType else { return channels }
        return channels.filter { $0.type == selectedType }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("チャンネル切替")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                    Text("\(filtered.count) 局放送中")
                        .font(.caption)
                        .foregroundStyle(KotoTheme.textTertiary)
                }
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(.white.opacity(0.14), in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("閉じる")
            }

            KotoNetworkFilterBar(availableTypes: availableTypes, selectedType: $selectedType)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(KotoTheme.hairline).frame(height: 1)
                }

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(filtered.enumerated()), id: \.element.id) { index, channel in
                        let isCurrent = channel.id == currentChannel.id
                        Button {
                            onSelect(channel)
                        } label: {
                            HStack(spacing: 12) {
                                KotoChannelNumberBadge(channel: channel, size: .compact, isDimmed: !isCurrent)

                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Text(channel.name)
                                            .font(.footnote.weight(.medium))
                                            .foregroundStyle(isCurrent ? .white : KotoTheme.textSecondary)
                                            .lineLimit(1)
                                        if isCurrent {
                                            StateBadge(label: String(localized: "視聴中"), systemImage: "play.fill")
                                        }
                                        Spacer(minLength: 4)
                                        if let program = channel.currentProgram {
                                            KotoRemainingTimeLabel(minutes: program.remainingMinutes())
                                        }
                                    }

                                    Text(channel.currentProgram?.title ?? String(localized: "番組情報なし"))
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)

                                    if let program = channel.currentProgram {
                                        KotoProgressBar(
                                            progress: program.progress(),
                                            tint: isCurrent ? KotoTheme.liveCrimson : .white.opacity(0.55),
                                            height: 2.5,
                                        )
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 10)
                            .padding(.horizontal, 8)
                            .background(
                                isCurrent ? KotoTheme.signalBlue.opacity(0.14) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous),
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if index < filtered.count - 1 {
                            Divider()
                                .overlay(KotoTheme.hairline)
                                .padding(.leading, 60)
                        }
                    }
                }
            }
        }
        .padding(KotoTheme.Metrics.gutter)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            if !isSheet {
                ZStack {
                    Rectangle().fill(.ultraThinMaterial)
                    Color.black.opacity(0.55)
                }
                .ignoresSafeArea()
            }
        }
        .overlay(alignment: .leading) {
            if !isSheet {
                Rectangle()
                    .fill(KotoTheme.hairline)
                    .frame(width: 1)
            }
        }
    }
}
