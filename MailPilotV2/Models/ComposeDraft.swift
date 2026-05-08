import Foundation

enum ComposeMode {
    case new
    case reply(to: EmailMessage)
    case replyAll(to: EmailMessage)
    case forward(message: EmailMessage)
}

struct ComposeDraft {
    var mode: ComposeMode = .new
    var fromAccountID: UUID?
    var to: String = ""
    var cc: String = ""
    var subject: String = ""
    var body: String = ""
    var signature: String = "Envoyé depuis MailPilot"

    init(
        mode: ComposeMode = .new,
        fromAccountID: UUID? = nil,
        to: String = "",
        cc: String = "",
        subject: String = "",
        body: String = "",
        signature: String = "Envoyé depuis MailPilot"
    ) {
        self.mode = mode
        self.fromAccountID = fromAccountID
        self.to = to
        self.cc = cc
        self.subject = subject
        self.body = body
        self.signature = signature
    }

    var resolvedBody: String {
        let sig = "—\n\(signature)"
        if body.isEmpty { return sig }
        return body + "\n\n" + sig
    }

    var navigationTitle: String {
        switch mode {
        case .new: return "Nouveau mail"
        case .reply: return "Répondre"
        case .replyAll: return "Répondre à tous"
        case .forward: return "Transférer"
        }
    }

    var quotedContent: String? {
        switch mode {
        case .new: return nil
        case .reply(let original), .replyAll(let original):
            return quotedBlock(from: original, prefix: "Message original")
        case .forward(let message):
            return quotedBlock(from: message, prefix: "Message transféré")
        }
    }

    var hasContent: Bool {
        !to.trimmingCharacters(in: .whitespaces).isEmpty
        || !cc.trimmingCharacters(in: .whitespaces).isEmpty
        || !subject.trimmingCharacters(in: .whitespaces).isEmpty
        || !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func quotedBlock(from message: EmailMessage, prefix: String) -> String {
        let date = message.receivedAt.formatted(date: .abbreviated, time: .shortened)
        return "\n\n--- \(prefix) ---\nDe : \(message.fromName) <\(message.fromAddress)>\nDate : \(date)\n\n\(message.bodyText)"
    }
}
