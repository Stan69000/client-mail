import Foundation

struct Account: Identifiable, Hashable, Codable {
    enum Provider: String, Codable, CaseIterable, Identifiable {
        case gmail = "Gmail"
        case yahoo = "Yahoo"
        case infomaniak = "Infomaniak"
        case live = "Live / Outlook"
        case o2switch = "o2switch"
        case icloud = "Apple / iCloud"
        case custom = "Autre"

        var id: String { rawValue }

        var systemImage: String {
            switch self {
            case .gmail: return "envelope.circle.fill"
            case .yahoo: return "y.circle.fill"
            case .infomaniak: return "k.circle.fill"
            case .live: return "cloud.circle.fill"
            case .o2switch: return "server.rack"
            case .icloud: return "icloud.circle.fill"
            case .custom: return "at.circle.fill"
            }
        }

        var defaultImapHost: String {
            switch self {
            case .gmail:      return "imap.gmail.com"
            case .yahoo:      return "imap.mail.yahoo.com"
            case .icloud:     return "imap.mail.me.com"
            case .live:       return "imap-mail.outlook.com"
            case .infomaniak: return "mail.infomaniak.com"
            case .o2switch:   return "mail.o2switch.net"
            case .custom:     return ""
            }
        }
    }

    let id: UUID
    var displayName: String
    var emailAddress: String
    var provider: Provider
    var colorSeed: String
    var isEnabled: Bool
    var previewMode: PreviewMode
    var allowRemoteImages: Bool
    var smartSummaryEnabled: Bool
    var signature: String
    var customImapHost: String?
    var customImapUsername: String?

    init(
        id: UUID = UUID(),
        displayName: String,
        emailAddress: String,
        provider: Provider,
        colorSeed: String = "mail",
        isEnabled: Bool = true,
        previewMode: PreviewMode = .readingPane,
        allowRemoteImages: Bool = false,
        smartSummaryEnabled: Bool = true,
        signature: String = "Envoyé depuis MailPilot",
        customImapHost: String? = nil,
        customImapUsername: String? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.emailAddress = emailAddress
        self.provider = provider
        self.colorSeed = colorSeed
        self.isEnabled = isEnabled
        self.previewMode = previewMode
        self.allowRemoteImages = allowRemoteImages
        self.smartSummaryEnabled = smartSummaryEnabled
        self.signature = signature
        self.customImapHost = customImapHost
        self.customImapUsername = customImapUsername
    }

    var initials: String {
        let words = displayName.split(separator: " ")
        let letters = words.prefix(2).compactMap { $0.first }
        return letters.isEmpty ? String(emailAddress.prefix(2)).uppercased() : String(letters).uppercased()
    }

    var imapHost: String {
        if let h = customImapHost, !h.isEmpty { return h }
        return provider.defaultImapHost
    }

    var imapPort: UInt16 { 993 }

    var imapUsername: String {
        if let u = customImapUsername, !u.isEmpty { return u }
        return emailAddress
    }
}

enum PreviewMode: String, Codable, CaseIterable, Identifiable {
    case compact = "Compact"
    case readingPane = "Volet de lecture"
    case smart = "Aperçu intelligent"

    var id: String { rawValue }
}
