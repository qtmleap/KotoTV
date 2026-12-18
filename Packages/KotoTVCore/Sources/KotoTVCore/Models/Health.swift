import Foundation

public enum HealthLevel: String, Codable, Sendable, Hashable {
    case ok
    case warn
    case err

    public var displayName: String {
        switch self {
            case .ok: String(localized: "正常", bundle: .module)
            case .warn: String(localized: "注意", bundle: .module)
            case .err: String(localized: "異常", bundle: .module)
        }
    }
}

public struct SubsystemStatus: Codable, Sendable, Equatable {
    public let status: HealthLevel
    public let detail: String

    public init(status: HealthLevel, detail: String) {
        self.status = status
        self.detail = detail
    }
}

public struct VersionedSubsystemStatus: Codable, Sendable, Equatable {
    public let status: HealthLevel
    public let detail: String
    public let version: String?

    public init(status: HealthLevel, detail: String, version: String?) {
        self.status = status
        self.detail = detail
        self.version = version
    }
}

public struct TunerDevice: Codable, Sendable, Identifiable, Equatable {
    public var id: String { name }
    public let name: String
    public let types: [String]
    public let command: String?
    public let isFree: Bool

    public init(name: String, types: [String], command: String?, isFree: Bool) {
        self.name = name
        self.types = types
        self.command = command
        self.isFree = isFree
    }
}

public struct TunersStatus: Codable, Sendable, Equatable {
    public let status: HealthLevel
    public let detail: String
    public let devices: [TunerDevice]

    public init(status: HealthLevel, detail: String, devices: [TunerDevice]) {
        self.status = status
        self.detail = detail
        self.devices = devices
    }
}

public struct DiskBreakdown: Codable, Sendable, Equatable {
    public let recordings: Int64
    public let hlsTmpfs: Int64
    public let free: Int64
    public let total: Int64

    public init(recordings: Int64, hlsTmpfs: Int64, free: Int64, total: Int64) {
        self.recordings = recordings
        self.hlsTmpfs = hlsTmpfs
        self.free = free
        self.total = total
    }

    public var usedFraction: Double {
        guard total > 0 else { return 0 }
        let used = max(0, total - free)
        return min(max(Double(used) / Double(total), 0), 1)
    }
}

public struct DiskStatus: Codable, Sendable, Equatable {
    public let status: HealthLevel
    public let detail: String
    public let breakdown: DiskBreakdown

    public init(status: HealthLevel, detail: String, breakdown: DiskBreakdown) {
        self.status = status
        self.detail = detail
        self.breakdown = breakdown
    }
}

public struct RuntimeStatus: Codable, Sendable, Equatable {
    public let name: String
    public let version: String

    public init(name: String, version: String) {
        self.name = name
        self.version = version
    }
}

public struct HealthResponse: Codable, Sendable, Equatable {
    public let mirakc: VersionedSubsystemStatus
    public let postgres: VersionedSubsystemStatus
    public let ffmpeg: SubsystemStatus
    public let tuners: TunersStatus
    public let disk: DiskStatus
    public let runtime: RuntimeStatus

    public init(
        mirakc: VersionedSubsystemStatus,
        postgres: VersionedSubsystemStatus,
        ffmpeg: SubsystemStatus,
        tuners: TunersStatus,
        disk: DiskStatus,
        runtime: RuntimeStatus,
    ) {
        self.mirakc = mirakc
        self.postgres = postgres
        self.ffmpeg = ffmpeg
        self.tuners = tuners
        self.disk = disk
        self.runtime = runtime
    }

    public var overallLevel: HealthLevel {
        let levels = [mirakc.status, postgres.status, ffmpeg.status, tuners.status, disk.status]
        if levels.contains(.err) { return .err }
        if levels.contains(.warn) { return .warn }
        return .ok
    }
}

public enum LogSubsystem: String, Codable, CaseIterable, Sendable, Identifiable {
    case mirakc
    case postgres
    case ffmpeg
    case tuners

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
            case .mirakc: "mirakc"
            case .postgres: "PostgreSQL"
            case .ffmpeg: "FFmpeg"
            case .tuners: String(localized: "チューナー", bundle: .module)
        }
    }
}

public struct LogLine: Codable, Sendable, Identifiable, Equatable {
    public var id: String { "\(ts)-\(level)-\(message.hashValue)" }
    public let ts: String
    public let level: String
    public let message: String

    public init(ts: String, level: String, message: String) {
        self.ts = ts
        self.level = level
        self.message = message
    }
}

public struct HealthLogsResponse: Codable, Sendable, Equatable {
    public let lines: [LogLine]

    public init(lines: [LogLine]) {
        self.lines = lines
    }
}

public struct ServerStatusResponse: Codable, Sendable, Equatable {
    public let status: String
    public let timestamp: Date

    public init(status: String, timestamp: Date) {
        self.status = status
        self.timestamp = timestamp
    }
}

public struct ServerVersionResponse: Codable, Sendable, Equatable {
    public let version: String

    public init(version: String) {
        self.version = version
    }
}
