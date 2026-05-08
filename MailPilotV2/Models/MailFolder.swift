import Foundation

enum MailFolder: String, Codable, CaseIterable, Identifiable {
    case inbox = "Inbox"
    case actionToday = "À traiter"
    case waitingReply = "En attente"
    case snoozed = "Snoozed"
    case sent = "Envoyés"
    case archive = "Archives"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .inbox: return "Boîte de réception"
        case .actionToday: return "À traiter"
        case .waitingReply: return "En attente"
        case .snoozed: return "Reporté"
        case .sent: return "Envoyés"
        case .archive: return "Archives"
        }
    }

    var systemImage: String {
        switch self {
        case .inbox: return "tray.full"
        case .actionToday: return "bolt.badge.clock"
        case .waitingReply: return "hourglass"
        case .snoozed: return "moon.zzz"
        case .sent: return "paperplane"
        case .archive: return "archivebox"
        }
    }

    var showsUnreadBadge: Bool {
        switch self {
        case .inbox, .actionToday, .waitingReply: return true
        default: return false
        }
    }
}
