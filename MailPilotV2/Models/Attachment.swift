import Foundation

struct Attachment: Identifiable, Hashable, Codable {
    let id: UUID
    var fileName: String
    var fileExtension: String
    var sizeLabel: String

    init(id: UUID = UUID(), fileName: String, fileExtension: String, sizeLabel: String) {
        self.id = id
        self.fileName = fileName
        self.fileExtension = fileExtension
        self.sizeLabel = sizeLabel
    }

    var riskLevel: SecurityRiskLevel {
        let ext = fileExtension.lowercased()
        if ["exe", "pkg", "dmg", "bat", "js", "vbs", "app"].contains(ext) {
            return .high
        }
        if ["zip", "rar", "7z", "docm", "xlsm", "html"].contains(ext) {
            return .medium
        }
        return .low
    }
}
