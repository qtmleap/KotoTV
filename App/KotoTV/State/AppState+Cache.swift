import Foundation
import KotoTVCore

/// Stale-while-revalidate SwiftData cache integration and single-flight network sync for `AppState`.
extension AppState {
    var cacheServerKey: String {
        if settings.isDemoMode {
            return "demo"
        }
        return client.endpoint.baseURL.absoluteString.lowercased()
    }

    /// Launch / server-switch sync: the SwiftData hydrate and the network refresh run concurrently, and
    /// hydrate only fills collections the network hasn't populated yet.
    /// - Parameter includeHealth: `false` defers `/api/health` until the health screen is shown (iPhone).
    func startSession(includeHealth: Bool = true) async {
        if !isListeningForRecordingEvents {
            startRecordingEventListener()
        }
        async let hydrate: Void = hydrateFromCache()
        async let refresh: Void = refreshAll(includeHealth: includeHealth)
        _ = await (hydrate, refresh)
    }

    /// Restores channels, recordings, and schedules from SwiftData (decoded on the cache actor) without
    /// overriding anything the network already delivered for the current client.
    func hydrateFromCache() async {
        let key = cacheServerKey
        let generation = clientGeneration
        let store = cacheStore
        async let cachedChannels = store.loadChannels(serverKey: key)
        async let cachedRecordings = store.loadRecordings(serverKey: key)

        let (loadedChannels, loadedRecordings) = await (cachedChannels, cachedRecordings)
        guard generation == clientGeneration else { return }
        if channelsFetchedGeneration != generation, channels.isEmpty, !loadedChannels.isEmpty {
            channels = loadedChannels
        }
        guard recordingsFetchedGeneration != generation else { return }
        if recordings.isEmpty, !loadedRecordings.recordings.isEmpty {
            recordings = loadedRecordings.recordings
        }
        if schedules.isEmpty, !loadedRecordings.schedules.isEmpty {
            schedules = loadedRecordings.schedules
        }
    }

    // MARK: - Single-flight Network Refresh

    /// Concurrent callers share one in-flight request. `silent` refreshes (SSE, background) never toggle
    /// `isLoadingChannels`. The cache is only rewritten when the channel list actually changed.
    func refreshChannels(silent: Bool = false) async {
        if let inFlight = channelsRefreshTask {
            await inFlight.value
            return
        }
        let generation = clientGeneration
        let task = Task { await self.performChannelsRefresh(silent: silent, generation: generation) }
        channelsRefreshTask = task
        await task.value
    }

    /// Same single-flight / silent / change-detection semantics as `refreshChannels(silent:)`.
    func refreshRecordings(silent: Bool = false) async {
        if let inFlight = recordingsRefreshTask {
            await inFlight.value
            return
        }
        let generation = clientGeneration
        let task = Task { await self.performRecordingsRefresh(silent: silent, generation: generation) }
        recordingsRefreshTask = task
        await task.value
    }

    private func performChannelsRefresh(silent: Bool, generation: Int) async {
        defer {
            if generation == clientGeneration { channelsRefreshTask = nil }
        }
        let key = cacheServerKey
        if !silent {
            isLoadingChannels = true
            channelsError = nil
        }
        do {
            let response = try await client.fetchChannels(type: nil)
            guard generation == clientGeneration else { return }
            let fetched = response.channels
            let changed = fetched != channels
            if changed {
                channels = fetched
            }
            channelsUpdatedAt = response.updatedAt
            channelsFetchedGeneration = generation
            channelsError = nil
            isLoadingChannels = false
            if changed {
                enqueueCacheWrite { await $0.saveChannels(fetched, serverKey: key) }
            }
        } catch {
            guard generation == clientGeneration else { return }
            isLoadingChannels = false
            channelsError = error.localizedDescription
        }
    }

    private func performRecordingsRefresh(silent: Bool, generation: Int) async {
        defer {
            if generation == clientGeneration { recordingsRefreshTask = nil }
        }
        let key = cacheServerKey
        if !silent {
            isLoadingRecordings = true
            recordingsError = nil
        }
        do {
            let response = try await client.fetchRecordings()
            guard generation == clientGeneration else { return }
            let changed = response.recordings != recordings || response.schedules != schedules
            if changed {
                recordings = response.recordings
                schedules = response.schedules
            }
            recordingsFetchedGeneration = generation
            recordingsError = nil
            isLoadingRecordings = false
            if changed {
                enqueueCacheWrite { await $0.saveRecordings(response, serverKey: key) }
            }
        } catch {
            guard generation == clientGeneration else { return }
            isLoadingRecordings = false
            recordingsError = error.localizedDescription
        }
    }

    // MARK: - Cache I/O

    /// Fire-and-forget SwiftData write at utility priority, off the main actor. Writes are chained so
    /// they land in submission order (a later list can never be overwritten by an earlier one).
    @discardableResult
    func enqueueCacheWrite(
        _ operation: @escaping @Sendable (KotoTVCacheStore) async -> Void,
    ) -> Task<Void, Never> {
        let previous = cacheWriteTask
        let store = cacheStore
        let task = Task.detached(priority: .utility) {
            await previous?.value
            await operation(store)
        }
        cacheWriteTask = task
        return task
    }

    func loadCachedPrograms(startAt: Date, endAt: Date) async -> [Program] {
        await cacheStore.loadPrograms(serverKey: cacheServerKey, startAt: startAt, endAt: endAt)
    }

    /// Queues the EPG window write and returns immediately; the UI never waits on SwiftData.
    func saveCachedPrograms(_ programs: [Program], startAt: Date, endAt: Date) async {
        let key = cacheServerKey
        enqueueCacheWrite { await $0.savePrograms(programs, serverKey: key, windowStart: startAt, windowEnd: endAt) }
    }

    /// Computes the (file-size based) cache footprint. Only call from Settings or after clearing.
    func refreshCacheStats() async {
        async let storeStats = cacheStore.stats(serverKey: cacheServerKey)
        async let imageBytes = KotoTVImageCache.diskCacheSize()
        let (store, images) = await (storeStats, imageBytes)
        cacheStats = CacheStats(totalBytes: store.totalBytes + images)
    }

    func clearLocalCache() async {
        let key = cacheServerKey
        // Runs after any queued writes so a pending save can't resurrect cleared rows.
        await enqueueCacheWrite { await $0.clearAll(serverKey: key) }.value
        await KotoTVImageCache.clearAll()
        await refreshCacheStats()
    }
}
