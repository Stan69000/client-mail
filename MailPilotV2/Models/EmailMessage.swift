import Foundation

struct EmailMessage: Identifiable, Hashable, Codable {
    let id: UUID
    var accountID: UUID
    var folder: MailFolder
    var fromName: String
    var fromAddress: String
    var to: [String]
    var cc: [String]
    var subject: String
    var previewText: String
    var bodyText: String
    var receivedAt: Date
    var isRead: Bool
    var isFlagged: Bool
    var isActionRequired: Bool
    var isWaitingReply: Bool
    var isSnoozed: Bool
    var snoozeUntil: Date?
    var priority: MailPriority
    var attachments: [Attachment]
    var tags: [String]
    var suggestedSummary: String
    var actionHint: String?
    var securityFlags: MailSecurityFlags

    init(
        id: UUID = UUID(),
        accountID: UUID,
        folder: MailFolder = .inbox,
        fromName: String,
        fromAddress: String,
        to: [String],
        cc: [String] = [],
        subject: String,
        previewText: String,
        bodyText: String,
        receivedAt: Date,
        isRead: Bool = false,
        isFlagged: Bool = false,
        isActionRequired: Bool = false,
        isWaitingReply: Bool = false,
        isSnoozed: Bool = false,
        snoozeUntil: Date? = nil,
        priority: MailPriority = .normal,
        attachments: [Attachment] = [],
        tags: [String] = [],
        suggestedSummary: String,
        actionHint: String? = nil,
        securityFlags: MailSecurityFlags = .safe
    ) {
        self.id = id
        self.accountID = accountID
        self.folder = folder
        self.fromName = fromName
        self.fromAddress = fromAddress
        self.to = to
        self.cc = cc
        self.subject = subject
        self.previewText = previewText
        self.bodyText = bodyText
        self.receivedAt = receivedAt
        self.isRead = isRead
        self.isFlagged = isFlagged
        self.isActionRequired = isActionRequired
        self.isWaitingReply = isWaitingReply
        self.isSnoozed = isSnoozed
        self.snoozeUntil = snoozeUntil
        self.priority = priority
        self.attachments = attachments
        self.tags = tags
        self.suggestedSummary = suggestedSummary
        self.actionHint = actionHint
        self.securityFlags = securityFlags
    }
}
