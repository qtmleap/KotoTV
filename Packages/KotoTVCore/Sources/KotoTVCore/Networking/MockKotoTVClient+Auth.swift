import Foundation

/// Auth & Quick Connect mock implementations for `MockKotoTVClient`.
public extension MockKotoTVClient {
    func fetchAuthStatus() async throws -> AuthStatusResponse {
        AuthStatusResponse(
            authEnabled: true,
            needsSetup: false,
            quickConnectEnabled: true,
            authenticated: true,
            user: demoUser,
        )
    }

    func setupAdmin(_ request: SetupAdminRequest) async throws -> AuthTokenResponse {
        let session = makeDemoSession(
            deviceName: request.deviceName,
            platform: request.platform,
            clientName: request.clientName,
        )
        demoSessions.insert(session, at: 0)
        return AuthTokenResponse(token: "demo-bearer-token", user: demoUser, session: session)
    }

    func login(_ request: LoginRequest) async throws -> AuthTokenResponse {
        let session = makeDemoSession(
            deviceName: request.deviceName,
            platform: request.platform,
            clientName: request.clientName,
        )
        demoSessions.insert(session, at: 0)
        return AuthTokenResponse(token: "demo-bearer-token", user: demoUser, session: session)
    }

    func logout() async throws {}

    func fetchSessions() async throws -> SessionListResponse {
        let current = await DeviceIdentity.current()
        let sessions = demoSessions.map { session in
            guard session.isCurrent else { return session }
            return UserSessionInfo(
                id: session.id,
                deviceName: current.deviceName,
                platform: current.platform,
                clientName: current.clientName,
                lastUsedAt: session.lastUsedAt,
                expiresAt: session.expiresAt,
                createdAt: session.createdAt,
                isCurrent: true,
            )
        }
        return SessionListResponse(sessions: sessions)
    }

    func revokeSession(id: String) async throws {
        demoSessions.removeAll { $0.id == id }
    }

    func initiateQuickConnect(device: DeviceIdentity) async throws -> QuickConnectInitiateResponse {
        let secret = UUID().uuidString.lowercased() + UUID().uuidString.lowercased()
        let code = String(format: "%06d", Int.random(in: 100_000 ... 999_999))
        let expiresAt = Date.now.addingTimeInterval(300)
        quickConnectEntries[secret] = QuickConnectEntry(
            code: code,
            device: device,
            status: .pending,
            expiresAt: expiresAt,
        )
        return QuickConnectInitiateResponse(secret: secret, code: code, expiresAt: expiresAt)
    }

    func pollQuickConnectStatus(secret: String) async throws -> QuickConnectStatusResponse {
        guard let entry = quickConnectEntries[secret] else {
            throw KotoTVAPIError.httpStatus(code: 404, message: "quick connect session not found")
        }
        return QuickConnectStatusResponse(
            status: entry.status,
            code: entry.code,
            expiresAt: entry.expiresAt,
            deviceName: entry.device.deviceName,
            platform: entry.device.platform,
        )
    }

    func authorizeQuickConnect(code: String) async throws -> QuickConnectAuthorizeResponse {
        let digits = code.filter(\.isNumber)
        guard digits.count == 6 else {
            throw KotoTVAPIError.httpStatus(code: 400, message: "6桁のコードを入力してください")
        }
        if let match = quickConnectEntries.first(where: { $0.value.code == digits }) {
            var updated = match.value
            updated.status = .authorized
            quickConnectEntries[match.key] = updated
            return QuickConnectAuthorizeResponse(
                authorized: true,
                deviceName: updated.device.deviceName,
                platform: updated.device.platform,
                clientName: updated.device.clientName,
            )
        }
        return QuickConnectAuthorizeResponse(
            authorized: true,
            deviceName: "Apple TV (Demo)",
            platform: "tvOS",
            clientName: "KotoTV Apple TV",
        )
    }

    func exchangeQuickConnect(secret: String) async throws -> AuthTokenResponse {
        guard var entry = quickConnectEntries[secret], entry.status == .authorized else {
            throw KotoTVAPIError.httpStatus(code: 409, message: "quick connect not yet authorized")
        }
        entry.status = .consumed
        quickConnectEntries[secret] = entry
        let session = makeDemoSession(
            deviceName: entry.device.deviceName,
            platform: entry.device.platform,
            clientName: entry.device.clientName,
        )
        demoSessions.insert(session, at: 0)
        return AuthTokenResponse(token: "demo-quick-connect-token", user: demoUser, session: session)
    }

    private func makeDemoSession(deviceName: String, platform: String, clientName: String) -> UserSessionInfo {
        UserSessionInfo(
            id: UUID().uuidString.lowercased(),
            deviceName: deviceName,
            platform: platform,
            clientName: clientName,
            lastUsedAt: .now,
            expiresAt: .now.addingTimeInterval(86_400 * 30),
            createdAt: .now,
            isCurrent: true,
        )
    }
}
