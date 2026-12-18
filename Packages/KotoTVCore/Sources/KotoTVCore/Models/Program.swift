import Foundation

public struct Program: Codable, Sendable, Identifiable, Hashable {
    public let id: String
    public let channelId: String
    public let title: String
    public let description: String?
    public let startAt: Date
    public let endAt: Date
    public let genres: [String]
    public let isRecordable: Bool

    public init(
        id: String,
        channelId: String,
        title: String,
        description: String? = nil,
        startAt: Date,
        endAt: Date,
        genres: [String] = [],
        isRecordable: Bool = true,
    ) {
        self.id = id
        self.channelId = channelId
        self.title = title
        self.description = description
        self.startAt = startAt
        self.endAt = endAt
        self.genres = genres
        self.isRecordable = isRecordable
    }

    public var durationMinutes: Int {
        max(1, Int(round(endAt.timeIntervalSince(startAt) / 60)))
    }

    public func isLive(at now: Date = .now) -> Bool {
        startAt <= now && now < endAt
    }

    public func progress(at now: Date = .now) -> Double {
        let total = endAt.timeIntervalSince(startAt)
        guard total > 0 else { return 0 }
        return min(max(now.timeIntervalSince(startAt) / total, 0), 1)
    }
}

public struct ProgramListResponse: Codable, Sendable, Equatable {
    public let programs: [Program]

    public init(programs: [Program]) {
        self.programs = programs
    }
}
