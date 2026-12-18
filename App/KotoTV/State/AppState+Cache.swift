import Foundation
import KotoTVCore

/// Stale-while-revalidate SwiftData cache integration for `AppState`.
extension AppState {
    var cacheServerKey: String {
        if settings.isDemoMode {
            return "demo"
        }
        return client.endpoint.baseURL.absoluteString.lowercased()
    }

    /// Immediately restores channels, recordings, and schedules from SwiftData before network sync completes.
    func hydrateFromCache() async {
        let key = cacheServerKey
        async let cachedChannels = cacheStore.loadChannels(serverKey: key)
        async let cachedRecordings = cacheStore.loadRecordings(serverKey: key)

        let (loadedChannels, loadedRecordings) = await (cachedChannels, cachedRecordings)
        if channels.isEmpty && !loadedChannels.isEmpty {
            channels = loadedChannels
        }
        if recordings.isEmpty && !loadedRecordings.recordings.isEmpty {
            recordings = loadedRecordings.recordings
        }
        if schedules.isEmpty && !loadedRecordings.schedules.isEmpty {
            schedules = loadedRecordings.schedules
        }
        await refreshCacheStats()
    }

    func loadCachedPrograms(startAt: Date, endAt: Date) async -> [Program] {
        await cacheStore.loadPrograms(serverKey: cacheServerKey, startAt: startAt, endAt: endAt)
    }

    func saveCachedPrograms(_ programs: [Program], startAt: Date, endAt: Date) async {
        let key = cacheServerKey
        await cacheStore.savePrograms(programs, serverKey: key, windowStart: startAt, windowEnd: endAt)
        await refreshCacheStats()
    }

    func refreshCacheStats() async {
        async let storeStats = cacheStore.stats(serverKey: cacheServerKey)
        async let imageBytes = KotoTVImageCache.diskCacheSize()
        let (store, images) = await (storeStats, imageBytes)
        cacheStats = CacheStats(totalBytes: store.totalBytes + images)
    }

    func clearLocalCache() async {
        let key = cacheServerKey
        await cacheStore.clearAll(serverKey: key)
        await KotoTVImageCache.clearAll()
        await refreshCacheStats()
    }
}
