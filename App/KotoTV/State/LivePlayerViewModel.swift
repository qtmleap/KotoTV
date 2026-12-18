import AVFoundation
import Foundation
import KotoTVCore
import Observation

@MainActor
@Observable
final class LivePlayerViewModel {
    enum PlaybackState: Equatable {
        case idle
        case starting
        case playing
        case failed(String)
    }

    /// Created lazily so throwaway view-models (SwiftUI re-running `State(initialValue:)`) stay cheap.
    @ObservationIgnored lazy var player: AVPlayer = {
        let player = AVPlayer()
        player.automaticallyWaitsToMinimizeStalling = true
        return player
    }()

    var currentChannel: Channel
    var codec: StreamCodec
    var quality: StreamQuality
    var state: PlaybackState = .idle
    var streamInfo: StreamInfo?
    var isMuted = false
    var isPaused = false
    /// True while AVPlayer is waiting to play at the requested rate (initial buffering / stall).
    var isBuffering = false

    /// Spinner should be visible while (re)starting or while the player is stalled.
    var showsLoading: Bool {
        state == .starting || (state == .playing && isBuffering)
    }

    private let client: any KotoTVClientProtocol
    private var activeSessionId: String?
    private var pendingRelease: Task<Void, Never>?
    private var startTask: Task<Void, Never>?
    private var sseTask: Task<Void, Never>?
    private var statusObservation: NSKeyValueObservation?
    private var timeControlObservation: NSKeyValueObservation?
    private var diagnosticsEnabled = false
    private var isAudioSessionActive = false

    private static let zapDebounce: Duration = .milliseconds(280)

    init(
        channel: Channel,
        client: any KotoTVClientProtocol,
        codec: StreamCodec,
        quality: StreamQuality,
    ) {
        currentChannel = channel
        self.client = client
        self.codec = codec
        self.quality = quality
    }

    func start() {
        launch(debounce: nil)
    }

    func switchChannel(_ channel: Channel) {
        guard channel.id != currentChannel.id || state != .playing else { return }
        currentChannel = channel
        launch(debounce: Self.zapDebounce)
    }

    func updateStreamProfile(codec newCodec: StreamCodec, quality newQuality: StreamQuality) {
        guard codec != newCodec || quality != newQuality else { return }
        codec = newCodec
        quality = newQuality
        launch(debounce: nil)
    }

    func togglePlayPause() {
        if isPaused {
            player.play()
            isPaused = false
        } else {
            player.pause()
            isPaused = true
        }
    }

    func toggleMute() {
        isMuted.toggle()
        player.isMuted = isMuted
    }

    /// Diagnostics SSE is only connected while the overlay is visible.
    func setDiagnosticsEnabled(_ enabled: Bool) {
        guard diagnosticsEnabled != enabled else { return }
        diagnosticsEnabled = enabled
        if enabled {
            if let sessionId = activeSessionId {
                listenStreamDiagnostics(sessionId: sessionId)
            }
        } else {
            sseTask?.cancel()
            sseTask = nil
            streamInfo = nil
        }
    }

    func stopAndRelease() {
        startTask?.cancel()
        sseTask?.cancel()
        sseTask = nil
        statusObservation?.invalidate()
        statusObservation = nil
        timeControlObservation?.invalidate()
        timeControlObservation = nil
        player.pause()
        player.replaceCurrentItem(with: nil)

        if let sessionId = activeSessionId {
            activeSessionId = nil
            let clientToRelease = client
            Task.detached {
                try? await clientToRelease.releaseStream(sessionId: sessionId)
            }
        }
        state = .idle
        isBuffering = false
        streamInfo = nil
        if isAudioSessionActive {
            isAudioSessionActive = false
            PlayerAudioSession.deactivate()
        }
    }

    // MARK: - Internal Stream Lifecycle

    private func launch(debounce: Duration?) {
        if !isAudioSessionActive {
            isAudioSessionActive = PlayerAudioSession.activate()
        }
        observeTimeControlStatus()

        let targetChannel = currentChannel
        let targetCodec = codec
        let targetQuality = quality

        startTask?.cancel()
        // Stale callbacks from the outgoing item must not overwrite the new state.
        statusObservation?.invalidate()
        statusObservation = nil
        state = .starting

        startTask = Task { [weak self] in
            if let debounce {
                do {
                    try await Task.sleep(for: debounce)
                    try Task.checkCancellation()
                } catch {
                    return
                }
            }
            guard let self else { return }
            await bootStream(channel: targetChannel, codec: targetCodec, quality: targetQuality)
        }
    }

    private func bootStream(channel: Channel, codec: StreamCodec, quality: StreamQuality) async {
        // Keep the last video frame on screen (no `replaceCurrentItem(nil)`); only silence the old stream.
        sseTask?.cancel()
        sseTask = nil
        player.pause()
        detachCurrentSession()
        state = .starting
        streamInfo = nil
        isPaused = false

        do {
            try Task.checkCancellation()
            let response = try await startLiveStreamRetryingOnTunerShortage(
                channelId: channel.id,
                codec: codec,
                quality: quality,
            )
            if Task.isCancelled {
                try? await client.releaseStream(sessionId: response.sessionId)
                return
            }

            activeSessionId = response.sessionId

            guard let playlistURL = client.resolveMediaURL(response.playlistUrl) else {
                state = .failed(String(localized: "プレイリストURLを解決できませんでした。"))
                return
            }

            let asset = AVURLAsset(url: playlistURL)
            let item = AVPlayerItem(asset: asset)
            item.preferredForwardBufferDuration = 4.0
            observeStatus(of: item)

            player.replaceCurrentItem(with: item)
            player.isMuted = isMuted
            player.play()
            state = .playing

            if diagnosticsEnabled {
                listenStreamDiagnostics(sessionId: response.sessionId)
            }
        } catch {
            if !Task.isCancelled {
                state = .failed(error.localizedDescription)
            }
        }
    }

    /// Releases the previous server session in the background (fire-and-forget) so the new start request
    /// does not wait on the DELETE round trip.
    private func detachCurrentSession() {
        guard let oldSession = activeSessionId else { return }
        activeSessionId = nil
        let clientToRelease = client
        pendingRelease = Task.detached {
            try? await clientToRelease.releaseStream(sessionId: oldSession)
        }
    }

    /// If the server rejects the new session (e.g. no free tuner while the old session is still being torn down),
    /// wait for the pending release to complete and retry once.
    private func startLiveStreamRetryingOnTunerShortage(
        channelId: String,
        codec: StreamCodec,
        quality: StreamQuality,
    ) async throws -> StartStreamResponse {
        do {
            let response = try await client.startLiveStream(channelId: channelId, codec: codec, quality: quality)
            pendingRelease = nil
            return response
        } catch let error where pendingRelease != nil && Self.isTunerShortage(error) {
            await pendingRelease?.value
            pendingRelease = nil
            try Task.checkCancellation()
            return try await client.startLiveStream(channelId: channelId, codec: codec, quality: quality)
        }
    }

    private static func isTunerShortage(_ error: any Error) -> Bool {
        guard let apiError = error as? KotoTVAPIError else { return false }
        switch apiError {
            case .streamUnavailable:
                return true
            case let .httpStatus(code, message):
                if [409, 423, 429, 500, 503].contains(code) { return true }
                let lowered = message?.lowercased() ?? ""
                return lowered.contains("tuner") || lowered.contains("チューナー")
            default:
                return false
        }
    }

    private func observeStatus(of item: AVPlayerItem) {
        statusObservation?.invalidate()
        statusObservation = item.observe(\.status, options: [.new]) { [weak self] observedItem, _ in
            let status = observedItem.status
            let failureMessage = observedItem.error?.localizedDescription
            let itemId = ObjectIdentifier(observedItem)
            Task { @MainActor [weak self] in
                guard let self, player.currentItem.map(ObjectIdentifier.init) == itemId else { return }
                switch status {
                    case .readyToPlay:
                        state = .playing
                    case .failed:
                        state = .failed(failureMessage ?? String(localized: "HLSの再生に失敗しました。"))
                    case .unknown:
                        break
                    @unknown default:
                        break
                }
            }
        }
    }

    private func observeTimeControlStatus() {
        guard timeControlObservation == nil else { return }
        timeControlObservation = player.observe(\.timeControlStatus, options: [.initial, .new]) { [weak self] observed, _ in
            let waiting = observed.timeControlStatus == .waitingToPlayAtSpecifiedRate
            Task { @MainActor [weak self] in
                guard let self, isBuffering != waiting else { return }
                isBuffering = waiting
            }
        }
    }

    private func listenStreamDiagnostics(sessionId: String) {
        sseTask?.cancel()
        let activeClient = client
        sseTask = Task { [weak self] in
            do {
                for try await info in activeClient.streamInfoEvents(sessionId: sessionId) {
                    if Task.isCancelled { break }
                    guard let self else { return }
                    streamInfo = info.withClientBuffer(currentBufferSeconds())
                }
            } catch {
                // Stream diagnostics are best-effort; never interrupt video playback.
            }
        }
    }

    private func currentBufferSeconds() -> Double {
        guard let item = player.currentItem,
              let range = item.loadedTimeRanges.last?.timeRangeValue
        else {
            return 0
        }
        let current = item.currentTime().seconds
        let loadedEnd = (range.start + range.duration).seconds
        guard current.isFinite, loadedEnd.isFinite else { return 0 }
        return max(0, loadedEnd - current)
    }
}
