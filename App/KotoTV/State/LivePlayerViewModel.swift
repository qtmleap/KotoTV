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

    let player = AVPlayer()

    var currentChannel: Channel
    var codec: StreamCodec
    var quality: StreamQuality
    var state: PlaybackState = .idle
    var streamInfo: StreamInfo?
    var isMuted = false
    var isPaused = false

    private let client: any KotoTVClientProtocol
    private var activeSessionId: String?
    private var startTask: Task<Void, Never>?
    private var sseTask: Task<Void, Never>?
    private var bufferTimerTask: Task<Void, Never>?
    private var statusObservation: NSKeyValueObservation?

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
        configureAudioSession()
        player.automaticallyWaitsToMinimizeStalling = true
    }

    func start() {
        let targetChannel = currentChannel
        let targetCodec = codec
        let targetQuality = quality

        startTask?.cancel()
        startTask = Task { [weak self] in
            guard let self else { return }
            await bootStream(channel: targetChannel, codec: targetCodec, quality: targetQuality)
        }
    }

    func switchChannel(_ channel: Channel) {
        guard channel.id != currentChannel.id || state != .playing else { return }
        currentChannel = channel
        start()
    }

    func updateStreamProfile(codec newCodec: StreamCodec, quality newQuality: StreamQuality) {
        guard codec != newCodec || quality != newQuality else { return }
        codec = newCodec
        quality = newQuality
        start()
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

    func stopAndRelease() {
        startTask?.cancel()
        sseTask?.cancel()
        bufferTimerTask?.cancel()
        statusObservation?.invalidate()
        statusObservation = nil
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
        streamInfo = nil
    }

    // MARK: - Internal Stream Lifecycle

    private func bootStream(channel: Channel, codec: StreamCodec, quality: StreamQuality) async {
        await releaseCurrentSessionOnly()
        state = .starting
        streamInfo = nil
        isPaused = false

        do {
            let response = try await client.startLiveStream(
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

            statusObservation?.invalidate()
            statusObservation = item.observe(\.status, options: [.new]) { [weak self] observedItem, _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    switch observedItem.status {
                        case .readyToPlay:
                            state = .playing
                        case .failed:
                            let message = observedItem.error?.localizedDescription
                                ?? String(localized: "HLSの再生に失敗しました。")
                            state = .failed(message)
                        case .unknown:
                            break
                        @unknown default:
                            break
                    }
                }
            }

            player.replaceCurrentItem(with: item)
            player.isMuted = isMuted
            player.play()
            state = .playing

            listenStreamDiagnostics(sessionId: response.sessionId)
        } catch {
            if !Task.isCancelled {
                state = .failed(error.localizedDescription)
            }
        }
    }

    private func releaseCurrentSessionOnly() async {
        sseTask?.cancel()
        bufferTimerTask?.cancel()
        statusObservation?.invalidate()
        statusObservation = nil
        player.pause()
        player.replaceCurrentItem(with: nil)

        if let oldSession = activeSessionId {
            activeSessionId = nil
            try? await client.releaseStream(sessionId: oldSession)
        }
    }

    private func listenStreamDiagnostics(sessionId: String) {
        sseTask?.cancel()
        let activeClient = client
        sseTask = Task { [weak self] in
            do {
                for try await info in activeClient.streamInfoEvents(sessionId: sessionId) {
                    if Task.isCancelled { break }
                    await MainActor.run {
                        guard let self else { return }
                        self.streamInfo = info.withClientBuffer(self.currentBufferSeconds())
                    }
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

    private func configureAudioSession() {
        #if os(iOS) || os(tvOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .moviePlayback)
            try session.setActive(true)
        } catch {
            // Non-fatal on simulator or restricted environments.
        }
        #endif
    }
}
