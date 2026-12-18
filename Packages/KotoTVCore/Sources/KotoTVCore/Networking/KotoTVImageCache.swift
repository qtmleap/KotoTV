import Foundation
import Kingfisher

/// Configures Kingfisher (MIT) memory and disk caches safely across iOS, iPadOS, tvOS, and macOS.
public enum KotoTVImageCache {
    private static let lock = NSLock()
    private nonisolated(unsafe) static var didConfigure = false

    public static func configure() {
        lock.lock()
        defer { lock.unlock() }
        guard !didConfigure else { return }
        didConfigure = true

        let cache = ImageCache.default
        cache.memoryStorage.config.totalCostLimit = 96 * 1_024 * 1_024
        cache.memoryStorage.config.countLimit = 120
        cache.diskStorage.config.sizeLimit = 256 * 1_024 * 1_024
        cache.diskStorage.config.expiration = .days(7)

        let downloader = ImageDownloader.default
        downloader.downloadTimeout = 15
    }

    public static func diskCacheSize() async -> Int64 {
        let size = try? await ImageCache.default.diskStorageSize
        return Int64(size ?? 0)
    }

    public static func clearAll() async {
        ImageCache.default.clearMemoryCache()
        await ImageCache.default.clearDiskCache()
    }
}
