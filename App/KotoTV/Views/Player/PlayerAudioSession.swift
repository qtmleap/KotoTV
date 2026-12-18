import AVFoundation

/// Shared playback audio-session helper. Activation is performed when playback starts (not in view-model
/// `init`, which SwiftUI may run repeatedly) and released with `.notifyOthersOnDeactivation` on teardown.
@MainActor
enum PlayerAudioSession {
    /// Returns `true` when the session was activated.
    static func activate() -> Bool {
        #if os(iOS) || os(tvOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .moviePlayback)
            try session.setActive(true)
            return true
        } catch {
            // Non-fatal on simulator or restricted environments.
            return false
        }
        #else
        return false
        #endif
    }

    static func deactivate() {
        #if os(iOS) || os(tvOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }
}
