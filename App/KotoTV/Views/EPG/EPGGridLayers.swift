import KotoTVCore
import SwiftUI

// MARK: - Program cell layer

/// The scrollable program area of the 2D grid. `Equatable` on the layout revision and the
/// minute tick only, so scrolling and unrelated parent updates never rebuild the cells.
struct EPGProgramGridLayer: View, Equatable {
    let layout: EPGGridLayout
    /// Start of the current minute; drives LIVE emphasis / ended dimming.
    let now: Date
    let onSelectProgram: (Program) -> Void

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.layout.revision == rhs.layout.revision && lhs.now == rhs.now
    }

    var body: some View {
        let metrics = layout.metrics
        ZStack(alignment: .topLeading) {
            // Hour grid lines, drawn once for the full width instead of per column.
            VStack(spacing: 0) {
                ForEach(0 ..< layout.totalHours, id: \.self) { _ in
                    Color.clear
                        .frame(height: metrics.hourHeight)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(KotoTheme.hairline.opacity(0.45)).frame(height: 1)
                        }
                }
            }
            .frame(width: layout.programsWidth, alignment: .topLeading)
            .allowsHitTesting(false)

            // Fixed-width columns → stable content size; off-screen channels are not instantiated.
            LazyHStack(alignment: .top, spacing: 0) {
                ForEach(layout.columns) { column in
                    EPGGridChannelColumn(
                        column: column,
                        metrics: metrics,
                        totalGridHeight: layout.totalGridHeight,
                        now: now,
                        onSelectProgram: onSelectProgram,
                    )
                }
            }
        }
        .frame(width: layout.programsWidth, height: layout.totalGridHeight, alignment: .topLeading)
    }
}

private struct EPGGridChannelColumn: View {
    let column: EPGChannelColumnModel
    let metrics: EPGGridMetrics
    let totalGridHeight: CGFloat
    let now: Date
    let onSelectProgram: (Program) -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(column.gridCells) { cell in
                EPGGridProgramCell(
                    cell: cell,
                    columnWidth: metrics.columnWidth,
                    isLive: cell.program.isLive(at: now),
                    isEnded: cell.program.endAt <= now,
                ) {
                    onSelectProgram(cell.program)
                }
                .equatable()
                .offset(y: cell.offsetY ?? 0)
            }
        }
        .frame(width: metrics.columnWidth, height: totalGridHeight, alignment: .topLeading)
        .overlay(alignment: .leading) {
            Rectangle().fill(KotoTheme.hairline).frame(width: 1)
        }
        .clipped()
    }
}

/// `Equatable` so the per-minute tick only re-renders cells whose LIVE / ended state flipped.
private struct EPGGridProgramCell: View, Equatable {
    let cell: EPGProgramCellModel
    let columnWidth: CGFloat
    let isLive: Bool
    let isEnded: Bool
    let onSelect: () -> Void

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.isLive == rhs.isLive && lhs.isEnded == rhs.isEnded
            && lhs.columnWidth == rhs.columnWidth && lhs.cell == rhs.cell
    }

    var body: some View {
        let program = cell.program
        let height = cell.height
        let edgeColor: Color = if isLive {
            KotoTheme.liveCrimson.opacity(0.85)
        } else if let genreAccent = cell.genreAccent {
            genreAccent
        } else {
            Color.white.opacity(0.18)
        }
        let cellFill: Color = if isLive {
            KotoTheme.elevatedSurface
        } else if let genreAccent = cell.genreAccent {
            genreAccent.opacity(0.10)
        } else {
            KotoTheme.surface.opacity(0.65)
        }
        let isCompact = height < 54
        let titleLineLimit = isCompact ? 1 : (height < 78 ? 2 : 3)

        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(cell.startTimeLabel)
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(isLive ? .white.opacity(0.85) : KotoTheme.textSecondary)
                    Spacer(minLength: 2)
                    if cell.isReserved {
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

// MARK: - Current time line

/// Only this overlay ticks every minute; the cell layer is not involved in moving the line.
struct EPGNowLineOverlay: View {
    let layout: EPGGridLayout

    var body: some View {
        TimelineView(.everyMinute) { context in
            if let nowY = layout.nowOffsetY(at: context.date) {
                HStack(spacing: 0) {
                    Circle()
                        .fill(KotoTheme.liveCrimson.opacity(0.85))
                        .frame(width: 7, height: 7)
                        .padding(.leading, layout.metrics.timeAxisWidth - 3.5)
                    Rectangle()
                        .fill(KotoTheme.liveCrimson.opacity(0.72))
                        .frame(height: 1)
                }
                .frame(width: layout.totalGridWidth)
                .offset(y: layout.metrics.headerHeight + nowY - 4)
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Sticky overlays (the only views that observe the scroll offset)

struct EPGTimeAxisOverlay: View {
    let store: EPGScrollOffsetStore
    let hourLabels: [String]
    let metrics: EPGGridMetrics

    var body: some View {
        EPGTimeAxisColumn(hourLabels: hourLabels, metrics: metrics)
            .equatable()
            .offset(x: store.x, y: metrics.headerHeight)
    }
}

struct EPGChannelHeaderStrip: View {
    let store: EPGScrollOffsetStore
    let channels: [Channel]
    let revision: Int
    let metrics: EPGGridMetrics

    var body: some View {
        EPGChannelHeaderRow(channels: channels, revision: revision, metrics: metrics)
            .equatable()
            .offset(x: metrics.timeAxisWidth, y: store.y)
    }
}

struct EPGCornerOverlay: View {
    let store: EPGScrollOffsetStore
    let metrics: EPGGridMetrics

    var body: some View {
        KotoTheme.surface
            .frame(width: metrics.timeAxisWidth, height: metrics.headerHeight)
            .overlay(alignment: .bottom) {
                Rectangle().fill(KotoTheme.hairline).frame(height: 1)
            }
            .overlay(alignment: .trailing) {
                Rectangle().fill(KotoTheme.hairline).frame(width: 1)
            }
            .offset(x: store.x, y: store.y)
    }
}

private struct EPGTimeAxisColumn: View, Equatable {
    let hourLabels: [String]
    let metrics: EPGGridMetrics

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(hourLabels.enumerated()), id: \.offset) { _, label in
                Text(label)
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(KotoTheme.textSecondary)
                    .padding(.top, 4)
                    .frame(width: metrics.timeAxisWidth, height: metrics.hourHeight, alignment: .top)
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
}

private struct EPGChannelHeaderRow: View, Equatable {
    let channels: [Channel]
    let revision: Int
    let metrics: EPGGridMetrics

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.revision == rhs.revision && lhs.metrics == rhs.metrics
    }

    var body: some View {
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
                .frame(width: metrics.columnWidth, height: metrics.headerHeight)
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
}
