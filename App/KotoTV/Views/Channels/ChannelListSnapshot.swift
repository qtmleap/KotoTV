import KotoTVCore
import SwiftUI

/// Derived view data for `ChannelListView`, computed once per `body` evaluation.
struct ChannelListSnapshot {
    let availableTypes: [ChannelType]
    let filtered: [Channel]
    let grouped: [(type: ChannelType, channels: [Channel])]

    init(channels: [Channel], selectedType: ChannelType?, searchText: String) {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let presentTypes = Set(channels.map(\.type))
        availableTypes = ChannelType.allCases.filter { presentTypes.contains($0) }

        let filteredChannels = channels.filter { channel in
            if let selectedType, channel.type != selectedType { return false }
            if query.isEmpty { return true }
            return channel.name.localizedCaseInsensitiveContains(query)
                || (channel.currentProgram?.title.localizedCaseInsensitiveContains(query) ?? false)
                || (channel.nextProgram?.title.localizedCaseInsensitiveContains(query) ?? false)
                || channel.displayChannelNumber.localizedCaseInsensitiveContains(query)
        }
        filtered = filteredChannels

        let byType = Dictionary(grouping: filteredChannels, by: \.type)
        grouped = ChannelType.allCases.compactMap { type in
            guard let items = byType[type], !items.isEmpty else { return nil }
            return (type, items)
        }
    }

    /// Seconds to wait before the next channel refresh: until the earliest current program ends, clamped to 15...60s.
    static func nextRefreshDelay(channels: [Channel], now: Date = .now) -> Duration {
        let nextEnd = channels.compactMap { $0.currentProgram?.endAt }.min()
        let seconds = nextEnd.map { $0.timeIntervalSince(now) } ?? 60
        return .seconds(min(max(seconds, 15), 60))
    }
}
