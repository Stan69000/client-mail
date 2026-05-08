import Foundation

enum SecurityRiskLevel: String, Codable, CaseIterable, Identifiable {
    case low = "Faible"
    case medium = "Moyen"
    case high = "Élevé"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .low: return "Sûr"
        case .medium: return "À vérifier"
        case .high: return "Suspect"
        }
    }
}
