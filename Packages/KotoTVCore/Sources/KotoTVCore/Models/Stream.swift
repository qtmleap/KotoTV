import Foundation

public enum StreamCodec: String, Codable, CaseIterable, Sendable, Identifiable, Hashable {
    case avc
    case hevc

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
            case .avc: "H.264 (AVC)"
            case .hevc: "H.265 (HEVC)"
        }
    }

    public var shortName: String {
        switch self {
            case .avc: "AVC"
            case .hevc: "HEVC"
        }
    }
}

public enum StreamQuality: String, Codable, CaseIterable, Sendable, Identifiable, Hashable {
    case low
    case mid
    case high

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
            case .low: String(localized: "480p (省通信)", bundle: .module)
            case .mid: String(localized: "720p (標準)", bundle: .module)
            case .high: String(localized: "1080p (高画質)", bundle: .module)
        }
    }

    public var shortName: String {
        switch self {
            case .low: "480p"
            case .mid: "720p"
            case .high: "1080p"
        }
    }

    public var targetBitrateKbps: Int {
        switch self {
            case .low: 1500
            case .mid: 3000
            case .high: 6000
        }
    }
}

public enum StreamHardwareAccel: String, Codable, Sendable, Hashable {
    case none
    case nvenc
    case qsv
    case vaapi

    public var displayName: String {
        switch self {
            case .none: "CPU"
            case .nvenc: "NVENC"
            case .qsv: "QSV"
            case .vaapi: "VAAPI"
        }
    }
}

public struct StartStreamRequest: Codable, Sendable, Equatable {
    public let codec: StreamCodec
    public let quality: StreamQuality

    public init(codec: StreamCodec, quality: StreamQuality) {
        self.codec = codec
        self.quality = quality
    }
}

public struct StartStreamResponse: Codable, Sendable, Equatable {
    public let sessionId: String
    public let playlistUrl: String

    public init(sessionId: String, playlistUrl: String) {
        self.sessionId = sessionId
        self.playlistUrl = playlistUrl
    }
}

public struct StreamInfo: Codable, Sendable, Equatable {
    public let codec: StreamCodec
    public let resolution: String
    public let bitrate: Int
    public let fps: Double
    public let hwAccel: StreamHardwareAccel
    public let viewerCount: Int
    public let droppedFrames: Int
    public let bufferSec: Double

    public init(
        codec: StreamCodec,
        resolution: String,
        bitrate: Int,
        fps: Double,
        hwAccel: StreamHardwareAccel,
        viewerCount: Int,
        droppedFrames: Int,
        bufferSec: Double,
    ) {
        self.codec = codec
        self.resolution = resolution
        self.bitrate = bitrate
        self.fps = fps
        self.hwAccel = hwAccel
        self.viewerCount = viewerCount
        self.droppedFrames = droppedFrames
        self.bufferSec = bufferSec
    }

    public func withClientBuffer(_ seconds: Double) -> StreamInfo {
        StreamInfo(
            codec: codec,
            resolution: resolution,
            bitrate: bitrate,
            fps: fps,
            hwAccel: hwAccel,
            viewerCount: viewerCount,
            droppedFrames: droppedFrames,
            bufferSec: max(0, seconds),
        )
    }
}
