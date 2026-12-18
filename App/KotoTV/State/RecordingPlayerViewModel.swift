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

    /// Lazily created so that throwaway view-models (SwiftUI re-evaluating `State(initialValue:)`) stay cheap.
    @ObservationIgnored lazy var player = AVPlayer()
    let recording: Recording

    var state: PlaybackState = .idle
    var playbackRate: Float = 1.0
    var currentTimeSec: Double = 0
    var durationSec: Double = 0
    var isPaused = false
    /// True while AVPlayer is waiting to play at the requested rate (initial buffering / stall).
    var isBuffering = false
    /// Set by the scrubber while the user is dragging; suppresses periodic-observer overwrites.
    @ObservationIgnored var isScrubbing = false

    private let client: any KotoTVClientProtocol
    private var activeSessionId: String?
    private var startTask: Task<Void, Never>?
    private var timeObserverToken: Any?
    private var statusObservation: NSKeyValueObservation?
    private var timeControlObservation: NSKeyValueObservation?
    private var isSeeking = false
    private var seekToken = 0
    private var isAudioSessionActive = false

    init(recording: Recording, client: any KotoTVClientProtocol) {
        self.recording = recording
        self.client = client
        durationSec = recording.durationSec ?? 0
    }

    func start() {
        startTask?.cancel()
        activateAudioSession()
        observeTimeControlStatus()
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
        seekToken += 1
        let token = seekToken
        isSeeking = true
        player.seek(to: cmTime, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, seekToken == token else { return }
                isSeeking = false
            }
        }
        currentTimeSec = clamped
    }

    func stopAndRelease() {
        startTask?.cancel()
        statusObservation?.invalidate()
        statusObservation = nil
        timeControlObservation?.invalidate()
        timeControlObservation = nil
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
        isBuffering = false
        isSeeking = false
        isScrubbing = false
        deactivateAudioSession()
    }

    private func bootRecordingStream() async {
        // Retry path: make sure a previous server session is never leaked.
        if let staleSessionId = activeSessionId {
            activeSessionId = nil
            try? await client.releaseStream(sessionId: staleSessionId)
            if Task.isCancelled { return }
        }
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
            // The observer already runs on the main queue; avoid allocating a Task every tick.
            MainActor.assumeIsolated {
                guard let self else { return }
                if time.seconds.isFinite, !self.isScrubbing, !self.isSeeking {
                    self.currentTimeSec = time.seconds
                }
                let duration = self.player.currentItem?.duration.seconds ?? 0
                if duration.isFinite, duration > 0, duration != self.durationSec {
                    self.durationSec = duration
                }
            }
        }
    }

    private func observeTimeControlStatus() {
        timeControlObservation?.invalidate()
        timeControlObservation = player.observe(\.timeControlStatus, options: [.initial, .new]) { [weak self] observed, _ in
            let waiting = observed.timeControlStatus == .waitingToPlayAtSpecifiedRate
            Task { @MainActor [weak self] in
                guard let self, isBuffering != waiting else { return }
                isBuffering = waiting
            }
        }
    }

    private func activateAudioSession() {
        guard !isAudioSessionActive else { return }
        isAudioSessionActive = PlayerAudioSession.activate()
    }

    private func deactivateAudioSession() {
        guard isAudioSessionActive else { return }
        isAudioSessionActive = false
        PlayerAudioSession.deactivate()
    }
}
