import Foundation
@testable import KotoTVCore
import Testing

@Suite("SwiftData KotoTVCacheStore Tests")
struct KotoTVCacheStoreTests {
    @Test("Persists channels in order and isolates records per serverKey")
    func channelsRoundTripAndIsolation() async {
        let store = KotoTVCacheStore.makeInMemory()
        let sample = MockFixtures.sampleChannels(now: .now)
        let subsetA = Array(sample.prefix(3))
        let subsetB = Array(sample.suffix(2))

        await store.saveChannels(subsetA, serverKey: "http://server-a:11575")
        await store.saveChannels(subsetB, serverKey: "http://server-b:11575")

        let loadedA = await store.loadChannels(serverKey: "http://server-a:11575")
        let loadedB = await store.loadChannels(serverKey: "http://server-b:11575")

        #expect(loadedA.map(\.id) == subsetA.map(\.id))
        #expect(loadedB.map(\.id) == subsetB.map(\.id))
    }

    @Test("Queries EPG programs by time range and prunes stale entries")
    func programsTimeWindowAndPruning() async {
        let store = KotoTVCacheStore.makeInMemory()
        let now = Date.now
        let serverKey = "demo"

        let oldProgram = Program(
            id: "prog-old",
            channelId: "ch-1",
            title: "2日前の番組",
            startAt: now.addingTimeInterval(-86_400 * 2),
            endAt: now.addingTimeInterval(-86_400 * 2 + 1_800),
            genres: ["ニュース／報道"],
        )
        let currentProgram = Program(
            id: "prog-now",
            channelId: "ch-1",
            title: "現在放送中",
            startAt: now.addingTimeInterval(-600),
            endAt: now.addingTimeInterval(1_800),
            genres: ["ドラマ"],
        )
        let laterProgram = Program(
            id: "prog-later",
            channelId: "ch-2",
            title: "3時間後の番組",
            startAt: now.addingTimeInterval(3_600 * 3),
            endAt: now.addingTimeInterval(3_600 * 4),
            genres: ["アニメ／特撮"],
        )

        await store.savePrograms(
            [oldProgram, currentProgram, laterProgram],
            serverKey: serverKey,
            windowStart: now.addingTimeInterval(-86_400 * 3),
            windowEnd: now.addingTimeInterval(3_600 * 6),
        )

        let windowPrograms = await store.loadPrograms(
            serverKey: serverKey,
            startAt: now.addingTimeInterval(-1_800),
            endAt: now.addingTimeInterval(3_600 * 5),
        )
        #expect(windowPrograms.map(\.id) == ["prog-now", "prog-later"])

        // Old program (> 24h past endAt) must be pruned automatically
        let allPrograms = await store.loadPrograms(
            serverKey: serverKey,
            startAt: now.addingTimeInterval(-86_400 * 7),
            endAt: now.addingTimeInterval(86_400 * 7),
        )
        #expect(allPrograms.count == 2)
        let stats = await store.stats(serverKey: serverKey)
        #expect(stats.totalBytes > 0)
    }

    @Test("Persists recordings and schedules and clears cleanly")
    func recordingsAndClearAll() async throws {
        let store = KotoTVCacheStore.makeInMemory()
        let mock = MockKotoTVClient()
        let response = try await mock.fetchRecordings()
        let serverKey = "demo"

        await store.saveRecordings(response, serverKey: serverKey)
        let loaded = await store.loadRecordings(serverKey: serverKey)
        #expect(loaded.recordings.count == response.recordings.count)
        #expect(loaded.schedules.count == response.schedules.count)

        await store.clearAll(serverKey: serverKey)
        let afterClear = await store.stats(serverKey: serverKey)
        #expect(afterClear.isEmpty)
    }

    @Test("Window save replaces obsolete rows within the synced window")
    func programsWindowReplacement() async {
        let store = KotoTVCacheStore.makeInMemory()
        let now = Date.now
        let serverKey = "demo"
        let windowStart = now.addingTimeInterval(-3_600)
        let windowEnd = now.addingTimeInterval(3_600 * 6)
        func program(_ id: String, startOffset: TimeInterval) -> Program {
            Program(
                id: id,
                channelId: "ch-1",
                title: id,
                startAt: now.addingTimeInterval(startOffset),
                endAt: now.addingTimeInterval(startOffset + 1_800),
                genres: [],
            )
        }

        await store.savePrograms(
            [program("a", startOffset: 0), program("b", startOffset: 1_800)],
            serverKey: serverKey,
            windowStart: windowStart,
            windowEnd: windowEnd,
        )
        // Second sync for the same window drops "b" and adds "c".
        await store.savePrograms(
            [program("a", startOffset: 0), program("c", startOffset: 3_600)],
            serverKey: serverKey,
            windowStart: windowStart,
            windowEnd: windowEnd,
        )

        let loaded = await store.loadPrograms(serverKey: serverKey, startAt: windowStart, endAt: windowEnd)
        #expect(loaded.map(\.id) == ["a", "c"])
        let channelScoped = await store.loadPrograms(
            serverKey: serverKey,
            channelId: "ch-1",
            startAt: windowStart,
            endAt: windowEnd,
        )
        #expect(channelScoped.count == 2)
    }

    @Test("Stats are per-server and empty for unknown servers")
    func statsIsolation() async {
        let store = KotoTVCacheStore.makeInMemory()
        await store.saveChannels(MockFixtures.sampleChannels(now: .now), serverKey: "a")

        let statsA = await store.stats(serverKey: "a")
        let statsB = await store.stats(serverKey: "b")
        #expect(statsA.totalBytes > 0)
        #expect(statsB.isEmpty)
    }
}
