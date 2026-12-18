import Foundation

enum MockFixtures {
    static let sampleStreamURL =
        "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/master.m3u8"

    static func sampleChannels(now: Date = .now) -> [Channel] {
        // Round reference time to 5-minute broadcast boundaries so demo schedules look authentic.
        let roundedNow = Date(timeIntervalSince1970: floor(now.timeIntervalSince1970 / 300) * 300)
        return samplePublicTerrestrialChannels(now: roundedNow)
            + sampleCommercialTerrestrialChannels(now: roundedNow)
            + sampleSatelliteChannels(now: roundedNow)
    }

    private static func makeProgram(
        _ id: String,
        _ title: String,
        window: ClosedRange<Double>,
        synopsis: String,
        now: Date,
    ) -> ProgramSummary {
        ProgramSummary(
            id: id,
            title: title,
            startAt: now.addingTimeInterval(window.lowerBound * 60),
            endAt: now.addingTimeInterval(window.upperBound * 60),
            synopsis: synopsis,
        )
    }

    private static func samplePublicTerrestrialChannels(now: Date) -> [Channel] {
        [
            Channel(
                id: "3273601024",
                type: .gr,
                serviceId: 1024,
                networkId: 32736,
                name: "NHK総合1・東京",
                channelNumber: "011",
                hasLogo: true,
                currentProgram: makeProgram(
                    "p-nhk-1",
                    "NHKスペシャル『深海6000メートルの記録』",
                    window: -20 ... 30,
                    synopsis: "最新鋭の無人探査機が捉えた深海の生態系と海底火山の神秘に迫る。",
                    now: now,
                ),
                nextProgram: makeProgram(
                    "p-nhk-2",
                    "ニュースウオッチ9",
                    window: 30 ... 90,
                    synopsis: "今日の重要ニュースを深掘り解説。",
                    now: now,
                ),
            ),
            Channel(
                id: "3273701032",
                type: .gr,
                serviceId: 1032,
                networkId: 32737,
                name: "NHKEテレ1東京",
                channelNumber: "021",
                hasLogo: true,
                currentProgram: makeProgram(
                    "p-etv-1",
                    "クラシックTV「映画音楽の魔法」",
                    window: -15 ... 15,
                    synopsis: "時代を超えて愛されるシネマサウンドの秘密をピアノ生演奏とともに紐解く。",
                    now: now,
                ),
                nextProgram: makeProgram(
                    "p-etv-2",
                    "100分de名著",
                    window: 15 ... 40,
                    synopsis: "古典から現代を見つめる25分。",
                    now: now,
                ),
            ),
            Channel(
                id: "3273801040",
                type: .gr,
                serviceId: 1040,
                networkId: 32738,
                name: "日テレ1",
                channelNumber: "041",
                hasLogo: true,
                currentProgram: makeProgram(
                    "p-ntv-1",
                    "金曜ロードショー『星を継ぐ旅』",
                    window: -40 ... 80,
                    synopsis: "遠い銀河へ旅立つ探査船のクルーたちが織りなす感動のSF大作。",
                    now: now,
                ),
                nextProgram: makeProgram(
                    "p-ntv-2",
                    "news zero",
                    window: 80 ... 140,
                    synopsis: "きょうの出来事をライブでお伝えします。",
                    now: now,
                ),
            ),
        ]
    }

    private static func sampleCommercialTerrestrialChannels(now: Date) -> [Channel] {
        [
            Channel(
                id: "3273901048",
                type: .gr,
                serviceId: 1048,
                networkId: 32739,
                name: "テレビ朝日",
                channelNumber: "051",
                hasLogo: true,
                currentProgram: makeProgram(
                    "p-ex-1",
                    "ミュージックステーション 2時間スペシャル",
                    window: -35 ... 85,
                    synopsis: "豪華アーティストが集結し、最新ヒット曲を生パフォーマンス。",
                    now: now,
                ),
                nextProgram: makeProgram(
                    "p-ex-2",
                    "報道ステーション",
                    window: 85 ... 160,
                    synopsis: "最新ニュースとスポーツをライブで。",
                    now: now,
                ),
            ),
            Channel(
                id: "3274001056",
                type: .gr,
                serviceId: 1056,
                networkId: 32740,
                name: "TBS1",
                channelNumber: "061",
                hasLogo: true,
                currentProgram: makeProgram(
                    "p-tbs-1",
                    "金曜ドラマ『深夜のコードレビュー』第6話",
                    window: -25 ... 30,
                    synopsis: "リリース直前の障害を前に、チームが下した決断とは。",
                    now: now,
                ),
                nextProgram: makeProgram(
                    "p-tbs-2",
                    "NEWS23",
                    window: 30 ... 85,
                    synopsis: "夜の最新ニュース。",
                    now: now,
                ),
            ),
            Channel(
                id: "3274101064",
                type: .gr,
                serviceId: 1064,
                networkId: 32741,
                name: "テレ東",
                channelNumber: "071",
                hasLogo: true,
                currentProgram: makeProgram(
                    "p-tx-1",
                    "ガイアの夜明け【国産半導体・逆襲の現場】",
                    window: -20 ... 35,
                    synopsis: "世界市場に挑む技術者たちの舞台裏に独占密着。",
                    now: now,
                ),
                nextProgram: makeProgram(
                    "p-tx-2",
                    "WBS ワールドビジネスサテライト",
                    window: 35 ... 95,
                    synopsis: "最新経済ニュース。",
                    now: now,
                ),
            ),
            Channel(
                id: "3274201072",
                type: .gr,
                serviceId: 1072,
                networkId: 32742,
                name: "フジテレビ",
                channelNumber: "081",
                hasLogo: true,
                currentProgram: makeProgram(
                    "p-cx-1",
                    "木曜劇場『光のポート』",
                    window: -10 ... 45,
                    synopsis: "港町の小さな灯台を守る人々の静かで熱い物語。",
                    now: now,
                ),
                nextProgram: makeProgram(
                    "p-cx-2",
                    "FNN Live News α",
                    window: 45 ... 90,
                    synopsis: "ビジネスパーソン向け最新ニュース。",
                    now: now,
                ),
            ),
        ]
    }

    private static func sampleSatelliteChannels(now: Date) -> [Channel] {
        [
            Channel(
                id: "400101",
                type: .bs,
                serviceId: 101,
                networkId: 4,
                name: "NHK BS",
                channelNumber: "101",
                hasLogo: true,
                currentProgram: makeProgram(
                    "p-bs1-1",
                    "プレミアムシネマ『夜明けのシネマ』",
                    window: -50 ... 70,
                    synopsis: "美しい映像美で描く名作ロードムービー。",
                    now: now,
                ),
                nextProgram: makeProgram(
                    "p-bs1-2",
                    "ワイルドライフ",
                    window: 70 ... 130,
                    synopsis: "大自然の野生動物に迫る。",
                    now: now,
                ),
            ),
            Channel(
                id: "400211",
                type: .bs,
                serviceId: 211,
                networkId: 4,
                name: "BS11イレブン",
                channelNumber: "211",
                hasLogo: true,
                currentProgram: makeProgram(
                    "p-bs11-1",
                    "アニメ『星空のアリア』第8話",
                    window: -10 ... 20,
                    synopsis: "全国大会を目前に、メンバーそれぞれの想いが交錯する。",
                    now: now,
                ),
                nextProgram: makeProgram(
                    "p-bs11-2",
                    "アニメ『クロックワーク・シティ』第4話",
                    window: 20 ... 50,
                    synopsis: "歯車の塔に隠された秘密が明らかに。",
                    now: now,
                ),
            ),
            Channel(
                id: "600333",
                type: .cs,
                serviceId: 333,
                networkId: 6,
                name: "AT-X",
                channelNumber: "333",
                hasLogo: true,
                currentProgram: makeProgram(
                    "p-atx-1",
                    "『蒼穹のフロンティア』ディレクターズカット版",
                    window: -15 ... 45,
                    synopsis: "人気SFアニメシリーズを無修正・高画質でお届け。",
                    now: now,
                ),
                nextProgram: makeProgram(
                    "p-atx-2",
                    "声優バラエティ ナイトセッション",
                    window: 45 ... 75,
                    synopsis: "人気声優による生収録トーク。",
                    now: now,
                ),
            ),
        ]
    }
}
