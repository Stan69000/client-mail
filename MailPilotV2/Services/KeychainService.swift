import CryptoKit
import Foundation

// Passwords encrypted with AES-256-GCM, stored in UserDefaults.
// No system Keychain prompts, no entitlements required.
enum KeychainService {

    private static let vaultKey = "MailPilotIMAPVault"

    private static var key: SymmetricKey {
        let seed = (Bundle.main.bundleIdentifier ?? "MailPilotV2") + ".IMAPCredentials.v1"
        return SymmetricKey(data: SHA256.hash(data: Data(seed.utf8)))
    }

    @discardableResult
    static func savePassword(_ password: String, forEmail email: String) -> Bool {
        guard let sealed = try? AES.GCM.seal(Data(password.utf8), using: key).combined else {
            return false
        }
        var vault = UserDefaults.standard.dictionary(forKey: vaultKey) as? [String: String] ?? [:]
        vault[email] = sealed.base64EncodedString()
        UserDefaults.standard.set(vault, forKey: vaultKey)
        UserDefaults.standard.synchronize()
        return true
    }

    static func loadPassword(forEmail email: String) -> String? {
        guard let vault = UserDefaults.standard.dictionary(forKey: vaultKey) as? [String: String],
              let b64 = vault[email],
              let combined = Data(base64Encoded: b64),
              let box = try? AES.GCM.SealedBox(combined: combined),
              let plain = try? AES.GCM.open(box, using: key) else { return nil }
        return String(data: plain, encoding: .utf8)
    }

    static func deletePassword(forEmail email: String) {
        var vault = UserDefaults.standard.dictionary(forKey: vaultKey) as? [String: String] ?? [:]
        vault.removeValue(forKey: email)
        UserDefaults.standard.set(vault, forKey: vaultKey)
    }
}
