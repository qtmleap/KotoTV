import Foundation
import KotoTVCore

/// Day bucket used by the "予約" list.
struct RecordingScheduleBucket: Identifiable {
    let key: Date
    let label: String
    let showRowDate: Bool
    var items: [RecordingSchedule]
    var id: Date { key }

    /// Groups schedules by start-of-day in O(n), preserving the incoming order of both buckets and rows.
    static func group(_ schedules: [RecordingSchedule]) -> [RecordingScheduleBucket] {
        let calendar = Calendar.current
        var order: [Date] = []
        var itemsByDay: [Date: [RecordingSchedule]] = [:]
        for schedule in schedules {
            let dayStart = calendar.startOfDay(for: schedule.startAt)
            if itemsByDay[dayStart] == nil { order.append(dayStart) }
            itemsByDay[dayStart, default: []].append(schedule)
        }
        return order.map { dayStart in
            let isToday = calendar.isDateInToday(dayStart)
            let isTomorrow = calendar.isDateInTomorrow(dayStart)
            let label = if isToday {
                String(localized: "今日")
            } else if isTomorrow {
                String(localized: "明日")
            } else {
                KotoTVFormatters.shortDate(dayStart)
            }
            return RecordingScheduleBucket(
                key: dayStart,
                label: label,
                showRowDate: !(isToday || isTomorrow),
                items: itemsByDay[dayStart] ?? [],
            )
        }
    }
}
