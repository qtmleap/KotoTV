import AVKit
import SwiftUI

#if os(macOS)
struct NativeVideoPlayerView: NSViewRepresentable {
    let player: AVPlayer
    var showsPlaybackControls: Bool = false

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.player = player
        view.controlsStyle = showsPlaybackControls ? .floating : .none
        view.allowsPictureInPicturePlayback = true
        view.videoGravity = .resizeAspect
        return view
    }

    func updateNSView(_ nsView: AVPlayerView, context: Context) {
        if nsView.player !== player {
            nsView.player = player
        }
        let expected: AVPlayerViewControlsStyle = showsPlaybackControls ? .floating : .none
        if nsView.controlsStyle != expected {
            nsView.controlsStyle = expected
        }
    }
}
#else
struct NativeVideoPlayerView: UIViewControllerRepresentable {
    let player: AVPlayer
    var showsPlaybackControls: Bool = false

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = player
        controller.showsPlaybackControls = showsPlaybackControls
        controller.videoGravity = .resizeAspect
        #if os(iOS)
        controller.allowsPictureInPicturePlayback = true
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        #endif
        return controller
    }

    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {
        if uiViewController.player !== player {
            uiViewController.player = player
        }
        if uiViewController.showsPlaybackControls != showsPlaybackControls {
            uiViewController.showsPlaybackControls = showsPlaybackControls
        }
    }
}
#endif
