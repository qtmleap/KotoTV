import Foundation
import SwiftData

/// Background SwiftData store for instant-launch caching of channels, EPG programs, and recordings.
@ModelActor
public actor KotoTVCacheStore {
    public static func makePersistent() -> KotoTVCacheStore {
        let schema = Schema([
            CachedChannelRecord.self,
            CachedProgramRecord.self,
            CachedRecordingRecord.self,
            CachedScheduleRecord.self,
        ])
        let config = ModelConfiguration("KotoTVCache", schema: schema, isStoredInMemoryOnly: false)
        do {
            let container = try ModelContainer(for: schema, configurations: [config])
            return KotoTVCacheStore(modelContainer: container)
        } catch {
            AppLogger.warning("Failed to open persistent SwiftData store, using in-memory: \(error.localizedDescription)")
            return makeInMemory()
        }
    }

    public static func makeInMemory() -> KotoTVCacheStore {
        let schema = Schema([
            CachedChannelRecord.self,
            CachedProgramRecord.self,
            CachedRecordingRecord.self,
            CachedScheduleRecord.self,
        ])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        do {
            let container = try ModelContainer(for: schema, configurations: [config])
            return KotoTVCacheStore(modelContainer: container)
        } catch {
            fatalError("Unable to initialize in-memory SwiftData ModelContainer: \(error)")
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
        var existingByKey = Dictionary(uniqueKeysWithValues: existingRows.map { ($0.compositeKey, $0) })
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
        let encoder = KotoTVDateCoding.makeEncoder()
        let now = Date.now
        let pruneCutoff = now.addingTimeInterval(-86_400)

        let existingDescriptor = FetchDescriptor<CachedProgramRecord>(
            predicate: #Predicate {
                $0.serverKey == serverKey
                    && $0.startAt < windowEnd
                    && $0.endAt > windowStart
            },
        )
        let existingRows = (try? modelContext.fetch(existingDescriptor)) ?? []
        var existingByKey = Dictionary(uniqueKeysWithValues: existingRows.map { ($0.compositeKey, $0) })

        for program in programs where program.endAt >= pruneCutoff {
            guard let data = try? encoder.encode(program) else { continue }
            let key = "\(serverKey)|\(program.id)"
            if let existing = existingByKey.removeValue(forKey: key) {
                existing.channelId = program.channelId
                existing.startAt = program.startAt
                existing.endAt = program.endAt
                existing.payload = data
                existing.fetchedAt = now
            } else {
                modelContext.insert(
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
            modelContext.delete(obsolete)
        }

        saveContextQuietly()
        pruneExpiredPrograms(serverKey: serverKey, olderThan: pruneCutoff)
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

    public func stats(serverKey: String) -> CacheStats {
        let channels = (try? modelContext.fetch(
            FetchDescriptor<CachedChannelRecord>(predicate: #Predicate { $0.serverKey == serverKey }),
        )) ?? []
        let programs = (try? modelContext.fetch(
            FetchDescriptor<CachedProgramRecord>(predicate: #Predicate { $0.serverKey == serverKey }),
        )) ?? []
        let recordings = (try? modelContext.fetch(
            FetchDescriptor<CachedRecordingRecord>(predicate: #Predicate { $0.serverKey == serverKey }),
        )) ?? []
        let schedules = (try? modelContext.fetch(
            FetchDescriptor<CachedScheduleRecord>(predicate: #Predicate { $0.serverKey == serverKey }),
        )) ?? []

        let totalBytes =
            channels.reduce(Int64(0)) { $0 + Int64($1.payload.count) }
                + programs.reduce(Int64(0)) { $0 + Int64($1.payload.count) }
                + recordings.reduce(Int64(0)) { $0 + Int64($1.payload.count) }
                + schedules.reduce(Int64(0)) { $0 + Int64($1.payload.count) }

        return CacheStats(totalBytes: totalBytes)
    }

    public func clearAll(serverKey: String) {
        try? modelContext.delete(model: CachedChannelRecord.self, where: #Predicate { $0.serverKey == serverKey })
        try? modelContext.delete(model: CachedProgramRecord.self, where: #Predicate { $0.serverKey == serverKey })
        try? modelContext.delete(model: CachedRecordingRecord.self, where: #Predicate { $0.serverKey == serverKey })
        try? modelContext.delete(model: CachedScheduleRecord.self, where: #Predicate { $0.serverKey == serverKey })
        saveContextQuietly()
    }

    // MARK: - Private Helpers

    private func syncRecordingRows(
        _ recordings: [Recording],
        serverKey: String,
        encoder: JSONEncoder,
        now: Date,
    ) {
        let desc = FetchDescriptor<CachedRecordingRecord>(predicate: #Predicate { $0.serverKey == serverKey })
        var existingByKey = Dictionary(
            uniqueKeysWithValues: ((try? modelContext.fetch(desc)) ?? []).map { ($0.compositeKey, $0) },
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
            uniqueKeysWithValues: ((try? modelContext.fetch(desc)) ?? []).map { ($0.compositeKey, $0) },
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

    private func pruneExpiredPrograms(serverKey: String, olderThan cutoff: Date) {
        try? modelContext.delete(
            model: CachedProgramRecord.self,
            where: #Predicate { $0.serverKey == serverKey && $0.endAt < cutoff },
        )
    }

    private func saveContextQuietly() {
        do {
            try modelContext.save()
        } catch {
            AppLogger.warning("SwiftData cache save failed: \(error.localizedDescription)")
        }
    }
}
