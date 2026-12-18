import Foundation
@testable import KotoTVCore
import Testing

private final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

@Suite("KotoTVAPIClient Tests", .serialized)
struct KotoTVAPIClientTests {
    private func makeClient() -> KotoTVAPIClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        let endpoint = ServerEndpoint(rawString: "http://kototv.local:11575")!
        return KotoTVAPIClient(endpoint: endpoint, sessionConfiguration: config)
    }

    @Test("Starts live stream and parses sessionId and playlistUrl")
    func startLiveStream() async throws {
        StubURLProtocol.handler = { request in
            #expect(request.httpMethod == "POST")
            #expect(request.url?.path == "/api/streams/live/3273601024")
            let sessionId = "00000000-0000-0000-0000-000000000001"
            let body = """
            {"sessionId":"\(sessionId)","playlistUrl":"/api/streams/\(sessionId)/playlist.m3u8"}
            """
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 201,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"],
            )!
            return (response, Data(body.utf8))
        }

        let client = makeClient()
        let result = try await client.startLiveStream(channelId: "3273601024", codec: .hevc, quality: .high)
        #expect(result.sessionId == "00000000-0000-0000-0000-000000000001")
        #expect(client.resolveMediaURL(result.playlistUrl)?.absoluteString ==
            "http://kototv.local:11575/api/streams/00000000-0000-0000-0000-000000000001/playlist.m3u8")
    }

    @Test("Maps HTTP error envelope into KotoTVAPIError.httpStatus")
    func mapsHTTPError() async {
        StubURLProtocol.handler = { request in
            let body = """
            {"error":{"code":502,"message":"mirakc unavailable"}}
            """
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 502,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"],
            )!
            return (response, Data(body.utf8))
        }

        let client = makeClient()
        await #expect(throws: KotoTVAPIError.httpStatus(code: 502, message: "mirakc unavailable")) {
            _ = try await client.fetchChannels()
        }
    }

    @Test("MockKotoTVClient supports full core workflow")
    func mockClientWorkflow() async throws {
        let mock = MockKotoTVClient()
        let channels = try await mock.fetchChannels()
        #expect(!channels.channels.isEmpty)

        let stream = try await mock.startLiveStream(channelId: channels.channels[0].id, codec: .hevc, quality: .mid)
        #expect(!stream.sessionId.isEmpty)
        try await mock.releaseStream(sessionId: stream.sessionId)

        let health = try await mock.fetchHealth()
        #expect(health.overallLevel == .ok)

        let qc = try await mock.initiateQuickConnect(device: DeviceIdentity(deviceName: "Apple TV", platform: "tvOS"))
        #expect(qc.code.count == 6)
        #expect(qc.formattedCode.contains(" "))
        let authorized = try await mock.authorizeQuickConnect(code: qc.formattedCode)
        #expect(authorized.authorized)
        let status = try await mock.pollQuickConnectStatus(secret: qc.secret)
        #expect(status.status == .authorized)
        let tokenResponse = try await mock.exchangeQuickConnect(secret: qc.secret)
        #expect(!tokenResponse.token.isEmpty)
    }
}
