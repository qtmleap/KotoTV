import KotoTVCore
import SwiftUI

/// Apple TV + Netflix inspired cinematic dark palette and artwork helpers.
enum KotoTheme {
    // MARK: - Layout Metrics

    enum Metrics {
        static let gutter: CGFloat = 16
    }

    // MARK: - Core Surfaces

    static let canvas = Color(red: 0.035, green: 0.04, blue: 0.06)
    static let surface = Color(red: 0.08, green: 0.09, blue: 0.125)
    static let elevatedSurface = Color(red: 0.12, green: 0.135, blue: 0.185)
    static let hairline = Color.white.opacity(0.11)
    static let subtleHighlight = Color.white.opacity(0.06)

    // MARK: - Semantic Accents

    static let liveCrimson = Color(red: 0.90, green: 0.07, blue: 0.14)
    static let signalBlue = Color(red: 0.24, green: 0.56, blue: 1.0)
    static let okGreen = Color(red: 0.18, green: 0.80, blue: 0.44)
    static let warnAmber = Color(red: 0.98, green: 0.68, blue: 0.16)
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.72)
    static let textTertiary = Color.white.opacity(0.46)

    // MARK: - Channel & Artwork Gradients

    static func badgeColor(for type: ChannelType) -> Color {
        switch type {
            case .gr: Color(red: 0.20, green: 0.54, blue: 0.96)
            case .bs: Color(red: 0.48, green: 0.36, blue: 0.98)
            case .cs: Color(red: 0.92, green: 0.36, blue: 0.28)
            case .sky: Color(red: 0.12, green: 0.72, blue: 0.66)
        }
    }

    static func statusColor(for level: HealthLevel) -> Color {
        switch level {
            case .ok: okGreen
            case .warn: warnAmber
            case .err: liveCrimson
        }
    }

    private struct ArtworkPalette {
        let base: Color
        let highlight: Color
        let shadow: Color
    }

    private static let artworkPalettes: [ArtworkPalette] = [
        ArtworkPalette(
            base: Color(red: 0.07, green: 0.16, blue: 0.34),
            highlight: Color(red: 0.13, green: 0.28, blue: 0.52),
            shadow: Color(red: 0.04, green: 0.06, blue: 0.12),
        ),
        ArtworkPalette(
            base: Color(red: 0.24, green: 0.09, blue: 0.22),
            highlight: Color(red: 0.46, green: 0.13, blue: 0.28),
            shadow: Color(red: 0.07, green: 0.04, blue: 0.09),
        ),
        ArtworkPalette(
            base: Color(red: 0.06, green: 0.22, blue: 0.26),
            highlight: Color(red: 0.10, green: 0.40, blue: 0.44),
            shadow: Color(red: 0.04, green: 0.08, blue: 0.10),
        ),
        ArtworkPalette(
            base: Color(red: 0.18, green: 0.13, blue: 0.36),
            highlight: Color(red: 0.32, green: 0.20, blue: 0.58),
            shadow: Color(red: 0.05, green: 0.05, blue: 0.12),
        ),
        ArtworkPalette(
            base: Color(red: 0.28, green: 0.14, blue: 0.08),
            highlight: Color(red: 0.48, green: 0.22, blue: 0.12),
            shadow: Color(red: 0.08, green: 0.05, blue: 0.05),
        ),
        ArtworkPalette(
            base: Color(red: 0.10, green: 0.22, blue: 0.16),
            highlight: Color(red: 0.16, green: 0.38, blue: 0.26),
            shadow: Color(red: 0.04, green: 0.08, blue: 0.06),
        ),
    ]

    /// Deterministic cinematic backdrop gradient per channel/title so cards look rich even without EPG artwork.
    static func artworkGradient(seed: String, type: ChannelType = .gr) -> LinearGradient {
        var hash: UInt64 = 5381
        for byte in seed.utf8 {
            hash = ((hash << 5) &+ hash) &+ UInt64(byte)
        }
        let typeOffset: UInt64 = switch type {
            case .gr: 0
            case .bs: 3
            case .cs: 1
            case .sky: 2
        }
        let chosen = artworkPalettes[Int((hash &+ typeOffset) % UInt64(artworkPalettes.count))]
        return LinearGradient(
            colors: [chosen.highlight, chosen.base, chosen.shadow],
            startPoint: .topLeading,
            endPoint: .bottomTrailing,
        )
    }

    static func genreAccent(_ genre: String) -> Color {
        if genre.contains("ニュース") || genre.contains("報道") {
            return Color(red: 0.25, green: 0.58, blue: 0.98)
        }
        if genre.contains("ドラマ") || genre.contains("映画") {
            return Color(red: 0.92, green: 0.28, blue: 0.38)
        }
        if genre.contains("アニメ") || genre.contains("特撮") {
            return Color(red: 0.62, green: 0.42, blue: 0.98)
        }
        if genre.contains("スポーツ") {
            return Color(red: 0.16, green: 0.78, blue: 0.52)
        }
        if genre.contains("音楽") {
            return Color(red: 0.96, green: 0.56, blue: 0.22)
        }
        if genre.contains("バラエティ") {
            return Color(red: 0.96, green: 0.74, blue: 0.20)
        }
        return Color(red: 0.46, green: 0.56, blue: 0.72)
    }
}

struct LiveDotBadge: View {
    var label: String = "LIVE"

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(Color.white)
                .frame(width: 6, height: 6)
            Text(label)
                .font(.caption2.weight(.heavy))
                .tracking(0.8)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(KotoTheme.liveCrimson, in: Capsule())
        .fixedSize()
    }
}

/// Non-destructive semantic state pill (e.g. "視聴中" in `signalBlue`) that never misuses live red.
struct StateBadge: View {
    let label: String
    var systemImage: String?
    var tint: Color = KotoTheme.signalBlue

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.caption2.weight(.bold))
            }
            Text(label)
                .font(.caption2.weight(.heavy))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(tint, in: Capsule())
        .fixedSize()
    }
}

struct GlassPillButtonStyle: ButtonStyle {
    var prominent: Bool = false

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, 18)
            .padding(.vertical, 11)
            .background {
                if prominent {
                    Capsule().fill(isEnabled ? Color.white : Color.white.opacity(0.18))
                } else {
                    Capsule()
                        .fill(.ultraThinMaterial)
                        .overlay(Capsule().strokeBorder(KotoTheme.hairline, lineWidth: 1))
                }
            }
            .scaleEffect(isEnabled && configuration.isPressed ? 0.96 : 1.0)
            .opacity(isEnabled ? (configuration.isPressed ? 0.88 : 1.0) : 0.45)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }

    private var foregroundColor: Color {
        if prominent {
            return isEnabled ? Color.black : Color.white.opacity(0.7)
        }
        return Color.white
    }
}

/// Shared iPad-only (regular width) responsive layout tokens; iPhone (compact width) stays untouched.
enum KotoLayout {
    static let readableFormMaxWidth: CGFloat = 720
    static let readableListMaxWidth: CGFloat = 780
    static let readableLogsMaxWidth: CGFloat = 860
    static let segmentedControlMaxWidth: CGFloat = 360
    static let searchBarMaxWidth: CGFloat = 520
    static let regularHorizontalPadding: CGFloat = 24
    static let epg2DRegularColumnWidth: CGFloat = 152
    static let epg2DRegularPointsPerMinute: CGFloat = 2.3
}

private struct KotoReadableScrollWidthModifier: ViewModifier {
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif
    let maxWidth: CGFloat

    func body(content: Content) -> some View {
        #if os(iOS)
        if horizontalSizeClass == .regular {
            content
                .frame(maxWidth: maxWidth)
                .frame(maxWidth: .infinity)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

extension View {
    /// Centers Form/List scroll content to a readable max width on iPad (regular width) only.
    /// Completely no-op on iPhone (compact width).
    func kotoReadableScrollWidth(maxWidth: CGFloat = KotoLayout.readableFormMaxWidth) -> some View {
        modifier(KotoReadableScrollWidthModifier(maxWidth: maxWidth))
    }
}
