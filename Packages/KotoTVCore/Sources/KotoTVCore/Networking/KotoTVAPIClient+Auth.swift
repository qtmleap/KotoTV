import Foundation

/// Auth & Quick Connect endpoint implementations for `KotoTVAPIClient`.
public extension KotoTVAPIClient {
    func fetchAuthStatus() async throws -> AuthStatusResponse {
        try await get(path: "/api/auth/status")
    }

    func setupAdmin(_ request: SetupAdminRequest) async throws -> AuthTokenResponse {
        try await post(path: "/api/auth/setup", body: request)
    }

    func login(_ request: LoginRequest) async throws -> AuthTokenResponse {
        try await post(path: "/api/auth/login", body: request)
    }

    func logout() async throws {
        try await postNoContent(path: "/api/auth/logout")
    }

    func fetchSessions() async throws -> SessionListResponse {
        try await get(path: "/api/auth/sessions")
    }

    func revokeSession(id: String) async throws {
        let encodedId = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
        try await delete(path: "/api/auth/sessions/\(encodedId)")
    }

    func initiateQuickConnect(device: DeviceIdentity) async throws -> QuickConnectInitiateResponse {
        try await post(path: "/api/auth/quick-connect/initiate", body: device)
    }

    func pollQuickConnectStatus(secret: String) async throws -> QuickConnectStatusResponse {
        struct Payload: Encodable, Sendable { let secret: String }
        return try await post(path: "/api/auth/quick-connect/status", body: Payload(secret: secret))
    }

    func authorizeQuickConnect(code: String) async throws -> QuickConnectAuthorizeResponse {
        struct Payload: Encodable, Sendable { let code: String }
        return try await post(path: "/api/auth/quick-connect/authorize", body: Payload(code: code))
    }

    func exchangeQuickConnect(secret: String) async throws -> AuthTokenResponse {
        struct Payload: Encodable, Sendable { let secret: String }
        return try await post(path: "/api/auth/quick-connect/exchange", body: Payload(secret: secret))
    }
}
