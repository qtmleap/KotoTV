import Foundation
import SwiftData

@Model
public final class CachedChannelRecord {
    @Attribute(.unique) public var compositeKey: String
    public var serverKey: String
    public var channelId: String
    public var sortIndex: Int
    public var payload: Data
    public var updatedAt: Date

    public init(
        serverKey: String,
        channelId: String,
        sortIndex: Int,
        payload: Data,
        updatedAt: Date = .now,
    ) {
        compositeKey = "\(serverKey)|\(channelId)"
        self.serverKey = serverKey
        self.channelId = channelId
        self.sortIndex = sortIndex
        self.payload = payload
        self.updatedAt = updatedAt
    }
}

@Model
public final class CachedProgramRecord {
    @Attribute(.unique) public var compositeKey: String
    public var serverKey: String
    public var channelId: String
    public var programId: String
    public var startAt: Date
    public var endAt: Date
    public var payload: Data
    public var fetchedAt: Date

    public init(
        serverKey: String,
        channelId: String,
        programId: String,
        startAt: Date,
        endAt: Date,
        payload: Data,
        fetchedAt: Date = .now,
    ) {
        compositeKey = "\(serverKey)|\(programId)"
        self.serverKey = serverKey
        self.channelId = channelId
        self.programId = programId
        self.startAt = startAt
        self.endAt = endAt
        self.payload = payload
        self.fetchedAt = fetchedAt
    }
}

@Model
public final class CachedRecordingRecord {
    @Attribute(.unique) public var compositeKey: String
    public var serverKey: String
    public var recordingId: String
    public var startedAt: Date
    public var payload: Data
    public var updatedAt: Date

    public init(
        serverKey: String,
        recordingId: String,
        startedAt: Date,
        payload: Data,
        updatedAt: Date = .now,
    ) {
        compositeKey = "\(serverKey)|\(recordingId)"
        self.serverKey = serverKey
        self.recordingId = recordingId
        self.startedAt = startedAt
        self.payload = payload
        self.updatedAt = updatedAt
    }
}

@Model
public final class CachedScheduleRecord {
    @Attribute(.unique) public var compositeKey: String
    public var serverKey: String
    public var scheduleId: String
    public var startAt: Date
    public var payload: Data
    public var updatedAt: Date

    public init(
        serverKey: String,
        scheduleId: String,
        startAt: Date,
        payload: Data,
        updatedAt: Date = .now,
    ) {
        compositeKey = "\(serverKey)|\(scheduleId)"
        self.serverKey = serverKey
        self.scheduleId = scheduleId
        self.startAt = startAt
        self.payload = payload
        self.updatedAt = updatedAt
    }
}

public struct CacheStats: Sendable, Equatable {
    public let totalBytes: Int64

    public init(totalBytes: Int64 = 0) {
        self.totalBytes = totalBytes
    }

    public var isEmpty: Bool {
        totalBytes == 0
    }
}
