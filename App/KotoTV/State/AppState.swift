import Foundation
import KotoTVCore
import Observation

enum MainTab: String, CaseIterable, Identifiable, Hashable {
    case live
    case epg
    case recordings
    case schedules
    case serverHealth
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
            case .live: String(localized: "テレビ")
            case .epg: String(localized: "番組表")
            case .recordings: String(localized: "録画")
            case .schedules: String(localized: "予約")
            case .serverHealth: String(localized: "サーバーヘルス")
            case .settings: String(localized: "設定")
        }
    }

    var systemImage: String {
        switch self {
            case .live: "tv"
            case .epg: "calendar.day.timeline.left"
            case .recordings: "film.stack"
            case .schedules: "calendar.badge.clock"
            case .serverHealth: "heart.text.square"
            case .settings: "gearshape"
        }
    }
}

enum ServerProbeOutcome: Equatable {
    case ready
    case needsAdminSetup(ServerEndpoint)
    case needsAuthentication(ServerEndpoint, quickConnectEnabled: Bool)
}

@MainActor
@Observable
final class AppState {
    let settings: AppSettings
    let tokenStore: AuthTokenStore
    let cacheStore: KotoTVCacheStore

    var selectedTab: MainTab = .live
    var currentUser: AuthUser?
    var authStatus: AuthStatusResponse?
    var activeSessions: [UserSessionInfo] = []
    var cacheStats = CacheStats()

    var channels: [Channel] = []
    var channelsUpdatedAt: Date?
    var isLoadingChannels = false
    var channelsError: String?

    var recordings: [Recording] = []
    var schedules: [RecordingSchedule] = []
    var isLoadingRecordings = false
    var recordingsError: String?

    var health: HealthResponse?
    var serverVersion: String?
    var isLoadingHealth = false
    var healthError: String?

    var activeLiveChannel: Channel?
    var activeRecording: Recording?

    private(set) var client: any KotoTVClientProtocol
    private var recordingEventsTask: Task<Void, Never>?

    init(
        settings: AppSettings = AppSettings(),
        tokenStore: AuthTokenStore = AuthTokenStore(),
        cacheStore: KotoTVCacheStore = .makePersistent(),
    ) {
        self.settings = settings
        self.tokenStore = tokenStore
        self.cacheStore = cacheStore
        client = Self.makeClient(for: settings, tokenStore: tokenStore)
    }

    private static func makeClient(
        for settings: AppSettings,
        tokenStore: AuthTokenStore,
    ) -> any KotoTVClientProtocol {
        if settings.isDemoMode {
            return MockKotoTVClient()
        }
        if let endpoint = settings.endpoint {
            let token = tokenStore.token(for: endpoint)
            return KotoTVAPIClient(endpoint: endpoint, accessToken: token)
        }
        return MockKotoTVClient()
    }

    func rebuildClient() {
        recordingEventsTask?.cancel()
        client = Self.makeClient(for: settings, tokenStore: tokenStore)
    }

    /// Probes a candidate KotoTV server and checks whether auth/setup/Quick Connect is required.
    /// Falls back cleanly to `/api/status` for older servers that don't expose `/api/auth/status`.
    func probeServer(urlString: String) async throws -> ServerProbeOutcome {
        guard let endpoint = ServerEndpoint(rawString: urlString) else {
            throw KotoTVAPIError.invalidEndpoint
        }
        let existingToken = tokenStore.token(for: endpoint)
        let candidate = KotoTVAPIClient(endpoint: endpoint, accessToken: existingToken)

        do {
            let status = try await candidate.fetchAuthStatus()
            authStatus = status
            if status.authenticated || (!status.authEnabled && !status.needsSetup) {
                currentUser = status.user
                try await activateServer(endpoint: endpoint)
                return .ready
            }
            if status.needsSetup {
                return .needsAdminSetup(endpoint)
            }
            return .needsAuthentication(endpoint, quickConnectEnabled: status.quickConnectEnabled)
        } catch let KotoTVAPIError.httpStatus(code, _) where code == 404 {
            _ = try await candidate.fetchStatus()
            currentUser = nil
            authStatus = nil
            try await activateServer(endpoint: endpoint)
            return .ready
        }
    }

    func connectToServer(urlString: String) async throws {
        let outcome = try await probeServer(urlString: urlString)
        switch outcome {
            case .ready:
                break
            case .needsAdminSetup:
                throw KotoTVAPIError.httpStatus(
                    code: 401,
                    message: String(localized: "初期管理者アカウントの作成が必要です"),
                )
            case .needsAuthentication:
                throw KotoTVAPIError.httpStatus(
                    code: 401,
                    message: String(localized: "サインインまたは Quick Connect 認証が必要です"),
                )
        }
    }

    func completeAuthentication(endpoint: ServerEndpoint, response: AuthTokenResponse) async {
        tokenStore.saveToken(response.token, for: endpoint)
        currentUser = response.user
        try? await activateServer(endpoint: endpoint)
    }

    private func activateServer(endpoint: ServerEndpoint) async throws {
        settings.serverURLString = endpoint.baseURL.absoluteString
        settings.isDemoMode = false
        settings.hasCompletedSetup = true
        channels = []
        recordings = []
        schedules = []
        rebuildClient()
        await hydrateFromCache()
        await refreshAll()
        startRecordingEventListener()
    }

    func enterDemoMode() async {
        settings.isDemoMode = true
        settings.hasCompletedSetup = true
        channels = []
        recordings = []
        schedules = []
        rebuildClient()
        await hydrateFromCache()
        await refreshAll()
    }

    func signOut() async {
        if !settings.isDemoMode {
            try? await client.logout()
            if let endpoint = settings.endpoint {
                tokenStore.clearToken(for: endpoint)
            }
        }
        recordingEventsTask?.cancel()
        currentUser = nil
        authStatus = nil
        activeSessions = []
        activeLiveChannel = nil
        activeRecording = nil
        settings.isDemoMode = false
        settings.hasCompletedSetup = false
        rebuildClient()
    }

    func refreshAll() async {
        async let authTask: Void = refreshAuthState()
        async let channelsTask: Void = refreshChannels()
        async let recordingsTask: Void = refreshRecordings()
        async let healthTask: Void = refreshHealth()
        _ = await (authTask, channelsTask, recordingsTask, healthTask)
    }

    func refreshAuthState() async {
        do {
            let status = try await client.fetchAuthStatus()
            authStatus = status
            currentUser = status.user
            if status.authenticated {
                let sessionsResponse = try? await client.fetchSessions()
                activeSessions = sessionsResponse?.sessions ?? []
            } else {
                activeSessions = []
            }
        } catch {
            // Older servers without /api/auth/status leave authStatus nil.
        }
    }

    func refreshSessions() async {
        do {
            let response = try await client.fetchSessions()
            activeSessions = response.sessions
        } catch {
            AppLogger.warning("Failed to fetch sessions: \(error.localizedDescription)")
        }
    }

    func revokeSession(_ session: UserSessionInfo) async throws {
        try await client.revokeSession(id: session.id)
        if session.isCurrent {
            await signOut()
        } else {
            await refreshSessions()
        }
    }

    func authorizeQuickConnect(code: String) async throws -> QuickConnectAuthorizeResponse {
        let response = try await client.authorizeQuickConnect(code: code)
        await refreshSessions()
        return response
    }

    func refreshChannels() async {
        isLoadingChannels = true
        channelsError = nil
        defer { isLoadingChannels = false }

        do {
            let response = try await client.fetchChannels(type: nil)
            channels = response.channels
            channelsUpdatedAt = response.updatedAt
            let key = cacheServerKey
            await cacheStore.saveChannels(response.channels, serverKey: key)
            await refreshCacheStats()
        } catch {
            channelsError = error.localizedDescription
        }
    }

    func refreshRecordings() async {
        isLoadingRecordings = true
        recordingsError = nil
        defer { isLoadingRecordings = false }

        do {
            let response = try await client.fetchRecordings()
            recordings = response.recordings
            schedules = response.schedules
            let key = cacheServerKey
            await cacheStore.saveRecordings(response, serverKey: key)
            await refreshCacheStats()
        } catch {
            recordingsError = error.localizedDescription
        }
    }

    func refreshHealth() async {
        isLoadingHealth = true
        healthError = nil
        defer { isLoadingHealth = false }

        do {
            async let healthFetch = client.fetchHealth()
            async let versionFetch = client.fetchVersion()
            let (healthResult, versionResult) = try await (healthFetch, versionFetch)
            health = healthResult
            serverVersion = versionResult.version
        } catch {
            healthError = error.localizedDescription
        }
    }

    func startWatching(_ channel: Channel) {
        settings.recordRecentChannel(channel.id)
        activeRecording = nil
        activeLiveChannel = channel
    }

    func startWatchingRecording(_ recording: Recording) {
        activeLiveChannel = nil
        activeRecording = recording
    }

    func channel(for channelId: String) -> Channel? {
        channels.first { $0.id == channelId }
    }

    var recentChannels: [Channel] {
        let lookup = Dictionary(uniqueKeysWithValues: channels.map { ($0.id, $0) })
        return settings.recentChannelIds.compactMap { lookup[$0] }
    }

    func scheduleRecording(for program: Program) async throws -> RecordingSchedule {
        let request = CreateRecordingScheduleRequest(
            channelId: program.channelId,
            programId: program.id,
            title: program.title,
            startAt: program.startAt,
            endAt: program.endAt,
        )
        let created = try await client.createRecordingSchedule(request)
        await refreshRecordings()
        return created
    }

    func cancelSchedule(_ schedule: RecordingSchedule) async throws {
        try await client.deleteRecordingSchedule(scheduleId: schedule.id)
        await refreshRecordings()
    }

    func startRecordingEventListener() {
        recordingEventsTask?.cancel()
        guard !settings.isDemoMode else { return }

        let activeClient = client
        recordingEventsTask = Task { [weak self] in
            do {
                for try await _ in activeClient.recordingEvents() {
                    if Task.isCancelled { break }
                    await self?.refreshRecordings()
                }
            } catch {
                // SSE closes naturally on background/disconnect; next manual refresh recovers.
            }
        }
    }
}
