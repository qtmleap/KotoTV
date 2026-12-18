import Foundation
import SwiftData

/// Background SwiftData store for instant-launch caching of channels, EPG programs, and recordings.
///
/// A plain `actor` (not `@ModelActor`) so that both `ModelContainer` creation and every `ModelContext`
/// operation run lazily on the actor's background executor. Constructing the store is therefore free and
/// never touches SQLite on the main thread (e.g. inside `AppState.init`).
public actor KotoTVCacheStore {
    private enum Storage {
        case persistent
        case inMemory
        case provided(ModelContainer)
    }

    private let storage: Storage
    private var openedContext: ModelContext?
    /// On-disk SQLite URL when the persistent store opened successfully; `nil` for in-memory stores.
    private var storeURL: URL?

    private init(storage: Storage) {
        self.storage = storage
    }

    /// Source-compatible with the initializer synthesized by the former `@ModelActor` implementation.
    public init(modelContainer: ModelContainer) {
        storage = .provided(modelContainer)
    }

    public static func makePersistent() -> KotoTVCacheStore {
        KotoTVCacheStore(storage: .persistent)
    }

    public static func makeInMemory() -> KotoTVCacheStore {
        KotoTVCacheStore(storage: .inMemory)
    }

    /// Opens the underlying container ahead of first use (optional; every API opens lazily).
    public func prepare() {
        _ = modelContext
    }

    // MARK: - Container Lifecycle

    private var modelContext: ModelContext {
        if let openedContext {
            return openedContext
        }
        let container = openContainer()
        let context = ModelContext(container)
        context.autosaveEnabled = false
        openedContext = context
        return context
    }

    private func openContainer() -> ModelContainer {
        switch storage {
            case let .provided(container):
                return container
            case .inMemory:
                return KotoTVCacheSchema.makeInMemoryContainer()
            case .persistent:
                let (container, url) = KotoTVCacheSchema.openPersistentContainer()
                storeURL = url
                return container
        }
    }

    // MARK: - Channels

    public func loadChannels(serverKey: String) -> [Channel] {
        let descriptor = FetchDescriptor<CachedChannelRecord>(
            predicate: #Predicate { $0.serverKey == serverKey },
            sortBy: [SortDescriptor(\.sortIndex, order: .forward)],
        )
        guard let rows = try? modelContext.fetch(descriptor) else { return [] }
        let decoder = KotoTVDateCoding.makeDecoder()
        return rows.compactMap { try? decoder.decode(Channel.self, from: $0.payload) }
    }

    public func saveChannels(_ channels: [Channel], serverKey: String) {
        let encoder = KotoTVDateCoding.makeEncoder()
        let now = Date.now

        let existingDescriptor = FetchDescriptor<CachedChannelRecord>(
            predicate: #Predicate { $0.serverKey == serverKey },
        )
        let existingRows = (try? modelContext.fetch(existingDescriptor)) ?? []
        var existingByKey = Dictionary(existingRows.map { ($0.compositeKey, $0) }, uniquingKeysWith: { first, _ in first })
        var keptKeys = Set<String>()

        for (index, channel) in channels.enumerated() {
            guard let data = try? encoder.encode(channel) else { continue }
            let key = "\(serverKey)|\(channel.id)"
            keptKeys.insert(key)
            if let existing = existingByKey.removeValue(forKey: key) {
                existing.sortIndex = index
                existing.payload = data
                existing.updatedAt = now
            } else {
                modelContext.insert(
                    CachedChannelRecord(
                        serverKey: serverKey,
                        channelId: channel.id,
                        sortIndex: index,
                        payload: data,
                        updatedAt: now,
                    ),
                )
            }
        }

        for stale in existingByKey.values where !keptKeys.contains(stale.compositeKey) {
            modelContext.delete(stale)
        }

        saveContextQuietly()
    }

    // MARK: - EPG Programs

    public func loadPrograms(
        serverKey: String,
        channelId: String? = nil,
        startAt: Date,
        endAt: Date,
    ) -> [Program] {
        let descriptor = if let channelId {
            FetchDescriptor<CachedProgramRecord>(
                predicate: #Predicate<CachedProgramRecord> {
                    $0.serverKey == serverKey
                        && $0.channelId == channelId
                        && $0.startAt < endAt
                        && $0.endAt > startAt
                },
                sortBy: [SortDescriptor(\.startAt, order: .forward)],
            )
        } else {
            FetchDescriptor<CachedProgramRecord>(
                predicate: #Predicate<CachedProgramRecord> {
                    $0.serverKey == serverKey
                        && $0.startAt < endAt
                        && $0.endAt > startAt
                },
                sortBy: [SortDescriptor(\.startAt, order: .forward)],
            )
        }
        guard let rows = try? modelContext.fetch(descriptor) else { return [] }
        let decoder = KotoTVDateCoding.makeDecoder()
        return rows.compactMap { try? decoder.decode(Program.self, from: $0.payload) }
    }

    public func savePrograms(
        _ programs: [Program],
        serverKey: String,
        windowStart: Date,
        windowEnd: Date,
    ) {
        let context = modelContext
        let encoder = KotoTVDateCoding.makeEncoder()
        let now = Date.now
        let pruneCutoff = now.addingTimeInterval(-86_400)
        let incoming = programs.filter { $0.endAt >= pruneCutoff }
        let incomingKeys = Set(incoming.map { "\(serverKey)|\($0.id)" })

        let windowRows = (try? context.fetch(FetchDescriptor<CachedProgramRecord>(
            predicate: #Predicate {
                $0.serverKey == serverKey
                    && $0.startAt < windowEnd
                    && $0.endAt > windowStart
            },
        ))) ?? []
        let expiredRows = (try? context.fetch(FetchDescriptor<CachedProgramRecord>(
            predicate: #Predicate { $0.serverKey == serverKey && $0.endAt < pruneCutoff },
        ))) ?? []

        var existingByKey = Dictionary(windowRows.map { ($0.compositeKey, $0) }, uniquingKeysWith: { first, _ in first })
        for expired in expiredRows {
            if incomingKeys.contains(expired.compositeKey) {
                // Program was re-timed into the live window: update the row in place (unique key).
                existingByKey[expired.compositeKey] = expired
            } else {
                existingByKey.removeValue(forKey: expired.compositeKey)
                context.delete(expired)
            }
        }

        for program in incoming {
            guard let data = try? encoder.encode(program) else { continue }
            let key = "\(serverKey)|\(program.id)"
            if let existing = existingByKey.removeValue(forKey: key) {
                existing.channelId = program.channelId
                existing.startAt = program.startAt
                existing.endAt = program.endAt
                existing.payload = data
                existing.fetchedAt = now
            } else {
                context.insert(
                    CachedProgramRecord(
                        serverKey: serverKey,
                        channelId: program.channelId,
                        programId: program.id,
                        startAt: program.startAt,
                        endAt: program.endAt,
                        payload: data,
                        fetchedAt: now,
                    ),
                )
            }
        }

        for obsolete in existingByKey.values {
            context.delete(obsolete)
        }

        // Single save for upserts + window replacement + expiry pruning.
        saveContextQuietly()
    }

    // MARK: - Recordings & Schedules

    public func loadRecordings(serverKey: String) -> RecordingListResponse {
        let decoder = KotoTVDateCoding.makeDecoder()

        let recordingDesc = FetchDescriptor<CachedRecordingRecord>(
            predicate: #Predicate { $0.serverKey == serverKey },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)],
        )
        let scheduleDesc = FetchDescriptor<CachedScheduleRecord>(
            predicate: #Predicate { $0.serverKey == serverKey },
            sortBy: [SortDescriptor(\.startAt, order: .forward)],
        )

        let recordings = ((try? modelContext.fetch(recordingDesc)) ?? [])
            .compactMap { try? decoder.decode(Recording.self, from: $0.payload) }
        let schedules = ((try? modelContext.fetch(scheduleDesc)) ?? [])
            .compactMap { try? decoder.decode(RecordingSchedule.self, from: $0.payload) }

        return RecordingListResponse(schedules: schedules, recordings: recordings)
    }

    public func saveRecordings(_ response: RecordingListResponse, serverKey: String) {
        let encoder = KotoTVDateCoding.makeEncoder()
        let now = Date.now

        syncRecordingRows(response.recordings, serverKey: serverKey, encoder: encoder, now: now)
        syncScheduleRows(response.schedules, serverKey: serverKey, encoder: encoder, now: now)
        saveContextQuietly()
    }

    // MARK: - Stats & Maintenance

    /// Approximate on-disk footprint for `serverKey` without materializing any payload `Data`.
    ///
    /// Uses `fetchCount` (no row faulting) and the SQLite store/WAL/SHM file sizes, attributing the file
    /// size to this server proportionally to its share of rows. In-memory stores (tests / fallback) sum
    /// payload sizes directly since their data is already resident.
    public func stats(serverKey: String) -> CacheStats {
        let context = modelContext
        let serverRows = rowCount(serverKey: serverKey, in: context)
        guard serverRows > 0 else { return CacheStats() }

        guard let storeURL else {
            return CacheStats(totalBytes: inMemoryPayloadBytes(serverKey: serverKey, in: context))
        }
        let fileBytes = KotoTVCacheSchema.storeFileBytes(at: storeURL)
        let allRows = max(rowCount(serverKey: nil, in: context), serverRows)
        let share = Double(serverRows) / Double(allRows)
        return CacheStats(totalBytes: max(1, Int64((Double(fileBytes) * share).rounded())))
    }

    public func clearAll(serverKey: String) {
        try? modelContext.delete(model: CachedChannelRecord.self, where: #Predicate { $0.serverKey == serverKey })
        try? modelContext.delete(model: CachedProgramRecord.self, where: #Predicate { $0.serverKey == serverKey })
        try? modelContext.delete(model: CachedRecordingRecord.self, where: #Predicate { $0.serverKey == serverKey })
        try? modelContext.delete(model: CachedScheduleRecord.self, where: #Predicate { $0.serverKey == serverKey })
        saveContextQuietly()
    }
}

// MARK: - Private Helpers

extension KotoTVCacheStore {
    private func syncRecordingRows(
        _ recordings: [Recording],
        serverKey: String,
        encoder: JSONEncoder,
        now: Date,
    ) {
        let desc = FetchDescriptor<CachedRecordingRecord>(predicate: #Predicate { $0.serverKey == serverKey })
        var existingByKey = Dictionary(
            ((try? modelContext.fetch(desc)) ?? []).map { ($0.compositeKey, $0) },
            uniquingKeysWith: { first, _ in first },
        )

        for recording in recordings {
            guard let data = try? encoder.encode(recording) else { continue }
            let key = "\(serverKey)|\(recording.id)"
            if let existing = existingByKey.removeValue(forKey: key) {
                existing.startedAt = recording.startedAt
                existing.payload = data
                existing.updatedAt = now
            } else {
                modelContext.insert(
                    CachedRecordingRecord(
                        serverKey: serverKey,
                        recordingId: recording.id,
                        startedAt: recording.startedAt,
                        payload: data,
                        updatedAt: now,
                    ),
                )
            }
        }
        for stale in existingByKey.values {
            modelContext.delete(stale)
        }
    }

    private func syncScheduleRows(
        _ schedules: [RecordingSchedule],
        serverKey: String,
        encoder: JSONEncoder,
        now: Date,
    ) {
        let desc = FetchDescriptor<CachedScheduleRecord>(predicate: #Predicate { $0.serverKey == serverKey })
        var existingByKey = Dictionary(
            ((try? modelContext.fetch(desc)) ?? []).map { ($0.compositeKey, $0) },
            uniquingKeysWith: { first, _ in first },
        )

        for schedule in schedules {
            guard let data = try? encoder.encode(schedule) else { continue }
            let key = "\(serverKey)|\(schedule.id)"
            if let existing = existingByKey.removeValue(forKey: key) {
                existing.startAt = schedule.startAt
                existing.payload = data
                existing.updatedAt = now
            } else {
                modelContext.insert(
                    CachedScheduleRecord(
                        serverKey: serverKey,
                        scheduleId: schedule.id,
                        startAt: schedule.startAt,
                        payload: data,
                        updatedAt: now,
                    ),
                )
            }
        }
        for stale in existingByKey.values {
            modelContext.delete(stale)
        }
    }

    private func rowCount(serverKey: String?, in context: ModelContext) -> Int {
        func count(_ descriptor: FetchDescriptor<some PersistentModel>) -> Int {
            (try? context.fetchCount(descriptor)) ?? 0
        }
        guard let serverKey else {
            return count(FetchDescriptor<CachedChannelRecord>()) + count(FetchDescriptor<CachedProgramRecord>())
                + count(FetchDescriptor<CachedRecordingRecord>()) + count(FetchDescriptor<CachedScheduleRecord>())
        }
        return count(FetchDescriptor<CachedChannelRecord>(predicate: #Predicate { $0.serverKey == serverKey }))
            + count(FetchDescriptor<CachedProgramRecord>(predicate: #Predicate { $0.serverKey == serverKey }))
            + count(FetchDescriptor<CachedRecordingRecord>(predicate: #Predicate { $0.serverKey == serverKey }))
            + count(FetchDescriptor<CachedScheduleRecord>(predicate: #Predicate { $0.serverKey == serverKey }))
    }

    private func inMemoryPayloadBytes(serverKey: String, in context: ModelContext) -> Int64 {
        func bytes<Model: PersistentModel>(_ descriptor: FetchDescriptor<Model>, _ payload: (Model) -> Data) -> Int64 {
            ((try? context.fetch(descriptor)) ?? []).reduce(Int64(0)) { $0 + Int64(payload($1).count) }
        }
        return bytes(FetchDescriptor<CachedChannelRecord>(predicate: #Predicate { $0.serverKey == serverKey }), \.payload)
            + bytes(FetchDescriptor<CachedProgramRecord>(predicate: #Predicate { $0.serverKey == serverKey }), \.payload)
            + bytes(FetchDescriptor<CachedRecordingRecord>(predicate: #Predicate { $0.serverKey == serverKey }), \.payload)
            + bytes(FetchDescriptor<CachedScheduleRecord>(predicate: #Predicate { $0.serverKey == serverKey }), \.payload)
    }

    private func saveContextQuietly() {
        do {
            try modelContext.save()
        } catch {
            AppLogger.warning("SwiftData cache save failed: \(error.localizedDescription)")
        }
    }
}
