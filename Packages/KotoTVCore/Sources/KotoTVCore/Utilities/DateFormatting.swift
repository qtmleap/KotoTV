import Foundation

public enum KotoTVDateCoding {
    public static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            if let date = parseISO8601(string) {
                return date
            }
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Invalid ISO8601 date string: \(string)",
            )
        }
        return decoder
    }

    public static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(formatISO8601(date))
        }
        return encoder
    }

    /// Shared, immutable (Sendable) ISO8601 styles. Reused across threads without locking, avoiding the
    /// per-call `ISO8601DateFormatter` allocation that dominated EPG/recording decode time.
    /// Accepts `Z`, `+09:00`, and `+0900` offsets; formatting always emits UTC (`Z`).
    private static let fractionalStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    private static let standardStyle = Date.ISO8601FormatStyle()

    public static func parseISO8601(_ string: String) -> Date? {
        if let date = try? fractionalStyle.parse(string) {
            return date
        }
        return try? standardStyle.parse(string)
    }

    public static func formatISO8601(_ date: Date) -> String {
        fractionalStyle.format(date)
    }
}

public enum KotoTVFormatters {
    public static func timeRange(start: Date, end: Date) -> String {
        String(
            localized: "timeRangeFormat",
            defaultValue: "\(shortTime(start))〜\(shortTime(end))",
            bundle: .module,
        )
    }

    public static func shortTime(_ date: Date) -> String {
        date.formatted(
            .dateTime
                .hour(.twoDigits(amPM: .omitted))
                .minute(.twoDigits)
                .locale(Locale(identifier: "ja_JP")),
        )
    }

    public static func shortDateAndTime(_ date: Date) -> String {
        date.formatted(
            .dateTime
                .month(.defaultDigits)
                .day(.defaultDigits)
                .weekday(.abbreviated)
                .hour(.twoDigits(amPM: .omitted))
                .minute(.twoDigits)
                .locale(Locale.current),
        )
    }

    public static func shortDate(_ date: Date) -> String {
        date.formatted(
            .dateTime
                .month(.defaultDigits)
                .day(.defaultDigits)
                .weekday(.abbreviated)
                .locale(Locale.current),
        )
    }

    public static func durationLabel(seconds: Double) -> String {
        let totalSeconds = max(0, Int(seconds.rounded()))
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let secs = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }

    public static func japaneseDurationLabel(seconds: Double) -> String {
        let totalMinutes = max(1, Int((seconds / 60).rounded()))
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0, minutes > 0 {
            return "\(hours)時間\(minutes)分"
        }
        if hours > 0 {
            return "\(hours)時間"
        }
        return "\(minutes)分"
    }

    public static func localizedDurationLabel(seconds: Double) -> String {
        let totalMinutes = max(1, Int((seconds / 60).rounded()))
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0, minutes > 0 {
            return String(localized: "\(hours)時間\(minutes)分", bundle: .module)
        }
        if hours > 0 {
            return String(localized: "\(hours)時間", bundle: .module)
        }
        return String(localized: "\(minutes)分", bundle: .module)
    }

    public static func byteCount(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
