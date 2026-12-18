import Foundation
import SwiftData

@Model
public final class CachedChannelRecord {
    #Index<CachedChannelRecord>([\.serverKey], [\.serverKey, \.sortIndex])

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
    #Index<CachedProgramRecord>(
        [\.serverKey],
        [\.serverKey, \.startAt],
        [\.serverKey, \.endAt],
        [\.serverKey, \.channelId, \.startAt],
    )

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
    #Index<CachedRecordingRecord>([\.serverKey], [\.serverKey, \.startedAt])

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
    #Index<CachedScheduleRecord>([\.serverKey], [\.serverKey, \.startAt])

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

/// Schema and on-disk file helpers shared by `KotoTVCacheStore`.
enum KotoTVCacheSchema {
    static let storeName = "KotoTVCache"

    static var schema: Schema {
        Schema([
            CachedChannelRecord.self,
            CachedProgramRecord.self,
            CachedRecordingRecord.self,
            CachedScheduleRecord.self,
        ])
    }

    static func makeInMemoryContainer() -> ModelContainer {
        let schema = schema
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            fatalError("Unable to initialize in-memory SwiftData ModelContainer: \(error)")
        }
    }

    /// Opens the on-disk cache. Returns the SQLite URL, or `nil` when it fell back to in-memory storage.
    static func openPersistentContainer() -> (ModelContainer, URL?) {
        let schema = schema
        let config = ModelConfiguration(storeName, schema: schema, isStoredInMemoryOnly: false)
        do {
            return try (ModelContainer(for: schema, configurations: [config]), config.url)
        } catch {
            // The store is a disposable cache: wipe an incompatible/corrupt file (e.g. after a schema or
            // index change) and retry once instead of silently degrading to an in-memory cache forever.
            AppLogger.warning("SwiftData cache open failed, recreating store: \(error.localizedDescription)")
            removeStoreFiles(at: config.url)
            if let container = try? ModelContainer(for: schema, configurations: [config]) {
                return (container, config.url)
            }
            AppLogger.warning("Failed to open persistent SwiftData store, using in-memory cache")
            return (makeInMemoryContainer(), nil)
        }
    }

    /// SQLite main file plus its `-wal` / `-shm` companions.
    static func storeFileURLs(for url: URL) -> [URL] {
        [url, URL(fileURLWithPath: url.path + "-wal"), URL(fileURLWithPath: url.path + "-shm")]
    }

    static func storeFileBytes(at url: URL) -> Int64 {
        storeFileURLs(for: url).reduce(Int64(0)) { total, fileURL in
            let size = (try? FileManager.default.attributesOfItem(atPath: fileURL.path)[.size] as? NSNumber)?.int64Value
            return total + (size ?? 0)
        }
    }

    static func removeStoreFiles(at url: URL) {
        for fileURL in storeFileURLs(for: url) {
            try? FileManager.default.removeItem(at: fileURL)
        }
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
