<img src="assets/icon.svg" width="64" height="64" alt="">

# KotoTV (Apple Native)

mirakc + [KotoTV](https://github.com/tkgstrator/KotoTV) バックエンドに接続してライブテレビ視聴・EPG 番組表・録画視聴を楽しめる、マルチプラットフォーム SwiftUI ネイティブアプリです。

## 対応プラットフォーム

- **iOS 18+**（iPhone）
- **iPadOS 18+**（サイドバー適応タブ＋広画面レイアウト）
- **tvOS 18+**（Apple TV リモコン・フォーカス最適化）
- **macOS 15+**（ネイティブウィンドウ・キーボードザッピング対応）

## 主な機能

- **高密度ライブチャンネルボード**: iPhone では 1 画面に 6〜7 局を表示できる高密度リスト＆2 列グリッド切替（iPad / macOS / tvOS ではワイドカードグリッド）、局種別フィルタ（地デジ / BS / CS / SKY）、最近見たチャンネル、放送中プログレスバー＆残り時間＆次番組表示
- **ネイティブ HLS ライブ視聴 (`AVPlayer` / `AVKit`)**:
  - `POST /api/streams/live/:channelId` → HLS 再生（PiP / AirPlay 対応）
  - iPhone 縦向き時は上部 16:9 映像＋下部常時表示の番組情報＆ワンタップ選局ボード、横向き / iPad / macOS / tvOS ではフルスクリーンシアター＋グラス選局ドロワー＆キーボード上下キー選局
  - 画質（480p / 720p / 1080p）・コーデック（AVC / HEVC）即時切替
  - SSE (`/api/streams/:sessionId/info`) によるリアルタイム診断 HUD（クライアントバッファ秒数オーバーレイ付き）
- **EPG 番組表**: 今日 / 明日 / 明後日の番組表＋「今 / 19時 / 21時」一括ジャンプ＋番組詳細シートからワンタップ視聴・録画予約 (`POST /api/recordings`)
- **録画ライブラリ & VOD 再生**: 高密度録画行／グリッド・日付グループ付き予約一覧（確認付き予約取消対応）・AirPlay / シーク / 10秒戻し / 30秒送り / 倍速再生
- **SwiftData ローカル永続キャッシュ (SWR)**: チャンネル・EPG 番組表・録画・予約をサーバー別に `@ModelActor` でバックグラウンド永続化し、起動時・画面切替時に即描画してから最新データと同期
- **Quick Connect & ユーザー認証**: 6 桁コードで Apple TV / iOS / iPadOS / macOS からパスワード入力なしサインイン（自動ポーリング＆他デバイス承認）、`KeychainAccess` によるトークン安全保存、接続中デバイス一覧＆失効
- **サーバーヘルス監視**: `/api/health`（mirakc / PostgreSQL / FFmpeg / ランタイム / チューナー空き状況 / ストレージ容量）と `/api/health/logs` のリアルタイム閲覧
- **デモモード内蔵**: サーバー未接続時でもサンプル番組・録画・テスト HLS ストリームですぐに全画面を体験可能

## 構成 & 採用ライブラリ (MIT)

- `Packages/KotoTVCore`: 共有 Swift Package（API クライアント・モデル・ロガー・画像キャッシュ・ユニットテスト）
  - [Alamofire](https://github.com/Alamofire/Alamofire) (MIT) — REST API 通信
  - [Kingfisher](https://github.com/onevcat/Kingfisher) (MIT) — サムネイル非同期読み込み＆キャッシュ
  - [SwiftyBeaver](https://github.com/SwiftyBeaver/SwiftyBeaver) (MIT) — 構造化ログ出力 (`AppLogger`)
  - [KeychainAccess](https://github.com/kishikawakatsumi/KeychainAccess) (MIT) — 認証トークンの Keychain 保護
- `App/KotoTV`: マルチプラットフォーム SwiftUI アプリ
- `KotoTV.xcodeproj`: iOS / iPadOS / tvOS / macOS 統合 Xcode プロジェクト

## 開発・検証コマンド

```sh
# 共有パッケージのユニットテスト
swift test --package-path Packages/KotoTVCore

# フォーマット & Lint
swiftformat App Packages/KotoTVCore/Sources Packages/KotoTVCore/Tests
swiftlint lint --config .swiftlint.yml --strict

# Xcode で開く
open KotoTV.xcodeproj
```
