import AVFoundation
import Foundation
import KotoTVCore
import Observation

@MainActor
@Observable
final class RecordingPlayerViewModel {
    enum PlaybackState: Equatable {
        case idle
        case starting
        case playing
        case failed(String)
    }

    let player = AVPlayer()
    let recording: Recording

    var state: PlaybackState = .idle
    var playbackRate: Float = 1.0
    var currentTimeSec: Double = 0
    var durationSec: Double = 0
    var isPaused = false

    private let client: any KotoTVClientProtocol
    private var activeSessionId: String?
    private var startTask: Task<Void, Never>?
    private var timeObserverToken: Any?
    private var statusObservation: NSKeyValueObservation?

    init(recording: Recording, client: any KotoTVClientProtocol) {
        self.recording = recording
        self.client = client
        durationSec = recording.durationSec ?? 0
        configureAudioSession()
    }

    func start() {
        startTask?.cancel()
        startTask = Task { [weak self] in
            await self?.bootRecordingStream()
        }
    }

    func togglePlayPause() {
        if isPaused {
            player.playImmediately(atRate: playbackRate)
            isPaused = false
        } else {
            player.pause()
            isPaused = true
        }
    }

    func setRate(_ rate: Float) {
        playbackRate = rate
        if !isPaused {
            player.rate = rate
        }
    }

    func seek(by deltaSeconds: Double) {
        let target = max(0, currentTimeSec + deltaSeconds)
        seek(to: target)
    }

    func seek(to seconds: Double) {
        let clamped = durationSec > 0 ? min(max(0, seconds), durationSec) : max(0, seconds)
        let cmTime = CMTime(seconds: clamped, preferredTimescale: 600)
        player.seek(to: cmTime, toleranceBefore: .zero, toleranceAfter: .zero)
        currentTimeSec = clamped
    }

    func stopAndRelease() {
        startTask?.cancel()
        statusObservation?.invalidate()
        statusObservation = nil
        if let token = timeObserverToken {
            player.removeTimeObserver(token)
            timeObserverToken = nil
        }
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
    }

    private func bootRecordingStream() async {
        state = .starting
        isPaused = false

        do {
            let response = try await client.startRecordingStream(recordingId: recording.id)
            if Task.isCancelled {
                try? await client.releaseStream(sessionId: response.sessionId)
                return
            }

            activeSessionId = response.sessionId
            guard let playlistURL = client.resolveMediaURL(response.playlistUrl) else {
                state = .failed(String(localized: "録画ストリームURLを解決できませんでした。"))
                return
            }

            let item = AVPlayerItem(url: playlistURL)
            observeStatus(of: item)
            installPeriodicTimeObserver()

            player.replaceCurrentItem(with: item)
            player.playImmediately(atRate: playbackRate)
            state = .playing
        } catch {
            if !Task.isCancelled {
                state = .failed(error.localizedDescription)
            }
        }
    }

    private func observeStatus(of item: AVPlayerItem) {
        statusObservation?.invalidate()
        statusObservation = item.observe(\.status, options: [.new]) { [weak self] observed, _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch observed.status {
                    case .readyToPlay:
                        state = .playing
                        let itemDuration = observed.duration.seconds
                        if itemDuration.isFinite && itemDuration > 0 {
                            durationSec = itemDuration
                        }
                    case .failed:
                        state = .failed(
                            observed.error?.localizedDescription ?? String(localized: "録画の再生に失敗しました。"),
                        )
                    case .unknown:
                        break
                    @unknown default:
                        break
                }
            }
        }
    }

    private func installPeriodicTimeObserver() {
        if let existingToken = timeObserverToken {
            player.removeTimeObserver(existingToken)
        }
        let interval = CMTime(seconds: 0.5, preferredTimescale: 600)
        timeObserverToken = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if time.seconds.isFinite {
                    currentTimeSec = time.seconds
                }
                if let duration = player.currentItem?.duration.seconds, duration.isFinite, duration > 0 {
                    durationSec = duration
                }
            }
        }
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
