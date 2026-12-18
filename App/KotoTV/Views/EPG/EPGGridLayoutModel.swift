import KotoTVCore
import Observation
import SwiftUI

/// Size metrics for the 2D grid. Values are identical to the original inline constants
/// (compact: 108pt columns / 2.1pt per minute, regular: KotoLayout values).
struct EPGGridMetrics: Equatable {
    let columnWidth: CGFloat
    let pointsPerMinute: CGFloat
    let timeAxisWidth: CGFloat = 34
    let headerHeight: CGFloat = 46

    var hourHeight: CGFloat {
        60 * pointsPerMinute
    }

    static func make(isRegularWidth: Bool) -> EPGGridMetrics {
        EPGGridMetrics(
            columnWidth: isRegularWidth ? KotoLayout.epg2DRegularColumnWidth : 108,
            pointsPerMinute: isRegularWidth ? KotoLayout.epg2DRegularPointsPerMinute : 2.1,
        )
    }
}

/// The time window a program list was fetched for. Frozen at `loadPrograms` time so the
/// fetched range and the drawn range never drift apart when the clock crosses an hour.
struct EPGLoadedWindow: Equatable {
    let start: Date
    let end: Date
    let dayOffset: Int
}

/// Pre-computed, render-ready data for a single program.
struct EPGProgramCellModel: Identifiable, Equatable {
    let program: Program
    /// Vertical position inside the 2D grid column; `nil` when the program is outside the grid window.
    let offsetY: CGFloat?
    let height: CGFloat
    let startTimeLabel: String
    let genreAccent: Color?
    let isReserved: Bool

    var id: String {
        program.id
    }
}

/// Pre-computed column (one channel) with its programs sorted by start time.
struct EPGChannelColumnModel: Identifiable, Equatable {
    let channel: Channel
    /// All programs of the channel (Timeline mode), sorted by start time.
    let cells: [EPGProgramCellModel]
    /// Only programs that intersect the 2D grid window (2D grid mode).
    let gridCells: [EPGProgramCellModel]

    var id: String {
        channel.id
    }
}

/// Everything the EPG needs to render, computed once per input change instead of per `body`.
struct EPGGridLayout {
    /// Monotonic revision used for cheap `Equatable` checks of large render layers.
    let revision: Int
    let dayOffset: Int
    let gridStart: Date
    let totalHours: Int
    let metrics: EPGGridMetrics
    let channels: [Channel]
    let columns: [EPGChannelColumnModel]
    let timelineColumns: [EPGChannelColumnModel]
    let sortedProgramsByChannel: [String: [Program]]
    let reservedProgramIDs: Set<String>
    let hourLabels: [String]

    var totalGridHeight: CGFloat {
        CGFloat(totalHours) * metrics.hourHeight
    }

    var programsWidth: CGFloat {
        metrics.columnWidth * CGFloat(columns.count)
    }

    var totalGridWidth: CGFloat {
        metrics.timeAxisWidth + programsWidth
    }

    /// Y position (relative to the top of the program area) of `date`, or `nil` when outside the grid.
    func nowOffsetY(at date: Date) -> CGFloat? {
        guard dayOffset == 0 else { return nil }
        let minutes = date.timeIntervalSince(gridStart) / 60
        guard minutes >= 0, minutes <= Double(totalHours * 60) else { return nil }
        return CGFloat(minutes) * metrics.pointsPerMinute
    }

    static func empty(metrics: EPGGridMetrics) -> EPGGridLayout {
        EPGGridLayout(
            revision: 0,
            dayOffset: 0,
            gridStart: .now,
            totalHours: 4,
            metrics: metrics,
            channels: [],
            columns: [],
            timelineColumns: [],
            sortedProgramsByChannel: [:],
            reservedProgramIDs: [],
            hourLabels: [],
        )
    }

    // swiftlint:disable:next function_parameter_count
    static func build(
        revision: Int,
        programs: [Program],
        channels: [Channel],
        schedules: [RecordingSchedule],
        window: EPGLoadedWindow,
        metrics: EPGGridMetrics,
    ) -> EPGGridLayout {
        let calendar = Calendar.current
        let gridStart = calendar.dateInterval(of: .hour, for: window.start)?.start ?? window.start
        let seconds = max(3_600, window.end.timeIntervalSince(gridStart))
        let totalHours = max(4, min(24, Int(ceil(seconds / 3_600))))
        let gridMinutes = Double(totalHours * 60)

        let reserved = Set(schedules.lazy.filter { $0.status != .cancelled }.map(\.programId))
        var sorted = Dictionary(grouping: programs, by: \.channelId)
        for key in sorted.keys {
            sorted[key]?.sort { $0.startAt < $1.startAt }
        }

        // Start times / genres repeat heavily across channels, so memoize the expensive bits.
        var timeLabels: [Date: String] = [:]
        var accents: [String: Color] = [:]

        func makeCell(_ program: Program) -> EPGProgramCellModel {
            let label: String
            if let cached = timeLabels[program.startAt] {
                label = cached
            } else {
                label = KotoTVFormatters.shortTime(program.startAt)
                timeLabels[program.startAt] = label
            }
            let accent: Color? = program.genres.first.map { genre in
                if let cached = accents[genre] { return cached }
                let color = KotoTheme.genreAccent(genre)
                accents[genre] = color
                return color
            }
            let startMinutes = program.startAt.timeIntervalSince(gridStart) / 60
            let endMinutes = program.endAt.timeIntervalSince(gridStart) / 60
            let clampedStart = max(0, startMinutes)
            let clampedEnd = min(gridMinutes, endMinutes)
            let inGrid = clampedEnd > clampedStart
            return EPGProgramCellModel(
                program: program,
                offsetY: inGrid ? CGFloat(clampedStart) * metrics.pointsPerMinute : nil,
                height: inGrid ? max(26, CGFloat(clampedEnd - clampedStart) * metrics.pointsPerMinute) : 0,
                startTimeLabel: label,
                genreAccent: accent,
                isReserved: reserved.contains(program.id),
            )
        }

        let columns = channels.map { channel in
            let cells = (sorted[channel.id] ?? []).map(makeCell)
            return EPGChannelColumnModel(
                channel: channel,
                cells: cells,
                gridCells: cells.filter { $0.offsetY != nil },
            )
        }

        let hourLabels = (0 ..< totalHours).map { index in
            let date = calendar.date(byAdding: .hour, value: index, to: gridStart) ?? gridStart
            return "\(calendar.component(.hour, from: date))"
        }

        return EPGGridLayout(
            revision: revision,
            dayOffset: window.dayOffset,
            gridStart: gridStart,
            totalHours: totalHours,
            metrics: metrics,
            channels: channels,
            columns: columns,
            timelineColumns: columns.filter { !$0.cells.isEmpty },
            sortedProgramsByChannel: sorted,
            reservedProgramIDs: reserved,
            hourLabels: hourLabels,
        )
    }

    /// Scroll targets for the Timeline rows (channel id → program id), computed only on load / explicit jump.
    func timelineTargets(hour: Int?, now: Date = .now) -> [String: String] {
        let calendar = Calendar.current
        let targetDate: Date? = hour.flatMap { hour in
            let baseDay = calendar.date(byAdding: .day, value: dayOffset, to: now) ?? now
            return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: baseDay)
        }
        var result: [String: String] = [:]
        for (channelId, programs) in sortedProgramsByChannel {
            let target: String? = if hour == nil {
                programs.first(where: { $0.isLive(at: now) })?.id
                    ?? programs.first(where: { $0.endAt > now })?.id
                    ?? programs.first?.id
            } else if let targetDate {
                programs.first(where: { $0.endAt > targetDate })?.id ?? programs.last?.id
            } else {
                programs.first?.id
            }
            result[channelId] = target
        }
        return result
    }
}

/// Scroll offset of the 2D grid. Written by `onScrollGeometryChange` and read **only** by the
/// small sticky overlay views, so scrolling never invalidates `EPG2DGridView.body` or the cell layer.
@MainActor
@Observable
final class EPGScrollOffsetStore {
    private(set) var x: CGFloat = 0
    private(set) var y: CGFloat = 0

    func update(_ point: CGPoint) {
        if x != point.x { x = point.x }
        if y != point.y { y = point.y }
    }
}

/// Remembers the horizontal position of each Timeline row across `LazyVStack` row recycling.
/// Not observed, so writes (which happen while the user scrolls) never trigger view updates.
@MainActor
final class EPGTimelinePositionTracker {
    private var visibleProgramIDs: [String: String] = [:]
    private var positionedTokens: [String: UUID] = [:]

    /// Whether the row has already been moved to its jump target for `token`.
    func isPositioned(_ channelId: String, for token: UUID) -> Bool {
        positionedTokens[channelId] == token
    }

    func markPositioned(_ channelId: String, for token: UUID) {
        positionedTokens[channelId] = token
    }

    func lastVisibleProgramID(for channelId: String) -> String? {
        visibleProgramIDs[channelId]
    }

    func recordVisible(_ programId: String?, for channelId: String) {
        guard let programId else { return }
        visibleProgramIDs[channelId] = programId
    }
}
