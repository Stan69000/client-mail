import SwiftUI

// MARK: - Circle Avatar

struct CircleAvatar: View {
    let text: String
    var size: CGFloat = 34
    var color: Color = .accentColor

    var body: some View {
        ZStack {
            Circle()
                .fill(color.opacity(0.18))
            Text(text)
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(color)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Account Avatar

struct AccountAvatar: View {
    let account: Account
    var size: CGFloat = 34

    var body: some View {
        CircleAvatar(
            text: account.initials,
            size: size,
            color: account.avatarColor
        )
        .accessibilityLabel(account.displayName)
    }
}

// MARK: - Mini Badge

struct MiniBadge: View {
    let text: String
    let systemImage: String
    var tint: Color = .secondary

    var body: some View {
        Label(text, systemImage: systemImage)
            .font(.caption2)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(tint.opacity(0.12))
            .foregroundStyle(tint)
            .clipShape(Capsule())
            .accessibilityLabel(text)
    }
}

// MARK: - Tag Badge

struct TagBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption2)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.thinMaterial)
            .clipShape(Capsule())
            .accessibilityLabel(text)
    }
}

// MARK: - Unread Indicator

struct UnreadIndicator: View {
    let isRead: Bool

    var body: some View {
        Circle()
            .fill(isRead ? Color.clear : Color.accentColor)
            .frame(width: 8, height: 8)
            .accessibilityHidden(true)
    }
}

// MARK: - MailPriority color extension

extension MailPriority {
    var color: Color {
        switch self {
        case .low: return .secondary
        case .normal: return .primary
        case .high: return .orange
        case .critical: return .red
        }
    }
}

// MARK: - SecurityRiskLevel color extension

extension SecurityRiskLevel {
    var color: Color {
        switch self {
        case .low: return .green
        case .medium: return .orange
        case .high: return .red
        }
    }
}

// MARK: - Account avatar color

extension Account {
    var avatarColor: Color {
        switch colorSeed {
        case "red": return .red
        case "orange": return .orange
        case "yellow": return .yellow
        case "green": return .green
        case "blue": return .blue
        case "purple": return .purple
        case "cyan": return .cyan
        case "pink": return .pink
        case "gray", "grey": return Color(.systemGray)
        default: return .accentColor
        }
    }
}
