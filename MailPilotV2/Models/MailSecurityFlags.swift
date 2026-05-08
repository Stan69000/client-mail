import Foundation

struct MailSecurityFlags: Hashable, Codable {
    var suspiciousLink: Bool
    var spoofingRisk: Bool
    var trackingPixelBlocked: Bool
    var riskyAttachment: Bool

    static let safe = MailSecurityFlags(suspiciousLink: false, spoofingRisk: false, trackingPixelBlocked: false, riskyAttachment: false)

    var riskLevel: SecurityRiskLevel {
        if suspiciousLink || spoofingRisk || riskyAttachment {
            return .high
        }
        if trackingPixelBlocked {
            return .medium
        }
        return .low
    }

    var summary: [String] {
        var items: [String] = []
        if suspiciousLink { items.append("Lien incohérent détecté") }
        if spoofingRisk { items.append("Expéditeur à vérifier") }
        if riskyAttachment { items.append("Pièce jointe potentiellement risquée") }
        if trackingPixelBlocked { items.append("Images distantes bloquées") }
        return items
    }
}
