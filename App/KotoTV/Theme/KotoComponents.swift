import KotoTVCore
import SwiftUI

/// Canonical channel badge used across TV, Player, Zapping, and EPG.
/// Displays the real mirakc broadcast station logo (`/api/channels/{id}/logo`) via Kingfisher when available,
/// falling back cleanly to the crisp 3-digit channel number badge (`011`, `101`, `141`, `CS8`).
struct KotoChannelNumberBadge: View {
    enum Size {
        case compact
        case standard
    }

    @Environment(AppState.self) private var appState

    let number: String
    let type: ChannelType
    var channel: Channel?
    var size: Size = .standard
    var isDimmed = false

    init(
        number: String,
        type: ChannelType,
        size: Size = .standard,
        isDimmed: Bool = false,
    ) {
        self.number = number
        self.type = type
        channel = nil
        self.size = size
        self.isDimmed = isDimmed
    }

    init(
        channel: Channel,
        size: Size = .standard,
        isDimmed: Bool = false,
    ) {
        number = channel.displayChannelNumber
        type = channel.type
        self.channel = channel
        self.size = size
        self.isDimmed = isDimmed
    }

    private var badgeWidth: CGFloat { size == .standard ? 48 : 42 }
    private var badgeHeight: CGFloat { size == .standard ? 34 : 28 }

    var body: some View {
        Group {
            if let channel, let logoURL = appState.client.channelLogoURL(for: channel) {
                RemoteChannelLogoImage(
                    url: logoURL,
                    accessToken: appState.client.bearerAccessToken,
                ) {
                    numberFallbackBadge
                }
                .frame(width: badgeWidth, height: badgeHeight)
                .opacity(isDimmed ? 0.78 : 1.0)
            } else {
                numberFallbackBadge
            }
        }
        .fixedSize()
    }

    private var numberFallbackBadge: some View {
        let baseColor = KotoTheme.badgeColor(for: type)
        return Text(number)
            .font((size == .standard ? Font.callout : Font.footnote).weight(.bold).monospacedDigit())
            .foregroundStyle(.white.opacity(isDimmed ? 0.85 : 1.0))
            .lineLimit(1)
            .minimumScaleFactor(0.72)
            .padding(.horizontal, 4)
            .frame(width: badgeWidth, height: badgeHeight)
            .background(
                baseColor.opacity(isDimmed ? 0.45 : 0.92),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous),
            )
    }
}

/// Canonical broadcast-network underline tab bar shared across TV, Player, and EPG.
/// Every tab guarantees a >= 44pt vertical tap target with unified typography.
struct KotoNetworkFilterBar: View {
    let availableTypes: [ChannelType]
    @Binding var selectedType: ChannelType?
    var includeAll = true

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 22) {
                if includeAll {
                    tabButton(label: String(localized: "すべて"), isSelected: selectedType == nil) {
                        selectedType = nil
                    }
                }
                ForEach(availableTypes) { type in
                    tabButton(label: type.displayName, isSelected: selectedType == type) {
                        selectedType = type
                    }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func tabButton(label: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.subheadline.weight(isSelected ? .bold : .medium))
                .foregroundStyle(isSelected ? .white : KotoTheme.textSecondary)
                .frame(height: 44)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(isSelected ? Color.white : Color.clear)
                        .frame(height: 2)
                        .animation(.snappy(duration: 0.2), value: isSelected)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Canonical thin progress bar shared across Channel rows, Cards, EPG, Player, and Schedules.
struct KotoProgressBar: View {
    let progress: Double
    var tint: Color = KotoTheme.liveCrimson
    var height: CGFloat = 3

    var body: some View {
        let clamped = min(max(progress, 0), 1)
        ZStack(alignment: .leading) {
            Color.white.opacity(0.18)
            tint
                .scaleEffect(x: clamped, anchor: .leading)
        }
        .frame(height: height)
        .clipShape(Capsule())
    }
}

/// Canonical remaining-time indicator used consistently across TV, Player, and Detail sheets.
struct KotoRemainingTimeLabel: View {
    let minutes: Int

    var body: some View {
        Text("残\(max(1, minutes))分")
            .font(.footnote.weight(.medium).monospacedDigit())
            .foregroundStyle(KotoTheme.textSecondary)
            .fixedSize()
    }
}

/// Consistent dark station-type backdrop gradient (avoids clashing random colors across screens).
struct KotoStationBackdrop: View {
    let type: ChannelType

    var body: some View {
        let accent = KotoTheme.badgeColor(for: type)
        LinearGradient(
            colors: [accent.opacity(0.32), KotoTheme.surface, KotoTheme.canvas],
            startPoint: .topLeading,
            endPoint: .bottomTrailing,
        )
    }
}

#if os(iOS)
/// Shared Apple Music-style pull-to-reveal capsule search bar used across TV and Recordings.
struct KotoPullToSearchBar: View {
    let prompt: LocalizedStringKey
    @Binding var text: String
    var isFocused: FocusState<Bool>.Binding
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.subheadline)
                    .foregroundStyle(KotoTheme.textSecondary)

                TextField(prompt, text: $text)
                    .focused(isFocused)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .font(.body)
                    .foregroundStyle(.white)

                if !text.isEmpty {
                    Button {
                        text = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(KotoTheme.textTertiary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("検索をクリア")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(KotoTheme.elevatedSurface, in: Capsule())

            Button("キャンセル", action: onCancel)
                .font(.subheadline)
                .foregroundStyle(KotoTheme.signalBlue)
                .buttonStyle(.plain)
        }
    }
}

enum SearchRevealZone: Equatable {
    case pulledDown
    case rest
    case scrolledPast
}

extension View {
    /// Reveals an inline search bar when pulling down from the top of a ScrollView,
    /// and hides it again when scrolling back down while empty and unfocused.
    func pullToRevealSearch(
        isRevealed: Binding<Bool>,
        isFocused: Bool,
        searchText: String,
    ) -> some View {
        // Quantised into a discrete zone so the action only fires on zone changes, not on every scroll frame.
        onScrollGeometryChange(for: SearchRevealZone.self) { geometry in
            let offset = geometry.contentOffset.y + geometry.contentInsets.top
            if offset < -24 { return .pulledDown }
            if offset > 44 { return .scrolledPast }
            return .rest
        } action: { _, zone in
            if zone == .pulledDown, !isRevealed.wrappedValue {
                withAnimation(.snappy(duration: 0.22)) {
                    isRevealed.wrappedValue = true
                }
            } else if zone == .scrolledPast, isRevealed.wrappedValue, !isFocused, searchText.isEmpty {
                withAnimation(.snappy(duration: 0.22)) {
                    isRevealed.wrappedValue = false
                }
            }
        }
    }
}
#endif
