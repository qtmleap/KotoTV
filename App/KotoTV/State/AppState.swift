import Foundation
import KotoTVCore
import Observation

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

    var channels: [Channel] = [] {
        didSet {
            channelsById = Dictionary(channels.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        }
    }

    /// O(1) lookup table kept in sync with `channels`.
    private(set) var channelsById: [String: Channel] = [:]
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

    /// Incremented when the server reports an EPG sync (`epgSynced` SSE) so EPG screens can reload.
    var epgRevision = 0

    var activeLiveChannel: Channel?
    var activeRecording: Recording?

    private(set) var client: any KotoTVClientProtocol

    /// Bumped on every client rebuild; in-flight work from an older client must not publish results.
    @ObservationIgnored private(set) var clientGeneration = 0
    /// Single-flight handles shared by concurrent `refreshChannels` / `refreshRecordings` callers.
    @ObservationIgnored var channelsRefreshTask: Task<Void, Never>?
    @ObservationIgnored var recordingsRefreshTask: Task<Void, Never>?
    /// Generation whose network result has already been applied (cache hydrate must not override it).
    @ObservationIgnored var channelsFetchedGeneration = -1
    @ObservationIgnored var recordingsFetchedGeneration = -1
    /// Tail of the serialized, fire-and-forget SwiftData write chain.
    @ObservationIgnored var cacheWriteTask: Task<Void, Never>?
    @ObservationIgnored private var recordingEventsTask: Task<Void, Never>?
    @ObservationIgnored private var recordingsDebounceTask: Task<Void, Never>?

    init(
        settings: AppSettings = AppSettings(),
        tokenStore: AuthTokenStore = AuthTokenStore(),
        // Cheap: the SwiftData container is opened lazily on the cache actor, never on the main thread.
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
        stopRecordingEventListener()
        clientGeneration += 1
        channelsRefreshTask?.cancel()
        channelsRefreshTask = nil
        recordingsRefreshTask?.cancel()
        recordingsRefreshTask = nil
        isLoadingChannels = false
        isLoadingRecordings = false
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
        await startSession()
    }

    func enterDemoMode() async {
        settings.isDemoMode = true
        settings.hasCompletedSetup = true
        channels = []
        recordings = []
        schedules = []
        rebuildClient()
        await startSession()
    }

    func signOut() async {
        if !settings.isDemoMode {
            try? await client.logout()
            if let endpoint = settings.endpoint {
                tokenStore.clearToken(for: endpoint)
            }
        }
        stopRecordingEventListener()
        currentUser = nil
        authStatus = nil
        activeSessions = []
        activeLiveChannel = nil
        activeRecording = nil
        settings.isDemoMode = false
        settings.hasCompletedSetup = false
        rebuildClient()
    }

    func refreshAll(includeHealth: Bool = true) async {
        async let authTask: Void = refreshAuthState()
        async let channelsTask: Void = refreshChannels()
        async let recordingsTask: Void = refreshRecordings()
        async let healthTask: Void = includeHealth ? refreshHealth() : ()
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
        channelsById[channelId]
    }

    var recentChannels: [Channel] {
        settings.recentChannelIds.compactMap { channelsById[$0] }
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
}

// MARK: - Recording Events (SSE)

extension AppState {
    /// (Re)connects the recording SSE stream. Bursts of events are debounced into one silent refresh,
    /// `epgSynced` bumps `epgRevision`, and dropped connections reconnect with exponential backoff.
    func startRecordingEventListener() {
        stopRecordingEventListener()
        guard settings.hasCompletedSetup, !settings.isDemoMode else { return }

        let activeClient = client
        recordingEventsTask = Task { [weak self] in
            var failures = 0
            var isReconnect = false
            while !Task.isCancelled {
                // Catch up on anything missed while disconnected.
                if isReconnect { self?.scheduleRecordingsRefresh() }
                let connectedAt = ContinuousClock.now
                do {
                    for try await event in activeClient.recordingEvents() {
                        guard let self, !Task.isCancelled else { return }
                        failures = 0
                        handleRecordingEvent(event)
                    }
                } catch {
                    AppLogger.debug("Recording SSE disconnected: \(error.localizedDescription)")
                }
                guard !Task.isCancelled else { return }
                if connectedAt.duration(to: .now) > .seconds(30) { failures = 0 }
                failures += 1
                isReconnect = true
                try? await Task.sleep(for: .seconds(min(60, 1 << min(failures - 1, 6))))
            }
        }
    }

    var isListeningForRecordingEvents: Bool {
        recordingEventsTask != nil
    }

    func stopRecordingEventListener() {
        recordingEventsTask?.cancel()
        recordingEventsTask = nil
        recordingsDebounceTask?.cancel()
        recordingsDebounceTask = nil
    }

    /// `scenePhase == .active` hook: reconnect immediately (skipping any backoff) and catch up.
    func sceneDidBecomeActive() {
        guard settings.hasCompletedSetup, !settings.isDemoMode, recordingEventsTask == nil else { return }
        startRecordingEventListener()
        scheduleRecordingsRefresh()
    }

    /// `scenePhase == .background` hook: release the long-lived SSE connection.
    func sceneDidEnterBackground() {
        stopRecordingEventListener()
    }

    private func handleRecordingEvent(_ event: RecordingEvent) {
        switch event {
            case .epgSynced:
                epgRevision += 1
            case .statusChanged, .thumbnailReady, .scheduleUpdated, .ruleMatched:
                scheduleRecordingsRefresh()
        }
    }

    /// Trailing 400 ms debounce collapsing SSE bursts into a single silent `refreshRecordings`.
    private func scheduleRecordingsRefresh() {
        recordingsDebounceTask?.cancel()
        recordingsDebounceTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled, let self else { return }
            recordingsDebounceTask = nil
            await refreshRecordings(silent: true)
        }
    }
}
