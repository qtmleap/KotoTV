import Foundation

public enum KotoTVAPIError: Error, LocalizedError, Sendable, Equatable {
    case invalidEndpoint
    case invalidURL(String)
    case httpStatus(code: Int, message: String?)
    case decodingFailed(String)
    case network(String)
    case streamUnavailable(String)

    public var errorDescription: String? {
        switch self {
            case .invalidEndpoint:
                String(localized: "サーバーURLが正しくありません。", bundle: .module)
            case let .invalidURL(path):
                String(localized: "リクエストURLの生成に失敗しました: \(path)", bundle: .module)
            case let .httpStatus(code, message):
                if code == 401 {
                    String(localized: "認証に失敗しました。ユーザー名またはパスワードを確認してください。", bundle: .module)
                } else if code == 429 {
                    String(localized: "試行回数が上限に達しました。しばらく待ってから再試行してください。", bundle: .module)
                } else if let message, !message.isEmpty {
                    String(localized: "サーバーエラー (\(code)): \(message)", bundle: .module)
                } else {
                    String(localized: "サーバーエラー (HTTP \(code))", bundle: .module)
                }
            case let .decodingFailed(detail):
                String(localized: "データの解析に失敗しました: \(detail)", bundle: .module)
            case let .network(detail):
                String(localized: "ネットワーク接続に失敗しました: \(detail)", bundle: .module)
            case let .streamUnavailable(detail):
                String(localized: "ストリームを開始できませんでした: \(detail)", bundle: .module)
        }
    }
}

struct APIErrorEnvelope: Decodable {
    struct Inner: Decodable {
        let message: String?
    }

    let error: Inner?
}
