import Foundation
import KotoTVCore
import Observation

enum EPGDisplayStyle: String, CaseIterable, Identifiable, Sendable {
    case timeline
    case grid2D

    var id: String { rawValue }

    var shortName: String {
        switch self {
            case .timeline: String(localized: "タイムライン")
            case .grid2D: String(localized: "2Dグリッド")
        }
    }

    init(storedValue: String?) {
        switch storedValue {
            case Self.grid2D.rawValue:
                self = .grid2D
            default:
                self = .timeline
        }
    }
}

@MainActor
@Observable
final class AppSettings {
    private enum Keys {
        static let serverURL = "kototv.serverURL"
        static let isDemoMode = "kototv.isDemoMode"
        static let hasCompletedSetup = "kototv.hasCompletedSetup"
        static let preferredCodec = "kototv.preferredCodec"
        static let preferredQuality = "kototv.preferredQuality"
        static let epgDisplayStyle = "kototv.epgDisplayStyle"
        static let preferChannelGrid = "kototv.preferChannelGrid"
        static let autoPlayOnLaunch = "kototv.autoPlayOnLaunch"
        static let showDiagnosticsOverlay = "kototv.showDiagnosticsOverlay"
        static let recentChannelIds = "kototv.recentChannelIds"
    }

    private let defaults: UserDefaults

    var serverURLString: String {
        didSet { defaults.set(serverURLString, forKey: Keys.serverURL) }
    }

    var isDemoMode: Bool {
        didSet { defaults.set(isDemoMode, forKey: Keys.isDemoMode) }
    }

    var hasCompletedSetup: Bool {
        didSet { defaults.set(hasCompletedSetup, forKey: Keys.hasCompletedSetup) }
    }

    var preferredCodec: StreamCodec {
        didSet { defaults.set(preferredCodec.rawValue, forKey: Keys.preferredCodec) }
    }

    var preferredQuality: StreamQuality {
        didSet { defaults.set(preferredQuality.rawValue, forKey: Keys.preferredQuality) }
    }

    var epgDisplayStyle: EPGDisplayStyle {
        didSet { defaults.set(epgDisplayStyle.rawValue, forKey: Keys.epgDisplayStyle) }
    }

    var preferChannelGrid: Bool {
        didSet { defaults.set(preferChannelGrid, forKey: Keys.preferChannelGrid) }
    }

    var autoPlayOnLaunch: Bool {
        didSet { defaults.set(autoPlayOnLaunch, forKey: Keys.autoPlayOnLaunch) }
    }

    var showDiagnosticsOverlay: Bool {
        didSet { defaults.set(showDiagnosticsOverlay, forKey: Keys.showDiagnosticsOverlay) }
    }

    var recentChannelIds: [String] {
        didSet { defaults.set(recentChannelIds, forKey: Keys.recentChannelIds) }
    }

    var endpoint: ServerEndpoint? {
        ServerEndpoint(rawString: serverURLString)
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        serverURLString = defaults.string(forKey: Keys.serverURL) ?? "http://kototv.local:11575"
        isDemoMode = defaults.bool(forKey: Keys.isDemoMode)
        hasCompletedSetup = defaults.bool(forKey: Keys.hasCompletedSetup)
        preferredCodec = defaults.string(forKey: Keys.preferredCodec).flatMap(StreamCodec.init) ?? .hevc
        preferredQuality = defaults.string(forKey: Keys.preferredQuality).flatMap(StreamQuality.init) ?? .high
        epgDisplayStyle = EPGDisplayStyle(storedValue: defaults.string(forKey: Keys.epgDisplayStyle))
        preferChannelGrid = defaults.bool(forKey: Keys.preferChannelGrid)
        autoPlayOnLaunch = defaults.object(forKey: Keys.autoPlayOnLaunch) as? Bool ?? false
        showDiagnosticsOverlay = defaults.bool(forKey: Keys.showDiagnosticsOverlay)
        recentChannelIds = defaults.stringArray(forKey: Keys.recentChannelIds) ?? []
    }

    func recordRecentChannel(_ channelId: String) {
        var updated = recentChannelIds.filter { $0 != channelId }
        updated.insert(channelId, at: 0)
        recentChannelIds = Array(updated.prefix(8))
    }
}
