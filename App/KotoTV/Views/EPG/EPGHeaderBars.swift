import KotoTVCore
import SwiftUI

struct EPGDayChoice: Identifiable, Equatable {
    let offset: Int
    let date: Date
    let shortWeekday: String
    let dayNumber: String
    let menuLabel: String
    let compactLabel: String
    let weekdayComponent: Int

    var id: Int { offset }

    static func nextSevenDays(from reference: Date = .now) -> [EPGDayChoice] {
        let calendar = Calendar.current
        let weekdays = calendar.veryShortWeekdaySymbols
        return (0 ..< 7).map { offset in
            let date = calendar.date(byAdding: .day, value: offset, to: reference) ?? reference
            let day = calendar.component(.day, from: date)
            let weekdayComp = calendar.component(.weekday, from: date)
            let wd = (weekdayComp - 1 >= 0 && weekdayComp - 1 < weekdays.count) ? weekdays[weekdayComp - 1] : ""

            let relative: String? = switch offset {
                case 0: String(localized: "今日")
                case 1: String(localized: "明日")
                case 2: String(localized: "明後日")
                default: nil
            }
            let dateTag = KotoTVFormatters.shortDate(date)
            let menuLabel = relative.map { "\(dateTag) \($0)" } ?? dateTag
            let compactLabel = relative ?? dateTag

            return EPGDayChoice(
                offset: offset,
                date: date,
                shortWeekday: offset == 0 ? String(localized: "今日") : wd,
                dayNumber: "\(day)",
                menuLabel: menuLabel,
                compactLabel: compactLabel,
                weekdayComponent: weekdayComp,
            )
        }
    }
}

/// Shared date picker menu used consistently across both Timeline and 2D Grid EPG modes.
struct EPGDateMenuButton: View {
    let days: [EPGDayChoice]
    @Binding var dayOffset: Int

    private var selectedDay: EPGDayChoice {
        days.first(where: { $0.offset == dayOffset }) ?? days[0]
    }

    var body: some View {
        Menu {
            Picker("日付", selection: $dayOffset) {
                ForEach(days) { day in
                    Text(day.menuLabel).tag(day.offset)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(selectedDay.menuLabel)
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.white)
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(KotoTheme.textSecondary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
    }
}

/// Unified header for Timeline EPG mode: network filter bar + date picker + dynamic time jumps.
struct EPGTimelineHeaderBar: View {
    let days: [EPGDayChoice]
    let availableTypes: [ChannelType]
    let horizontalPadding: CGFloat
    @Binding var dayOffset: Int
    @Binding var selectedType: ChannelType?
    @Binding var jumpHour: Int?
    let onJump: (Int?) -> Void

    private var quickHours: [(label: String, hour: Int?)] {
        if dayOffset > 0 {
            return [
                (String(localized: "7時"), 7),
                (String(localized: "12時"), 12),
                (String(localized: "19時"), 19),
                (String(localized: "21時"), 21),
            ]
        }
        let currentHour = Calendar.current.component(.hour, from: .now)
        let candidates = [9, 12, 15, 18, 19, 20, 21, 22, 23]
        let upcoming = candidates.filter { $0 > currentHour }.prefix(3)
        return [(String(localized: "今"), nil)] + upcoming.map { (String(localized: "\($0)時"), $0) }
    }

    var body: some View {
        VStack(spacing: 0) {
            KotoNetworkFilterBar(availableTypes: availableTypes, selectedType: $selectedType)
                .padding(.horizontal, horizontalPadding)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(KotoTheme.hairline).frame(height: 1)
                }

            HStack(spacing: 12) {
                EPGDateMenuButton(days: days, dayOffset: $dayOffset)

                Spacer(minLength: 8)

                HStack(spacing: 14) {
                    ForEach(quickHours, id: \.label) { item in
                        let isActive = jumpHour == item.hour && (item.hour != nil || dayOffset == 0)
                        Button {
                            if item.hour == nil && dayOffset != 0 {
                                dayOffset = 0
                            }
                            onJump(item.hour)
                        } label: {
                            Text(item.label)
                                .font(.footnote.weight(isActive ? .bold : .medium).monospacedDigit())
                                .foregroundStyle(isActive ? KotoTheme.signalBlue : KotoTheme.textSecondary)
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, horizontalPadding)
            .background(KotoTheme.surface.opacity(0.55))
            .overlay(alignment: .bottom) {
                Rectangle().fill(KotoTheme.hairline).frame(height: 1)
            }
        }
    }
}
