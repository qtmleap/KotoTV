import Foundation
import KotoTVCore
import QuantumLeapKeychain

/// Stores per-server Bearer tokens securely in the Apple Keychain via QuantumLeapKeychain (`SecureKeychain`).
final class AuthTokenStore: Sendable {
    private let keychain: SecureKeychain

    init(service: String = "jp.qleap.kototv.auth") {
        keychain = SecureKeychain(
            service: service,
            accessibility: .afterFirstUnlockThisDeviceOnly,
        )
    }

    func token(for endpoint: ServerEndpoint) -> String? {
        try? keychain.string(forKey: key(for: endpoint))
    }

    func saveToken(_ token: String, for endpoint: ServerEndpoint) {
        do {
            try keychain.set(token, forKey: key(for: endpoint))
        } catch {
            AppLogger.error("Failed to persist token in Keychain: \(error.localizedDescription)")
        }
    }

    func clearToken(for endpoint: ServerEndpoint) {
        try? keychain.remove(key(for: endpoint))
    }

    private func key(for endpoint: ServerEndpoint) -> String {
        "bearer.\(endpoint.baseURL.absoluteString.lowercased())"
    }
}
