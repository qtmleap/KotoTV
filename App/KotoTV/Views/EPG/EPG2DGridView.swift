import KotoTVCore
import SwiftUI

/// Traditional Japanese 2D TV program guide (horizontal channels × vertical time axis)
/// with sticky channel headers and a sticky time axis.
struct EPG2DGridView: View {
    let channels: [Channel]
    let programsByChannel: [String: [Program]]
    let schedules: [RecordingSchedule]
    let windowStart: Date
    let windowEnd: Date
    let days: [EPGDayChoice]
    let availableTypes: [ChannelType]
    let horizontalPadding: CGFloat
    @Binding var dayOffset: Int
    @Binding var selectedType: ChannelType?
    let onSelectProgram: (Program) -> Void

    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    @State private var scrollOffset: CGPoint = .zero
    @State private var scrollPosition = ScrollPosition(edge: .top)

    private var isRegularWidth: Bool {
        #if os(iOS)
        horizontalSizeClass == .regular
        #else
        true
        #endif
    }

    private let timeAxisWidth: CGFloat = 34
    private let headerHeight: CGFloat = 46
    private var columnWidth: CGFloat {
        isRegularWidth ? KotoLayout.epg2DRegularColumnWidth : 108
    }

    private var pointsPerMinute: CGFloat {
        isRegularWidth ? KotoLayout.epg2DRegularPointsPerMinute : 2.1
    }

    private var gridStart: Date {
        let calendar = Calendar.current
        return calendar.dateInterval(of: .hour, for: windowStart)?.start ?? windowStart
    }

    private var totalHours: Int {
        let seconds = max(3_600, windowEnd.timeIntervalSince(gridStart))
        return max(4, min(24, Int(ceil(seconds / 3_600))))
    }

    private var totalGridHeight: CGFloat {
        CGFloat(totalHours) * 60 * pointsPerMinute
    }

    private var totalGridWidth: CGFloat {
        timeAxisWidth + columnWidth * CGFloat(channels.count)
    }

    private var nowOffsetY: CGFloat? {
        guard dayOffset == 0 else { return nil }
        let minutes = Date.now.timeIntervalSince(gridStart) / 60
        guard minutes >= 0, minutes <= Double(totalHours * 60) else { return nil }
        return CGFloat(minutes) * pointsPerMinute
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar

            ScrollView([.horizontal, .vertical], showsIndicators: true) {
                ZStack(alignment: .topLeading) {
                    // Program columns
                    HStack(alignment: .top, spacing: 0) {
                        ForEach(channels) { channel in
                            channelColumn(channel: channel)
                        }
                    }
                    .offset(x: timeAxisWidth, y: headerHeight)

                    // Current time line
                    if let nowY = nowOffsetY {
                        nowLine
                            .offset(y: headerHeight + nowY - 4)
                            .allowsHitTesting(false)
                            .zIndex(1)
                    }

                    // Sticky left time axis
                    timeAxisColumn
                        .offset(x: scrollOffset.x, y: headerHeight)
                        .zIndex(2)

                    // Sticky top channel header row
                    channelHeaderStrip
                        .offset(x: timeAxisWidth, y: scrollOffset.y)
                        .zIndex(3)

                    // Sticky top-left corner cell
                    KotoTheme.surface
                        .frame(width: timeAxisWidth, height: headerHeight)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(KotoTheme.hairline).frame(height: 1)
                        }
                        .overlay(alignment: .trailing) {
                            Rectangle().fill(KotoTheme.hairline).frame(width: 1)
                        }
                        .offset(x: scrollOffset.x, y: scrollOffset.y)
                        .zIndex(4)
                }
                .frame(width: totalGridWidth, height: headerHeight + totalGridHeight, alignment: .topLeading)
            }
            .scrollPosition($scrollPosition)
            .onScrollGeometryChange(for: CGPoint.self) { geometry in
                CGPoint(
                    x: max(0, geometry.contentOffset.x + geometry.contentInsets.leading),
                    y: max(0, geometry.contentOffset.y + geometry.contentInsets.top),
                )
            } action: { _, newOffset in
                scrollOffset = newOffset
            }
            .background(KotoTheme.canvas)
        }
    }

    private var topBar: some View {
        VStack(spacing: 0) {
            KotoNetworkFilterBar(availableTypes: availableTypes, selectedType: $selectedType)
                .padding(.horizontal, horizontalPadding)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(KotoTheme.hairline).frame(height: 1)
                }

            HStack(spacing: 12) {
                EPGDateMenuButton(days: days, dayOffset: $dayOffset)
                Spacer(minLength: 8)
                Button {
                    if dayOffset != 0 {
                        dayOffset = 0
                    }
                    scrollPosition.scrollTo(y: max(0, (nowOffsetY ?? 0) - 48))
                } label: {
                    Text("今へ移動")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(KotoTheme.signalBlue)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, horizontalPadding)
            .background(KotoTheme.surface.opacity(0.55))
            .overlay(alignment: .bottom) {
                Rectangle().fill(KotoTheme.hairline).frame(height: 1)
            }
        }
    }

    private var channelHeaderStrip: some View {
        HStack(spacing: 0) {
            ForEach(channels) { channel in
                VStack(spacing: 2) {
                    Text(channel.displayChannelNumber)
                        .font(.caption2.weight(.black).monospacedDigit())
                        .foregroundStyle(KotoTheme.badgeColor(for: channel.type))
                    Text(channel.name)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                .padding(.horizontal, 6)
                .frame(width: columnWidth, height: headerHeight)
                .background(KotoTheme.surface)
                .overlay(alignment: .leading) {
                    Rectangle().fill(KotoTheme.hairline).frame(width: 1)
                }
                .overlay(alignment: .bottom) {
                    Rectangle().fill(KotoTheme.hairline).frame(height: 1)
                }
            }
        }
    }

    private var nowLine: some View {
        HStack(spacing: 0) {
            Circle()
                .fill(KotoTheme.liveCrimson.opacity(0.85))
                .frame(width: 7, height: 7)
                .padding(.leading, timeAxisWidth - 3.5)
            Rectangle()
                .fill(KotoTheme.liveCrimson.opacity(0.72))
                .frame(height: 1)
        }
        .frame(width: totalGridWidth)
    }

    private var timeAxisColumn: some View {
        let calendar = Calendar.current
        return VStack(spacing: 0) {
            ForEach(0 ..< totalHours, id: \.self) { index in
                let date = calendar.date(byAdding: .hour, value: index, to: gridStart) ?? gridStart
                let hour = calendar.component(.hour, from: date)
                Text("\(hour)")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(KotoTheme.textSecondary)
                    .padding(.top, 4)
                    .frame(width: timeAxisWidth, height: 60 * pointsPerMinute, alignment: .top)
                    .background(KotoTheme.surface)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(KotoTheme.hairline.opacity(0.7)).frame(height: 1)
                    }
                    .overlay(alignment: .trailing) {
                        Rectangle().fill(KotoTheme.hairline).frame(width: 1)
                    }
            }
        }
    }

    private func channelColumn(channel: Channel) -> some View {
        let channelPrograms = (programsByChannel[channel.id] ?? []).sorted { $0.startAt < $1.startAt }
        return ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                ForEach(0 ..< totalHours, id: \.self) { _ in
                    Rectangle()
                        .fill(Color.clear)
                        .frame(width: columnWidth, height: 60 * pointsPerMinute)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(KotoTheme.hairline.opacity(0.45)).frame(height: 1)
                        }
                }
            }

            ForEach(channelPrograms) { program in
                if let layout = blockLayout(for: program) {
                    programCell(program: program, height: layout.height)
                        .offset(y: layout.offsetY)
                }
            }
        }
        .frame(width: columnWidth, height: totalGridHeight, alignment: .topLeading)
        .overlay(alignment: .leading) {
            Rectangle().fill(KotoTheme.hairline).frame(width: 1)
        }
        .clipped()
    }

    private func blockLayout(for program: Program) -> (offsetY: CGFloat, height: CGFloat)? {
        let startMinutes = program.startAt.timeIntervalSince(gridStart) / 60
        let endMinutes = program.endAt.timeIntervalSince(gridStart) / 60
        let clampedStart = max(0, startMinutes)
        let clampedEnd = min(Double(totalHours * 60), endMinutes)
        guard clampedEnd > clampedStart else { return nil }
        let offsetY = CGFloat(clampedStart) * pointsPerMinute
        let height = max(26, CGFloat(clampedEnd - clampedStart) * pointsPerMinute)
        return (offsetY, height)
    }

    private func programCell(program: Program, height: CGFloat) -> some View {
        let isLive = program.isLive()
        let isEnded = program.endAt <= .now
        let genreAccent = program.genres.first.map(KotoTheme.genreAccent)
        let edgeColor: Color = if isLive {
            KotoTheme.liveCrimson.opacity(0.85)
        } else if let genreAccent {
            genreAccent
        } else {
            Color.white.opacity(0.18)
        }
        let cellFill: Color = if isLive {
            KotoTheme.elevatedSurface
        } else if let genreAccent {
            genreAccent.opacity(0.10)
        } else {
            KotoTheme.surface.opacity(0.65)
        }
        let isReserved = schedules.contains { $0.programId == program.id && $0.status != .cancelled }
        let isCompact = height < 54
        let titleLineLimit = isCompact ? 1 : (height < 78 ? 2 : 3)

        return Button {
            onSelectProgram(program)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(KotoTVFormatters.shortTime(program.startAt))
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(isLive ? .white.opacity(0.85) : KotoTheme.textSecondary)
                    Spacer(minLength: 2)
                    if isReserved {
                        Image(systemName: "record.circle.fill")
                            .font(.caption2)
                            .foregroundStyle(KotoTheme.liveCrimson)
                    }
                }

                Text(program.title)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(titleLineLimit)
                    .multilineTextAlignment(.leading)

                if height >= 90, let desc = program.description, !desc.isEmpty {
                    Text(desc)
                        .font(.caption2)
                        .foregroundStyle(KotoTheme.textSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .frame(width: columnWidth - 1, height: height - 1, alignment: .topLeading)
            .background(cellFill)
            .overlay(alignment: .leading) {
                Rectangle().fill(edgeColor).frame(width: isLive ? 3 : 2)
            }
            .overlay(alignment: .bottom) {
                Rectangle().fill(KotoTheme.hairline).frame(height: 1)
            }
            .opacity(isEnded ? 0.45 : 1.0)
        }
        .buttonStyle(.plain)
    }
}
