import Alamofire
import Foundation

/// REST + SSE client for the KotoTV backend powered by Alamofire (MIT) with Bearer auth support.
public final class KotoTVAPIClient: KotoTVClientProtocol, @unchecked Sendable {
    public let endpoint: ServerEndpoint
    private let afSession: Session
    private let sseSession: URLSession
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder
    private let tokenLock = NSLock()
    private var accessToken: String?

    public init(
        endpoint: ServerEndpoint,
        accessToken: String? = nil,
        sessionConfiguration: URLSessionConfiguration = .af.default,
    ) {
        self.endpoint = endpoint
        self.accessToken = accessToken
        afSession = Session(configuration: sessionConfiguration)
        sseSession = URLSession(configuration: sessionConfiguration)
        decoder = KotoTVDateCoding.makeDecoder()
        encoder = KotoTVDateCoding.makeEncoder()
    }

    deinit {
        // URLSession retains its delegate/queues until invalidated; release it with the client.
        // In-flight SSE streams are cancelled by their own `onTermination` handlers.
        sseSession.finishTasksAndInvalidate()
    }

    public var bearerAccessToken: String? {
        currentToken()
    }

    public func updateAccessToken(_ token: String?) {
        tokenLock.lock()
        accessToken = token
        tokenLock.unlock()
    }

    private func currentToken() -> String? {
        tokenLock.lock()
        defer { tokenLock.unlock() }
        return accessToken
    }

    private func defaultHeaders() -> HTTPHeaders {
        var headers: HTTPHeaders = [.accept("application/json")]
        if let token = currentToken(), !token.isEmpty {
            headers.add(.authorization(bearerToken: token))
        }
        return headers
    }

    // MARK: - Status & Health

    public func fetchStatus() async throws -> ServerStatusResponse {
        try await get(path: "/api/status")
    }

    public func fetchVersion() async throws -> ServerVersionResponse {
        try await get(path: "/api/version")
    }

    public func fetchHealth() async throws -> HealthResponse {
        try await get(path: "/api/health")
    }

    public func fetchHealthLogs(subsystem: LogSubsystem) async throws -> HealthLogsResponse {
        try await get(
            path: "/api/health/logs",
            queryItems: [URLQueryItem(name: "subsystem", value: subsystem.rawValue)],
        )
    }

    // MARK: - Channels & Programs

    public func fetchChannels(type: ChannelType? = nil) async throws -> ChannelListResponse {
        var queryItems: [URLQueryItem] = []
        if let type {
            queryItems.append(URLQueryItem(name: "type", value: type.rawValue))
        }
        return try await get(path: "/api/channels", queryItems: queryItems)
    }

    public func fetchPrograms(
        channelId: String?,
        startAt: Date,
        endAt: Date,
    ) async throws -> ProgramListResponse {
        var queryItems = [
            URLQueryItem(name: "startAt", value: KotoTVDateCoding.formatISO8601(startAt)),
            URLQueryItem(name: "endAt", value: KotoTVDateCoding.formatISO8601(endAt)),
        ]
        if let channelId {
            queryItems.append(URLQueryItem(name: "channelId", value: channelId))
        }
        return try await get(path: "/api/programs", queryItems: queryItems)
    }

    // MARK: - Streams

    public func startLiveStream(
        channelId: String,
        codec: StreamCodec,
        quality: StreamQuality,
    ) async throws -> StartStreamResponse {
        let encodedId = channelId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? channelId
        let body = StartStreamRequest(codec: codec, quality: quality)
        AppLogger.info("Starting live stream channelId=\(channelId) codec=\(codec.rawValue) quality=\(quality.rawValue)")
        return try await post(path: "/api/streams/live/\(encodedId)", body: body, timeout: 30)
    }

    public func startRecordingStream(recordingId: String) async throws -> StartStreamResponse {
        let encodedId = recordingId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? recordingId
        AppLogger.info("Starting recording stream recordingId=\(recordingId)")
        return try await postEmpty(path: "/api/streams/recording/\(encodedId)", timeout: 30)
    }

    public func releaseStream(sessionId: String) async throws {
        let encodedId = sessionId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? sessionId
        AppLogger.debug("Releasing stream sessionId=\(sessionId)")
        try await delete(path: "/api/streams/\(encodedId)")
    }

    public func streamInfoEvents(sessionId: String) -> AsyncThrowingStream<StreamInfo, any Error> {
        let encodedId = sessionId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? sessionId
        return sseStream(path: "/api/streams/\(encodedId)/info", as: StreamInfo.self)
    }

    // MARK: - Recordings

    public func fetchRecordings() async throws -> RecordingListResponse {
        try await get(path: "/api/recordings")
    }

    public func fetchRecording(id: String) async throws -> Recording {
        let encodedId = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
        return try await get(path: "/api/recordings/\(encodedId)")
    }

    public func createRecordingSchedule(
        _ request: CreateRecordingScheduleRequest,
    ) async throws -> RecordingSchedule {
        try await post(path: "/api/recordings", body: request)
    }

    public func deleteRecordingSchedule(scheduleId: String) async throws {
        let encodedId = scheduleId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? scheduleId
        try await delete(path: "/api/recordings/\(encodedId)")
    }

    public func recordingEvents() -> AsyncThrowingStream<RecordingEvent, any Error> {
        sseStream(path: "/api/recordings/events", as: RecordingEvent.self)
    }

    // MARK: - Alamofire Helpers

    func get<T: Decodable & Sendable>(
        path: String,
        queryItems: [URLQueryItem] = [],
        timeout: TimeInterval = 15,
    ) async throws -> T {
        guard let url = endpoint.url(path: path, queryItems: queryItems) else {
            throw KotoTVAPIError.invalidURL(path)
        }
        let dataRequest = afSession.request(
            url,
            method: .get,
            headers: defaultHeaders(),
            requestModifier: { $0.timeoutInterval = timeout },
        )
        return try await decodeResponse(dataRequest)
    }

    func post<Response: Decodable & Sendable>(
        path: String,
        body: some Encodable & Sendable,
        timeout: TimeInterval = 15,
    ) async throws -> Response {
        guard let url = endpoint.url(path: path) else {
            throw KotoTVAPIError.invalidURL(path)
        }
        let jsonEncoder = JSONParameterEncoder(encoder: encoder)
        let dataRequest = afSession.request(
            url,
            method: .post,
            parameters: body,
            encoder: jsonEncoder,
            headers: defaultHeaders(),
            requestModifier: { $0.timeoutInterval = timeout },
        )
        return try await decodeResponse(dataRequest)
    }

    func postEmpty<Response: Decodable & Sendable>(
        path: String,
        timeout: TimeInterval = 15,
    ) async throws -> Response {
        guard let url = endpoint.url(path: path) else {
            throw KotoTVAPIError.invalidURL(path)
        }
        let dataRequest = afSession.request(
            url,
            method: .post,
            headers: defaultHeaders(),
            requestModifier: { $0.timeoutInterval = timeout },
        )
        return try await decodeResponse(dataRequest)
    }

    func postNoContent(path: String, timeout: TimeInterval = 15) async throws {
        guard let url = endpoint.url(path: path) else {
            throw KotoTVAPIError.invalidURL(path)
        }
        let dataRequest = afSession.request(
            url,
            method: .post,
            headers: defaultHeaders(),
            requestModifier: { $0.timeoutInterval = timeout },
        )
        let response = await dataRequest
            .serializingData(automaticallyCancelling: true, emptyResponseCodes: [200, 204, 205])
            .response
        try validate(response: response.response, data: response.data, error: response.error)
    }

    func delete(path: String, timeout: TimeInterval = 15) async throws {
        guard let url = endpoint.url(path: path) else {
            throw KotoTVAPIError.invalidURL(path)
        }
        let dataRequest = afSession.request(
            url,
            method: .delete,
            headers: defaultHeaders(),
            requestModifier: { $0.timeoutInterval = timeout },
        )
        let response = await dataRequest
            .serializingData(automaticallyCancelling: true, emptyResponseCodes: [200, 204, 205])
            .response
        try validate(response: response.response, data: response.data, error: response.error)
    }

    private func decodeResponse<T: Decodable & Sendable>(_ request: DataRequest) async throws -> T {
        let response = await request.serializingData(automaticallyCancelling: true).response
        try validate(response: response.response, data: response.data, error: response.error)

        guard let data = response.data else {
            throw KotoTVAPIError.decodingFailed("Empty response body")
        }
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            AppLogger.error("Decode failed for \(T.self): \(error.localizedDescription)")
            throw KotoTVAPIError.decodingFailed(error.localizedDescription)
        }
    }

    private func validate(response: HTTPURLResponse?, data: Data?, error: AFError?) throws {
        if let http = response {
            guard (200 ..< 300).contains(http.statusCode) else {
                let envelope = data.flatMap { try? decoder.decode(APIErrorEnvelope.self, from: $0) }
                let rawMessage = data.flatMap { String(data: $0, encoding: .utf8) }
                let message = envelope?.error?.message ?? rawMessage
                AppLogger.warning("HTTP \(http.statusCode): \(message ?? "<empty>")")
                throw KotoTVAPIError.httpStatus(code: http.statusCode, message: message)
            }
            return
        }
        if let error {
            AppLogger.warning("Network error: \(error.localizedDescription)")
            throw KotoTVAPIError.network(error.localizedDescription)
        }
        throw KotoTVAPIError.network("Invalid HTTP response")
    }

    private func sseStream<T: Decodable & Sendable>(
        path: String,
        as _: T.Type,
    ) -> AsyncThrowingStream<T, any Error> {
        let endpoint = endpoint
        let session = sseSession
        let bearerToken = currentToken()
        let decoder = KotoTVDateCoding.makeDecoder()

        return AsyncThrowingStream { continuation in
            let task = Task {
                guard let url = endpoint.url(path: path) else {
                    continuation.finish(throwing: KotoTVAPIError.invalidURL(path))
                    return
                }
                var request = URLRequest(url: url)
                request.httpMethod = "GET"
                request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
                if let bearerToken, !bearerToken.isEmpty {
                    request.setValue("Bearer \(bearerToken)", forHTTPHeaderField: "Authorization")
                }
                request.timeoutInterval = 3_600

                do {
                    let (bytes, response) = try await session.bytes(for: request)
                    if let http = response as? HTTPURLResponse, !(200 ..< 300).contains(http.statusCode) {
                        continuation.finish(throwing: KotoTVAPIError.httpStatus(code: http.statusCode, message: nil))
                        return
                    }

                    for try await line in bytes.lines {
                        if Task.isCancelled { break }
                        guard line.hasPrefix("data:") else { continue }
                        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                        guard !payload.isEmpty, let data = payload.data(using: .utf8) else { continue }
                        if let decoded = try? decoder.decode(T.self, from: data) {
                            continuation.yield(decoded)
                        }
                    }
                    continuation.finish()
                } catch {
                    if !Task.isCancelled {
                        continuation.finish(throwing: error)
                    } else {
                        continuation.finish()
                    }
                }
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }
}
