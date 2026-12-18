import Foundation

public enum ChannelType: String, Codable, CaseIterable, Sendable, Identifiable, Hashable {
    case gr = "GR"
    case bs = "BS"
    case cs = "CS"
    case sky = "SKY"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
            case .gr: String(localized: "地デジ", bundle: .module)
            case .bs: "BS"
            case .cs: "CS"
            case .sky: String(localized: "スカパー", bundle: .module)
        }
    }

    public var shortLabel: String {
        switch self {
            case .gr: String(localized: "地デジ", bundle: .module)
            case .bs: "BS"
            case .cs: "CS"
            case .sky: "SKY"
        }
    }
}

public struct ProgramSummary: Codable, Sendable, Identifiable, Hashable {
    public let id: String
    public let title: String
    public let startAt: Date
    public let endAt: Date
    public let synopsis: String?

    public init(
        id: String,
        title: String,
        startAt: Date,
        endAt: Date,
        synopsis: String? = nil,
    ) {
        self.id = id
        self.title = title
        self.startAt = startAt
        self.endAt = endAt
        self.synopsis = synopsis
    }

    public func progress(at now: Date = .now) -> Double {
        let total = endAt.timeIntervalSince(startAt)
        guard total > 0 else { return 0 }
        let elapsed = now.timeIntervalSince(startAt)
        return min(max(elapsed / total, 0), 1)
    }

    public func remainingMinutes(at now: Date = .now) -> Int {
        max(0, Int(ceil(endAt.timeIntervalSince(now) / 60)))
    }
}

public struct Channel: Codable, Sendable, Identifiable, Hashable {
    public let id: String
    public let type: ChannelType
    public let serviceId: Int
    public let networkId: Int
    public let name: String
    public let channelNumber: String
    public let hasLogo: Bool
    public let currentProgram: ProgramSummary?
    public let nextProgram: ProgramSummary?

    public init(
        id: String,
        type: ChannelType,
        serviceId: Int,
        networkId: Int,
        name: String,
        channelNumber: String,
        hasLogo: Bool,
        currentProgram: ProgramSummary?,
        nextProgram: ProgramSummary?,
    ) {
        self.id = id
        self.type = type
        self.serviceId = serviceId
        self.networkId = networkId
        self.name = name
        self.channelNumber = channelNumber
        self.hasLogo = hasLogo
        self.currentProgram = currentProgram
        self.nextProgram = nextProgram
    }

    public var displayChannelNumber: String {
        let trimmed = channelNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty, trimmed.allSatisfy(\.isNumber) {
            return trimmed
        }
        if type == .bs {
            return String(format: "%03d", serviceId % 1000)
        }
        if !trimmed.isEmpty, trimmed.count <= 4 {
            return trimmed
        }
        return String(format: "%03d", serviceId % 1000)
    }
}

public struct ChannelListResponse: Codable, Sendable, Equatable {
    public let channels: [Channel]
    public let updatedAt: Date

    public init(channels: [Channel], updatedAt: Date) {
        self.channels = channels
        self.updatedAt = updatedAt
    }
}
