import Foundation

public struct ServerEndpoint: Codable, Sendable, Equatable, Hashable {
    public let baseURL: URL

    public init?(rawString: String) {
        let trimmed = rawString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let withScheme: String = if trimmed.contains("://") {
            trimmed
        } else {
            "http://\(trimmed)"
        }

        let normalized = withScheme.hasSuffix("/") ? String(withScheme.dropLast()) : withScheme
        guard let url = URL(string: normalized),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host != nil
        else {
            return nil
        }

        baseURL = url
    }

    public init(baseURL: URL) {
        let raw = baseURL.absoluteString
        let trimmed = raw.hasSuffix("/") ? String(raw.dropLast()) : raw
        self.baseURL = URL(string: trimmed) ?? baseURL
    }

    public var displayHost: String {
        guard let host = baseURL.host else { return baseURL.absoluteString }
        if let port = baseURL.port {
            return "\(host):\(port)"
        }
        return host
    }

    public func url(path: String, queryItems: [URLQueryItem] = []) -> URL? {
        let cleanPath = path.hasPrefix("/") ? path : "/\(path)"
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            return nil
        }
        let basePath = components.path.hasSuffix("/") ? String(components.path.dropLast()) : components.path
        components.path = basePath + cleanPath
        if !queryItems.isEmpty {
            components.queryItems = queryItems
        }
        return components.url
    }

    /// Resolves either a relative server path (e.g. `/api/streams/.../playlist.m3u8`) or an absolute URL.
    public func resolveMediaURL(_ pathOrURL: String) -> URL? {
        if let direct = URL(string: pathOrURL), direct.scheme != nil {
            return direct
        }
        return url(path: pathOrURL)
    }
}
