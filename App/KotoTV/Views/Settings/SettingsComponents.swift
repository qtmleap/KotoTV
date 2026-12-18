import KotoTVCore
import SwiftUI

/// Uniform Apple-Settings style solid rounded icon badge for settings rows.
struct SettingsIconBadge: View {
    let systemName: String
    let color: Color

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: 28, height: 28)
            .background(color, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

/// Concise 2-line account/session identity header at the top of Settings.
struct SettingsProfileRow: View {
    let user: AuthUser?
    let isDemoMode: Bool
    let healthLevel: HealthLevel?

    private var displayTitle: String {
        user?.displayName ?? (isDemoMode ? String(localized: "デモモード") : String(localized: "KotoTV サーバー"))
    }

    private var subtitle: String {
        if let user {
            if user.displayName == user.role.displayName {
                return "@\(user.username)"
            }
            return "@\(user.username) · \(user.role.displayName)"
        }
        return isDemoMode ? String(localized: "オフライン・サンプルデータ") : String(localized: "認証なし接続")
    }

    private var avatarInitial: String {
        String(displayTitle.prefix(1)).uppercased()
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                Circle()
                    .fill(KotoTheme.signalBlue)
                    .frame(width: 42, height: 42)
                    .overlay {
                        Text(avatarInitial)
                            .font(.headline.weight(.bold))
                            .foregroundStyle(.white)
                    }

                Circle()
                    .fill(statusDotColor)
                    .frame(width: 11, height: 11)
                    .overlay(Circle().stroke(KotoTheme.surface, lineWidth: 2))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(displayTitle)
                    .font(.headline)
                    .foregroundStyle(.white)

                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(KotoTheme.textSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
    }

    private var statusDotColor: Color {
        if isDemoMode { return KotoTheme.signalBlue }
        if let healthLevel { return KotoTheme.statusColor(for: healthLevel) }
        return KotoTheme.okGreen
    }
}
