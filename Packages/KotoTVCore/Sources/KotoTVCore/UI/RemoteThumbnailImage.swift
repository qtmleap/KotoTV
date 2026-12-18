import Kingfisher
import SwiftUI

/// SwiftUI remote image view backed by Kingfisher (MIT) so app targets only link KotoTVCore.
public struct RemoteThumbnailImage<Placeholder: View>: View {
    private let url: URL?
    private let placeholder: () -> Placeholder

    public init(url: URL?, @ViewBuilder placeholder: @escaping () -> Placeholder) {
        self.url = url
        self.placeholder = placeholder
    }

    public var body: some View {
        if let url {
            KFImage(url)
                .placeholder { placeholder() }
                .fade(duration: 0.2)
                .resizable()
                .scaledToFill()
        } else {
            placeholder()
        }
    }
}

/// Authenticated Kingfisher image view for mirakc broadcast station logos (`/api/channels/{id}/logo`).
/// Falls back cleanly to `fallback` when the server has no ARIB logo or returns 404.
public struct RemoteChannelLogoImage<Fallback: View>: View {
    private let url: URL?
    private let accessToken: String?
    private let cornerRadius: CGFloat
    private let fallback: () -> Fallback

    @State private var isLoaded = false
    @State private var didFail = false

    public init(
        url: URL?,
        accessToken: String?,
        cornerRadius: CGFloat = 8,
        @ViewBuilder fallback: @escaping () -> Fallback,
    ) {
        self.url = url
        self.accessToken = accessToken
        self.cornerRadius = cornerRadius
        self.fallback = fallback
    }

    public var body: some View {
        if let url, !didFail {
            ZStack {
                if !isLoaded {
                    fallback()
                }
                KFImage(url)
                    .requestModifier(authModifier)
                    .onSuccess { _ in isLoaded = true }
                    .onFailure { _ in didFail = true }
                    .fade(duration: 0.15)
                    .resizable()
                    .scaledToFit()
                    .padding(4)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(
                        isLoaded ? Color.white.opacity(0.95) : Color.clear,
                        in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous),
                    )
            }
        } else {
            fallback()
        }
    }

    private var authModifier: AnyModifier {
        let token = accessToken
        return AnyModifier { request in
            var modified = request
            if let token, !token.isEmpty {
                modified.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            }
            return modified
        }
    }
}
