import Foundation

enum MailPriority: String, Codable, CaseIterable, Identifiable {
    case low = "Faible"
    case normal = "Normal"
    case high = "Élevée"
    case critical = "Critique"

    var id: String { rawValue }

    var score: Int {
        switch self {
        case .low: return 1
        case .normal: return 2
        case .high: return 3
        case .critical: return 4
        }
    }
}
