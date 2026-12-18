import Foundation

public enum ScheduleStatus: String, Codable, CaseIterable, Sendable, Hashable {
    case pending
    case recording
    case completed
    case failed
    case cancelled

    public var displayName: String {
        switch self {
            case .pending: String(localized: "予約済み", bundle: .module)
            case .recording: String(localized: "録画中", bundle: .module)
            case .completed: String(localized: "完了", bundle: .module)
            case .failed: String(localized: "失敗", bundle: .module)
            case .cancelled: String(localized: "キャンセル", bundle: .module)
        }
    }
}

public enum RecordingStatus: String, Codable, CaseIterable, Sendable, Hashable {
    case recording
    case completed
    case failed

    public var displayName: String {
        switch self {
            case .recording: String(localized: "録画中", bundle: .module)
            case .completed: String(localized: "完了", bundle: .module)
            case .failed: String(localized: "失敗", bundle: .module)
        }
    }
}

public struct RecordingSchedule: Codable, Sendable, Identifiable, Hashable {
    public let id: String
    public let channelId: String
    public let programId: String
    public let title: String
    public let startAt: Date
    public let endAt: Date
    public let status: ScheduleStatus
    public let ruleId: String?
    public let encodeProfileId: String?
    public let failureReason: String?
    public let createdAt: Date
    public let updatedAt: Date

    public init(
        id: String,
        channelId: String,
        programId: String,
        title: String,
        startAt: Date,
        endAt: Date,
        status: ScheduleStatus,
        ruleId: String? = nil,
        encodeProfileId: String? = nil,
        failureReason: String? = nil,
        createdAt: Date = .now,
        updatedAt: Date = .now,
    ) {
        self.id = id
        self.channelId = channelId
        self.programId = programId
        self.title = title
        self.startAt = startAt
        self.endAt = endAt
        self.status = status
        self.ruleId = ruleId
        self.encodeProfileId = encodeProfileId
        self.failureReason = failureReason
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public struct Recording: Codable, Sendable, Identifiable, Hashable {
    public let id: String
    public let scheduleId: String
    public let channelId: String
    public let title: String
    public let startedAt: Date
    public let endedAt: Date?
    public let filePath: String?
    public let sizeBytes: Int64?
    public let durationSec: Double?
    public let thumbnailUrl: String?
    public let status: RecordingStatus
    public let createdAt: Date
    public let updatedAt: Date

    public init(
        id: String,
        scheduleId: String,
        channelId: String,
        title: String,
        startedAt: Date,
        endedAt: Date? = nil,
        filePath: String? = nil,
        sizeBytes: Int64? = nil,
        durationSec: Double? = nil,
        thumbnailUrl: String? = nil,
        status: RecordingStatus,
        createdAt: Date = .now,
        updatedAt: Date = .now,
    ) {
        self.id = id
        self.scheduleId = scheduleId
        self.channelId = channelId
        self.title = title
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.filePath = filePath
        self.sizeBytes = sizeBytes
        self.durationSec = durationSec
        self.thumbnailUrl = thumbnailUrl
        self.status = status
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public struct CreateRecordingScheduleRequest: Codable, Sendable, Equatable {
    public let channelId: String
    public let programId: String
    public let title: String
    public let startAt: Date
    public let endAt: Date
    public let encodeProfileId: String?

    public init(
        channelId: String,
        programId: String,
        title: String,
        startAt: Date,
        endAt: Date,
        encodeProfileId: String? = nil,
    ) {
        self.channelId = channelId
        self.programId = programId
        self.title = title
        self.startAt = startAt
        self.endAt = endAt
        self.encodeProfileId = encodeProfileId
    }
}

public struct RecordingListResponse: Codable, Sendable, Equatable {
    public let schedules: [RecordingSchedule]
    public let recordings: [Recording]

    public init(schedules: [RecordingSchedule], recordings: [Recording]) {
        self.schedules = schedules
        self.recordings = recordings
    }
}

public enum RecordingEvent: Codable, Sendable, Equatable {
    case statusChanged(recordingId: String, status: RecordingStatus)
    case thumbnailReady(recordingId: String, thumbnailUrl: String)
    case scheduleUpdated(scheduleId: String, status: ScheduleStatus)
    case ruleMatched(ruleId: String, createdCount: Int)
    case epgSynced(upserted: Int, deleted: Int)

    private enum CodingKeys: String, CodingKey {
        case type
        case recordingId
        case status
        case thumbnailUrl
        case scheduleId
        case ruleId
        case createdCount
        case upserted
        case deleted
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(String.self, forKey: .type)
        switch type {
            case "status-changed":
                let recordingId = try container.decode(String.self, forKey: .recordingId)
                let status = try container.decode(RecordingStatus.self, forKey: .status)
                self = .statusChanged(recordingId: recordingId, status: status)
            case "thumbnail-ready":
                let recordingId = try container.decode(String.self, forKey: .recordingId)
                let thumbnailUrl = try container.decode(String.self, forKey: .thumbnailUrl)
                self = .thumbnailReady(recordingId: recordingId, thumbnailUrl: thumbnailUrl)
            case "schedule-updated":
                let scheduleId = try container.decode(String.self, forKey: .scheduleId)
                let status = try container.decode(ScheduleStatus.self, forKey: .status)
                self = .scheduleUpdated(scheduleId: scheduleId, status: status)
            case "rule-matched":
                let ruleId = try container.decode(String.self, forKey: .ruleId)
                let createdCount = try container.decode(Int.self, forKey: .createdCount)
                self = .ruleMatched(ruleId: ruleId, createdCount: createdCount)
            case "epg-synced":
                let upserted = try container.decode(Int.self, forKey: .upserted)
                let deleted = try container.decode(Int.self, forKey: .deleted)
                self = .epgSynced(upserted: upserted, deleted: deleted)
            default:
                throw DecodingError.dataCorruptedError(
                    forKey: .type,
                    in: container,
                    debugDescription: "Unknown RecordingEvent type: \(type)",
                )
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
            case let .statusChanged(recordingId, status):
                try container.encode("status-changed", forKey: .type)
                try container.encode(recordingId, forKey: .recordingId)
                try container.encode(status, forKey: .status)
            case let .thumbnailReady(recordingId, thumbnailUrl):
                try container.encode("thumbnail-ready", forKey: .type)
                try container.encode(recordingId, forKey: .recordingId)
                try container.encode(thumbnailUrl, forKey: .thumbnailUrl)
            case let .scheduleUpdated(scheduleId, status):
                try container.encode("schedule-updated", forKey: .type)
                try container.encode(scheduleId, forKey: .scheduleId)
                try container.encode(status, forKey: .status)
            case let .ruleMatched(ruleId, createdCount):
                try container.encode("rule-matched", forKey: .type)
                try container.encode(ruleId, forKey: .ruleId)
                try container.encode(createdCount, forKey: .createdCount)
            case let .epgSynced(upserted, deleted):
                try container.encode("epg-synced", forKey: .type)
                try container.encode(upserted, forKey: .upserted)
                try container.encode(deleted, forKey: .deleted)
        }
    }
}
