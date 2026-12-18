import KotoTVCore
import QuantumLeapUpdates
import SwiftUI

@main
struct KotoTVApp: App {
    @State private var appState = AppState()

    init() {
        #if DEBUG
        AppLogger.bootstrap(minLevel: .debug)
        #else
        AppLogger.bootstrap(minLevel: .info)
        #endif
        KotoTVImageCache.configure()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appState)
                .quantumLeapUpdates(countryCode: "JP")
        }
        #if os(macOS)
        .defaultSize(width: 1_240, height: 800)
        #endif
    }
}
