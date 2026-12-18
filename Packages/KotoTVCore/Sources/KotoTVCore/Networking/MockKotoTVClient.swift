import Foundation

/// Demo / preview client backed by realistic Japanese TV fixtures and Apple's public HLS sample stream.
public actor MockKotoTVClient: KotoTVClientProtocol {
    struct QuickConnectEntry {
        let code: String
        let device: DeviceIdentity
        var status: QuickConnectState
        let expiresAt: Date
    }

    public nonisolated let endpoint: ServerEndpoint

    public nonisolated func channelLogoURL(for _: Channel) -> URL? {
        nil
    }

    var demoSessions: [UserSessionInfo] = [
        UserSessionInfo(
            id: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1",
            deviceName: "iPhone 18 Pro",
            platform: "iOS",
            clientName: "KotoTV iPhone",
            lastUsedAt: .now,
            expiresAt: .now.addingTimeInterval(86_400 * 30),
            createdAt: .now.addingTimeInterval(-3_600),
            isCurrent: true,
        ),
        UserSessionInfo(
            id: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2",
            deviceName: "Living Room Apple TV",
            platform: "tvOS",
            clientName: "KotoTV Apple TV",
            lastUsedAt: .now.addingTimeInterval(-1_800),
            expiresAt: .now.addingTimeInterval(86_400 * 28),
            createdAt: .now.addingTimeInterval(-86_400 * 2),
            isCurrent: false,
        ),
    ]
    var quickConnectEntries: [String: QuickConnectEntry] = [:]

    let demoUser = AuthUser(
        id: "99999999-9999-9999-9999-999999999999",
        username: "demo",
        displayName: "デモユーザー",
        role: .admin,
        disabled: false,
    )

    private var customSchedules: [RecordingSchedule] = []
    private var deletedScheduleIds: Set<String> = []
    private var activeStreams: [String: (codec: StreamCodec, quality: StreamQuality)] = [:]

    public init(endpoint: ServerEndpoint = ServerEndpoint(baseURL: URL(string: "http://kototv.local:11575")!)) {
        self.endpoint = endpoint
    }

    public func fetchStatus() async throws -> ServerStatusResponse {
        ServerStatusResponse(status: "ok", timestamp: .now)
    }

    public func fetchVersion() async throws -> ServerVersionResponse {
        ServerVersionResponse(version: "demo-0.9.0")
    }

    public func fetchHealth() async throws -> HealthResponse {
        HealthResponse(
            mirakc: VersionedSubsystemStatus(status: .ok, detail: "mirakc 3.4.0 (Demo)", version: "3.4.0"),
            postgres: VersionedSubsystemStatus(status: .ok, detail: "PostgreSQL 17.2", version: "PostgreSQL 17.2"),
            ffmpeg: SubsystemStatus(status: .ok, detail: "ffmpeg 7.1 (NVENC ready)"),
            tuners: TunersStatus(
                status: .ok,
                detail: "3/4 free",
                devices: [
                    TunerDevice(name: "PX-W3U4 #1 (T0)", types: ["GR"], command: "recdvb --b25", isFree: false),
                    TunerDevice(name: "PX-W3U4 #2 (T1)", types: ["GR"], command: "recdvb --b25", isFree: true),
                    TunerDevice(name: "PX-W3U4 #3 (S0)", types: ["BS", "CS"], command: "recdvb --b25", isFree: true),
                    TunerDevice(name: "PX-W3U4 #4 (S1)", types: ["BS", "CS"], command: "recdvb --b25", isFree: true),
                ],
            ),
            disk: DiskStatus(
                status: .ok,
                detail: "1.4 TB free of 2.0 TB",
                breakdown: DiskBreakdown(
                    recordings: 540_000_000_000,
                    hlsTmpfs: 128_000_000,
                    free: 1_460_000_000_000,
                    total: 2_000_000_000_000,
                ),
            ),
            runtime: RuntimeStatus(name: "Bun", version: "1.2.4"),
        )
    }

    public func fetchHealthLogs(subsystem: LogSubsystem) async throws -> HealthLogsResponse {
        let now = KotoTVDateCoding.formatISO8601(.now)
        return HealthLogsResponse(lines: [
            LogLine(ts: now, level: "info", message: "[\(subsystem.rawValue)] subsystem healthy (demo mode)"),
            LogLine(ts: now, level: "info", message: "[\(subsystem.rawValue)] EPG cache synced: 1,240 programs indexed"),
            LogLine(ts: now, level: "debug", message: "[\(subsystem.rawValue)] active live sessions: \(activeStreams.count)"),
        ])
    }

    public func fetchChannels(type: ChannelType?) async throws -> ChannelListResponse {
        let all = MockFixtures.sampleChannels(now: .now)
        let filtered = type == nil ? all : all.filter { $0.type == type }
        return ChannelListResponse(channels: filtered, updatedAt: .now)
    }

    public func fetchPrograms(
        channelId: String?,
        startAt: Date,
        endAt: Date,
    ) async throws -> ProgramListResponse {
        let channels = MockFixtures.sampleChannels(now: .now)
        let targetChannels = channelId == nil ? channels : channels.filter { $0.id == channelId }
        var result: [Program] = []

        let calendar = Calendar.current
        let baseStart = calendar.date(bySetting: .minute, value: 0, of: startAt) ?? startAt

        for channel in targetChannels {
            let templates = MockProgramFixtures.templatesByChannel[channel.id] ?? [
                MockProgramFixtures.ProgramTemplate(
                    title: "\(channel.name) ライブ放送",
                    description: "現在放送中の特集番組です。",
                    genres: ["情報／ワイドショー"],
                ),
            ]
            let defaultGenre = templates.first?.genres ?? ["情報／ワイドショー"]
            var cursor = baseStart
            var index = 0

            if let current = channel.currentProgram, current.endAt > startAt, current.startAt < endAt {
                result.append(
                    Program(
                        id: current.id,
                        channelId: channel.id,
                        title: current.title,
                        description: current.synopsis,
                        startAt: current.startAt,
                        endAt: current.endAt,
                        genres: defaultGenre,
                        isRecordable: false,
                    ),
                )
                cursor = current.endAt
            }

            if let next = channel.nextProgram, next.endAt > startAt, next.startAt < endAt {
                let nextGenre = templates.dropFirst().first?.genres ?? defaultGenre
                result.append(
                    Program(
                        id: next.id,
                        channelId: channel.id,
                        title: next.title,
                        description: next.synopsis,
                        startAt: next.startAt,
                        endAt: next.endAt,
                        genres: nextGenre,
                        isRecordable: next.startAt > .now,
                    ),
                )
                cursor = next.endAt
                index = 2
            }

            while cursor < endAt {
                let durationMinutes = [30, 60, 60, 90, 45][index % 5]
                let nextCursor = cursor.addingTimeInterval(TimeInterval(durationMinutes * 60))
                let tpl = templates[index % templates.count]
                if nextCursor > startAt && cursor < endAt {
                    result.append(
                        Program(
                            id: "\(channel.id)-\(Int(cursor.timeIntervalSince1970))",
                            channelId: channel.id,
                            title: tpl.title,
                            description: tpl.description,
                            startAt: cursor,
                            endAt: nextCursor,
                            genres: tpl.genres,
                            isRecordable: cursor > .now,
                        ),
                    )
                }
                cursor = nextCursor
                index += 1
            }
        }

        result.sort { $0.startAt < $1.startAt }
        return ProgramListResponse(programs: result)
    }

    public func startLiveStream(
        channelId _: String,
        codec: StreamCodec,
        quality: StreamQuality,
    ) async throws -> StartStreamResponse {
        let sessionId = UUID().uuidString.lowercased()
        activeStreams[sessionId] = (codec, quality)
        return StartStreamResponse(sessionId: sessionId, playlistUrl: MockFixtures.sampleStreamURL)
    }

    public func startRecordingStream(recordingId _: String) async throws -> StartStreamResponse {
        let sessionId = UUID().uuidString.lowercased()
        activeStreams[sessionId] = (.hevc, .high)
        return StartStreamResponse(sessionId: sessionId, playlistUrl: MockFixtures.sampleStreamURL)
    }

    public func releaseStream(sessionId: String) async throws {
        activeStreams.removeValue(forKey: sessionId)
    }

    public nonisolated func streamInfoEvents(sessionId: String) -> AsyncThrowingStream<StreamInfo, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                let config = await self.streamConfig(for: sessionId)
                let resolution = switch config.quality {
                    case .low: "854x480"
                    case .mid: "1280x720"
                    case .high: "1920x1080"
                }
                while !Task.isCancelled {
                    let jitter = Int.random(in: -180 ... 220)
                    let info = StreamInfo(
                        codec: config.codec,
                        resolution: resolution,
                        bitrate: max(800, config.quality.targetBitrateKbps + jitter),
                        fps: 29.97,
                        hwAccel: .nvenc,
                        viewerCount: 1,
                        droppedFrames: 0,
                        bufferSec: 0,
                    )
                    continuation.yield(info)
                    try? await Task.sleep(for: .seconds(1))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func streamConfig(for sessionId: String) -> (codec: StreamCodec, quality: StreamQuality) {
        activeStreams[sessionId] ?? (.hevc, .high)
    }

    public func fetchRecordings() async throws -> RecordingListResponse {
        let now = Date.now
        let schedules = (MockProgramFixtures.sampleSchedules(now: now) + customSchedules)
            .filter { !deletedScheduleIds.contains($0.id) }
            .sorted { $0.startAt < $1.startAt }
        return RecordingListResponse(
            schedules: schedules,
            recordings: MockProgramFixtures.sampleRecordings(now: now),
        )
    }

    public func fetchRecording(id: String) async throws -> Recording {
        let list = try await fetchRecordings()
        guard let found = list.recordings.first(where: { $0.id == id }) else {
            throw KotoTVAPIError.httpStatus(code: 404, message: "recording not found")
        }
        return found
    }

    public func createRecordingSchedule(_ request: CreateRecordingScheduleRequest) async throws -> RecordingSchedule {
        let schedule = RecordingSchedule(
            id: UUID().uuidString.lowercased(),
            channelId: request.channelId,
            programId: request.programId,
            title: request.title,
            startAt: request.startAt,
            endAt: request.endAt,
            status: .pending,
            encodeProfileId: request.encodeProfileId,
        )
        customSchedules.append(schedule)
        return schedule
    }

    public func deleteRecordingSchedule(scheduleId: String) async throws {
        deletedScheduleIds.insert(scheduleId)
        customSchedules.removeAll { $0.id == scheduleId }
    }

    public nonisolated func recordingEvents() -> AsyncThrowingStream<RecordingEvent, any Error> {
        AsyncThrowingStream { continuation in
            continuation.onTermination = { _ in }
        }
    }

    public nonisolated func resolveMediaURL(_ pathOrURL: String) -> URL? {
        if let url = URL(string: pathOrURL), url.scheme != nil {
            return url
        }
        return endpoint.resolveMediaURL(pathOrURL)
    }
}
