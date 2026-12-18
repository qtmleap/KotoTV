import Foundation

public protocol KotoTVClientProtocol: Sendable {
    var endpoint: ServerEndpoint { get }
    var bearerAccessToken: String? { get }

    func fetchStatus() async throws -> ServerStatusResponse
    func fetchVersion() async throws -> ServerVersionResponse
    func fetchHealth() async throws -> HealthResponse
    func fetchHealthLogs(subsystem: LogSubsystem) async throws -> HealthLogsResponse

    // Auth & Quick Connect
    func fetchAuthStatus() async throws -> AuthStatusResponse
    func setupAdmin(_ request: SetupAdminRequest) async throws -> AuthTokenResponse
    func login(_ request: LoginRequest) async throws -> AuthTokenResponse
    func logout() async throws
    func fetchSessions() async throws -> SessionListResponse
    func revokeSession(id: String) async throws
    func initiateQuickConnect(device: DeviceIdentity) async throws -> QuickConnectInitiateResponse
    func pollQuickConnectStatus(secret: String) async throws -> QuickConnectStatusResponse
    func authorizeQuickConnect(code: String) async throws -> QuickConnectAuthorizeResponse
    func exchangeQuickConnect(secret: String) async throws -> AuthTokenResponse

    func fetchChannels(type: ChannelType?) async throws -> ChannelListResponse
    func fetchPrograms(channelId: String?, startAt: Date, endAt: Date) async throws -> ProgramListResponse

    func startLiveStream(
        channelId: String,
        codec: StreamCodec,
        quality: StreamQuality,
    ) async throws -> StartStreamResponse

    func startRecordingStream(recordingId: String) async throws -> StartStreamResponse
    func releaseStream(sessionId: String) async throws
    func streamInfoEvents(sessionId: String) -> AsyncThrowingStream<StreamInfo, any Error>

    func fetchRecordings() async throws -> RecordingListResponse
    func fetchRecording(id: String) async throws -> Recording
    func createRecordingSchedule(_ request: CreateRecordingScheduleRequest) async throws -> RecordingSchedule
    func deleteRecordingSchedule(scheduleId: String) async throws
    func recordingEvents() -> AsyncThrowingStream<RecordingEvent, any Error>

    func resolveMediaURL(_ pathOrURL: String) -> URL?
}

public extension KotoTVClientProtocol {
    var bearerAccessToken: String? { nil }

    func fetchChannels() async throws -> ChannelListResponse {
        try await fetchChannels(type: nil)
    }

    func resolveMediaURL(_ pathOrURL: String) -> URL? {
        endpoint.resolveMediaURL(pathOrURL)
    }

    func channelLogoURL(for channel: Channel) -> URL? {
        guard channel.hasLogo else { return nil }
        return endpoint.url(path: "/api/channels/\(channel.id)/logo")
    }
}
