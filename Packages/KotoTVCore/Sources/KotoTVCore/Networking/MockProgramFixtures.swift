import Foundation

enum MockProgramFixtures {
    struct ProgramTemplate: Sendable {
        let title: String
        let description: String
        let genres: [String]
    }

    static let templatesByChannel: [String: [ProgramTemplate]] = [
        "3273601024": [
            ProgramTemplate(title: "NHKニュース7", description: "国内外の最新ニュースをわかりやすく詳しくお伝えします。", genres: ["ニュース／報道"]),
            ProgramTemplate(title: "クローズアップ現代", description: "いま社会で起きている変化の背景を深掘り取材で伝えます。", genres: ["ドキュメンタリー／教養"]),
            ProgramTemplate(title: "ブラタモリ", description: "街歩きの達人が歴史や地形の謎を解き明かします。", genres: ["バラエティ", "ドキュメンタリー／教養"]),
            ProgramTemplate(title: "ニュースウオッチ9", description: "一日の動きを多角的に分析する夜の大型報道番組。", genres: ["ニュース／報道"]),
        ],
        "3273701032": [
            ProgramTemplate(title: "デザインあ neo", description: "身の回りのデザインを観察し、思考を深める番組。", genres: ["趣味／教育"]),
            ProgramTemplate(title: "100分de名著", description: "古今東西の名著を4回に分けてわかりやすく読み解きます。", genres: ["ドキュメンタリー／教養"]),
            ProgramTemplate(title: "クラシックTV", description: "音楽の奥深さと楽しさをゲストと語り合う音楽教養番組。", genres: ["音楽"]),
        ],
        "3273801040": [
            ProgramTemplate(title: "世界一受けたい授業", description: "各界のスペシャリストが驚きの知識をわかりやすく講義。", genres: ["バラエティ"]),
            ProgramTemplate(title: "金曜ロードショー『星を継ぐ旅』", description: "壮大な宇宙を舞台にしたSFアドベンチャー名作を本編ノーカット放送。", genres: ["映画", "アニメ／特撮"]),
            ProgramTemplate(title: "news zero", description: "きょうの出来事と明日につながる視点をライブでお届け。", genres: ["ニュース／報道"]),
        ],
        "3273901048": [
            ProgramTemplate(title: "報道ステーション", description: "政治・経済・スポーツの最新情報をライブ取材で伝えます。", genres: ["ニュース／報道", "スポーツ"]),
            ProgramTemplate(title: "アメトーーク！", description: "共通の趣味やテーマを持つ芸人たちが熱いトークを展開。", genres: ["バラエティ"]),
            ProgramTemplate(title: "ミュージックステーション", description: "話題のアーティストが生ライブパフォーマンスを披露。", genres: ["音楽"]),
        ],
        "3274001056": [
            ProgramTemplate(title: "マツコの知らない世界", description: "ある分野を極めたゲストがディープな魅力をプレゼン。", genres: ["バラエティ"]),
            ProgramTemplate(title: "金曜ドラマ『深夜のコードレビュー』", description: "小さな開発スタジオを舞台にしたヒューマン群像劇。", genres: ["ドラマ"]),
            ProgramTemplate(title: "NEWS23", description: "今日起きたニュースの核心をスタジオから解説。", genres: ["ニュース／報道"]),
        ],
        "3274101064": [
            ProgramTemplate(title: "ガイアの夜明け", description: "経済の現場で奮闘する人々の挑戦を追うドキュメンタリー。", genres: ["ドキュメンタリー／教養"]),
            ProgramTemplate(title: "WBS ワールドビジネスサテライト", description: "最新テック・金融・産業動向を深掘りする経済報道番組。", genres: ["ニュース／報道"]),
            ProgramTemplate(title: "孤独のグルメ Season 11", description: "仕事の合間に立ち寄る絶品の一人飯を堪能。", genres: ["ドラマ"]),
        ],
        "3274201072": [
            ProgramTemplate(title: "めざましテレビ 特別編", description: "エンタメ・カルチャーの最新トレンドをお届け。", genres: ["情報／ワイドショー"]),
            ProgramTemplate(title: "木曜劇場『光のポート』", description: "港町の小さな灯台を守る人々の静かで熱い物語。", genres: ["ドラマ"]),
            ProgramTemplate(title: "FNN Live News α", description: "働く人のための最新ビジネス＆ニュース。", genres: ["ニュース／報道"]),
        ],
        "400101": [
            ProgramTemplate(title: "BS世界のドキュメンタリー", description: "世界各地の秀逸なノンフィクション作品を放送。", genres: ["ドキュメンタリー／教養"]),
            ProgramTemplate(title: "プレミアムシネマ『夜明けのシネマ』", description: "名匠が手がけた傑作映画を高画質でお届け。", genres: ["映画"]),
            ProgramTemplate(title: "ワイルドライフ", description: "大自然に生きる野生動物たちの決定的瞬間を捉えます。", genres: ["ドキュメンタリー／教養"]),
        ],
        "400211": [
            ProgramTemplate(title: "アニメ『星空のアリア』第8話", description: "音楽と青春が交差するオリジナルアニメーション最新話。", genres: ["アニメ／特撮"]),
            ProgramTemplate(title: "アニメ『クロックワーク・シティ』第4話", description: "蒸気と歯車の都市を舞台にした冒険活劇。", genres: ["アニメ／特撮"]),
            ProgramTemplate(title: "BS11ニュース", description: "国内外の重要ニュースをコンパクトにお伝えします。", genres: ["ニュース／報道"]),
        ],
        "600333": [
            ProgramTemplate(title: "AT-X セレクション『蒼穹のフロンティア』", description: "人気SFアニメシリーズを一挙放送。", genres: ["アニメ／特撮"]),
            ProgramTemplate(title: "声優バラエティ ナイトセッション", description: "人気声優陣によるトーク＆企画バラエティ。", genres: ["バラエティ", "アニメ／特撮"]),
        ],
    ]

    static func sampleSchedules(now: Date) -> [RecordingSchedule] {
        let roundedNow = Date(timeIntervalSince1970: floor(now.timeIntervalSince1970 / 300) * 300)
        return [
            RecordingSchedule(
                id: "11111111-1111-1111-1111-111111111103",
                channelId: "3273601024",
                programId: "p-nhk-1",
                title: "NHKスペシャル『深海6000メートルの記録』",
                startAt: roundedNow.addingTimeInterval(-20 * 60),
                endAt: roundedNow.addingTimeInterval(30 * 60),
                status: .recording,
            ),
            RecordingSchedule(
                id: "11111111-1111-1111-1111-111111111101",
                channelId: "400211",
                programId: "prog-aria-09",
                title: "アニメ『星空のアリア』第9話",
                startAt: roundedNow.addingTimeInterval(3_600 * 3),
                endAt: roundedNow.addingTimeInterval(3_600 * 3.5),
                status: .pending,
            ),
            RecordingSchedule(
                id: "11111111-1111-1111-1111-111111111102",
                channelId: "3274101064",
                programId: "prog-gaia-next",
                title: "ガイアの夜明け【次世代モビリティの挑戦】",
                startAt: roundedNow.addingTimeInterval(3_600 * 14),
                endAt: roundedNow.addingTimeInterval(3_600 * 15),
                status: .pending,
            ),
        ]
    }

    static func sampleRecordings(now: Date) -> [Recording] {
        [
            Recording(
                id: "22222222-2222-2222-2222-222222222201",
                scheduleId: "11111111-1111-1111-1111-111111111103",
                channelId: "3273601024",
                title: "NHKスペシャル『深海6000メートルの記録』",
                startedAt: now.addingTimeInterval(-1_200),
                endedAt: nil,
                filePath: "/recordings/nhk-special.mp4",
                sizeBytes: 1_240_000_000,
                durationSec: 1_200,
                thumbnailUrl: nil,
                status: .recording,
            ),
            Recording(
                id: "22222222-2222-2222-2222-222222222202",
                scheduleId: "11111111-1111-1111-1111-111111111099",
                channelId: "400211",
                title: "アニメ『星空のアリア』第8話「残響のステージ」",
                startedAt: now.addingTimeInterval(-3_600 * 18),
                endedAt: now.addingTimeInterval(-3_600 * 17.5),
                filePath: "/recordings/aria-08.mp4",
                sizeBytes: 980_000_000,
                durationSec: 1_800,
                thumbnailUrl: nil,
                status: .completed,
            ),
            Recording(
                id: "22222222-2222-2222-2222-222222222203",
                scheduleId: "11111111-1111-1111-1111-111111111098",
                channelId: "3273801040",
                title: "金曜ロードショー『星を継ぐ旅』",
                startedAt: now.addingTimeInterval(-3_600 * 42),
                endedAt: now.addingTimeInterval(-3_600 * 40),
                filePath: "/recordings/star-voyage.mp4",
                sizeBytes: 4_850_000_000,
                durationSec: 7_200,
                thumbnailUrl: nil,
                status: .completed,
            ),
            Recording(
                id: "22222222-2222-2222-2222-222222222204",
                scheduleId: "11111111-1111-1111-1111-111111111097",
                channelId: "400101",
                title: "BS世界のドキュメンタリー『アルプス氷河の記憶』",
                startedAt: now.addingTimeInterval(-3_600 * 72),
                endedAt: now.addingTimeInterval(-3_600 * 71),
                filePath: "/recordings/alps-glacier.mp4",
                sizeBytes: 2_310_000_000,
                durationSec: 3_600,
                thumbnailUrl: nil,
                status: .completed,
            ),
        ]
    }
}
