import Foundation
@testable import KotoTVCore
import Testing

@Suite("KotoTVCore DTO & Endpoint Tests")
struct DTOCodableTests {
    let decoder = KotoTVDateCoding.makeDecoder()

    @Test("Decodes ChannelListResponse matching KotoTV server DTO")
    func decodeChannelList() throws {
        let json = """
        {
          "channels": [
            {
              "id": "3273601024",
              "type": "GR",
              "serviceId": 1024,
              "networkId": 32736,
              "name": "NHK総合1・東京",
              "channelNumber": "27",
              "hasLogo": true,
              "currentProgram": {
                "id": "327360102400123",
                "title": "NHKニュース7",
                "startAt": "2026-04-21T10:00:00.000Z",
                "endAt": "2026-04-21T10:30:00.000Z",
                "synopsis": "最新ニュース"
              },
              "nextProgram": null
            }
          ],
          "updatedAt": "2026-04-21T10:15:00.500Z"
        }
        """
        let data = Data(json.utf8)
        let response = try decoder.decode(ChannelListResponse.self, from: data)
        #expect(response.channels.count == 1)
        #expect(response.channels[0].type == .gr)
        #expect(response.channels[0].currentProgram?.title == "NHKニュース7")
        #expect(response.channels[0].nextProgram == nil)
    }

    @Test("Decodes StreamInfo and RecordingEvent SSE payloads")
    func decodeSSEPayloads() throws {
        let streamInfoJSON = """
        {
          "codec": "hevc",
          "resolution": "1920x1080",
          "bitrate": 5820,
          "fps": 29.97,
          "hwAccel": "nvenc",
          "viewerCount": 2,
          "droppedFrames": 0,
          "bufferSec": 0
        }
        """
        let info = try decoder.decode(StreamInfo.self, from: Data(streamInfoJSON.utf8))
        #expect(info.codec == .hevc)
        #expect(info.hwAccel == .nvenc)
        #expect(info.withClientBuffer(3.5).bufferSec == 3.5)

        let eventJSON = """
        {
          "type": "thumbnail-ready",
          "recordingId": "22222222-2222-2222-2222-222222222202",
          "thumbnailUrl": "/api/recordings/22222222-2222-2222-2222-222222222202/thumbnail.jpg"
        }
        """
        let event = try decoder.decode(RecordingEvent.self, from: Data(eventJSON.utf8))
        #expect(event == .thumbnailReady(
            recordingId: "22222222-2222-2222-2222-222222222202",
            thumbnailUrl: "/api/recordings/22222222-2222-2222-2222-222222222202/thumbnail.jpg",
        ))
    }

    @Test("Normalizes ServerEndpoint and resolves relative media paths")
    func serverEndpointResolution() {
        let endpoint = ServerEndpoint(rawString: "192.168.1.50:11575/")
        #expect(endpoint?.baseURL.absoluteString == "http://192.168.1.50:11575")
        #expect(endpoint?.displayHost == "192.168.1.50:11575")

        let resolved = endpoint?.resolveMediaURL("/api/streams/abc-123/playlist.m3u8")
        #expect(resolved?.absoluteString == "http://192.168.1.50:11575/api/streams/abc-123/playlist.m3u8")

        let absolute = endpoint?.resolveMediaURL("https://example.com/live/master.m3u8")
        #expect(absolute?.absoluteString == "https://example.com/live/master.m3u8")
    }

    @Test("Formats Japanese duration labels without clock ambiguity")
    func japaneseDurationFormatting() {
        #expect(KotoTVFormatters.japaneseDurationLabel(seconds: 1_200) == "20分")
        #expect(KotoTVFormatters.japaneseDurationLabel(seconds: 3_600) == "1時間")
        #expect(KotoTVFormatters.japaneseDurationLabel(seconds: 5_400) == "1時間30分")
        #expect(KotoTVFormatters.japaneseDurationLabel(seconds: 7_200) == "2時間")
    }

    @Test(
        "Parses ISO8601 with/without fractional seconds and Z/+09:00 offsets",
        arguments: [
            ("2026-04-21T10:00:00.000Z", 1_776_765_600.0),
            ("2026-04-21T10:00:00Z", 1_776_765_600.0),
            ("2026-04-21T19:00:00+09:00", 1_776_765_600.0),
            ("2026-04-21T19:00:00.500+09:00", 1_776_765_600.5),
            ("2026-04-21T10:00:00.123Z", 1_776_765_600.123),
        ],
    )
    func parseISO8601Variants(input: String, expected: Double) throws {
        let date = try #require(KotoTVDateCoding.parseISO8601(input))
        #expect(abs(date.timeIntervalSince1970 - expected) < 0.000_5)
    }

    @Test("Rejects malformed ISO8601 strings")
    func parseISO8601Rejects() {
        #expect(KotoTVDateCoding.parseISO8601("not-a-date") == nil)
        #expect(KotoTVDateCoding.parseISO8601("2026-04-21") == nil)
    }

    @Test("Round-trips dates through the shared encoder/decoder with millisecond precision")
    func iso8601RoundTrip() throws {
        let original = Date(timeIntervalSince1970: 1_776_765_600.25)
        let formatted = KotoTVDateCoding.formatISO8601(original)
        #expect(formatted == "2026-04-21T10:00:00.250Z")
        #expect(KotoTVDateCoding.parseISO8601(formatted) == original)

        struct Box: Codable, Equatable { let at: Date }
        for input in ["2026-04-21T19:00:00+09:00", "2026-04-21T10:00:00Z", "2026-04-21T10:00:00.250Z"] {
            let decoded = try decoder.decode(Box.self, from: Data(#"{"at":"\#(input)"}"#.utf8))
            let encoded = try KotoTVDateCoding.makeEncoder().encode(decoded)
            #expect(try decoder.decode(Box.self, from: encoded) == decoded)
        }
    }
}
