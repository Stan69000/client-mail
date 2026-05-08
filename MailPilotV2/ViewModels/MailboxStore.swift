import Foundation
import SwiftUI
import NaturalLanguage
#if canImport(FoundationModels)
import FoundationModels
#endif

enum SidebarItem: Hashable {
    case allAccounts
    case account(UUID)
    case folder(MailFolder)
}

struct MailSummaryService {
    static func summarize(body: String, subject: String, localOnly: Bool) async -> String {
        let cleaned = sanitizeForSummary(body)
        guard !cleaned.isEmpty else { return "Contenu vide." }

        if localOnly, let onDevice = await summarizeOnDevice(body: cleaned, subject: subject), !onDevice.isEmpty {
            return onDevice
        }

        return heuristicSummary(from: cleaned)
    }

    private static func sanitizeForSummary(_ body: String) -> String {
        var text = body
            .replacingOccurrences(of: "(?is)<style[^>]*>.*?</style>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "(?is)<script[^>]*>.*?</script>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
        text = text
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return text
    }

    private static func heuristicSummary(from body: String) -> String {
        let normalized = body
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return "Contenu vide." }
        if normalized.count <= 220 { return normalized }
        let idx = normalized.index(normalized.startIndex, offsetBy: 220)
        return String(normalized[..<idx]) + "…"
    }

    private static func summarizeOnDevice(body: String, subject: String) async -> String? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) {
            do {
                let model = SystemLanguageModel.default
                guard model.isAvailable else { return nil }

                let session = LanguageModelSession(
                    model: model,
                    instructions: Instructions("""
                    Résume cet email en français en 2 phrases max. Style neutre, factuel.
                    Indique l'action attendue s'il y en a une.
                    """)
                )

                let prompt = Prompt("""
                Sujet: \(subject)

                Contenu:
                \(body)
                """)

                let response = try await session.respond(to: prompt)
                return response.content.trimmingCharacters(in: .whitespacesAndNewlines)
            } catch {
                return nil
            }
        }
        #endif
        return nil
    }
}

final class MailboxStore: ObservableObject {
    @Published var accounts: [Account]
    @Published var messages: [EmailMessage]
    @Published var syncStatus: [UUID: String] = [:]
    @Published var sidebarSelection: SidebarItem = .folder(.inbox)
    @Published var selectedFolder: MailFolder = .inbox
    @Published var selectedAccountID: UUID? = nil
    @Published var selectedMessageID: UUID?
    @Published var searchText: String = ""
    @Published var isComposePresented: Bool = false
    @Published var composeDraft = ComposeDraft()
    @Published private(set) var translatedBodyByMessageID: [UUID: String] = [:]
    @Published private(set) var translationInProgressMessageIDs: Set<UUID> = []
    @Published private(set) var translationStatusByMessageID: [UUID: String] = [:]
    @Published private(set) var detectedLanguageByMessageID: [UUID: String] = [:]

    // MARK: - Init

    init() {
        let savedAccounts = Self.load([Account].self, from: Self.persistenceURL(for: "accounts.json"))
        let savedMessages = Self.load([EmailMessage].self, from: Self.persistenceURL(for: "messages.json"))

        if let savedAccounts, !savedAccounts.isEmpty, let savedMessages {
            self.accounts = savedAccounts
            self.messages = savedMessages
        } else {
            let sampleAccounts = SampleDataService.accounts()
            self.accounts = sampleAccounts
            self.messages = SampleDataService.messages(accounts: sampleAccounts)
            // Persist initial sample data
            try? JSONEncoder().encode(self.accounts).write(to: Self.persistenceURL(for: "accounts.json"))
            try? JSONEncoder().encode(self.messages).write(to: Self.persistenceURL(for: "messages.json"))
        }

        self.selectedMessageID = self.messages.first(where: { !$0.isRead && $0.folder == .inbox })?.id
            ?? self.messages.first(where: { $0.folder == .inbox })?.id
        self.composeDraft.fromAccountID = self.accounts.first(where: { $0.isEnabled })?.id
        self.composeDraft.signature = self.accounts.first(where: { $0.isEnabled })?.signature ?? "Envoyé depuis MailPilot"

        if let savedTranslations = Self.load([UUID: String].self, from: Self.persistenceURL(for: "translations.json")) {
            self.translatedBodyByMessageID = savedTranslations
        }
        if let savedStatuses = Self.load([UUID: String].self, from: Self.persistenceURL(for: "translation_status.json")) {
            self.translationStatusByMessageID = savedStatuses
        }
        if let savedLangs = Self.load([UUID: String].self, from: Self.persistenceURL(for: "translation_lang.json")) {
            self.detectedLanguageByMessageID = savedLangs
        }
    }

    // MARK: - Computed

    var activeAccounts: [Account] {
        accounts.filter(\.isEnabled)
    }

    var selectedMessage: EmailMessage? {
        get { messages.first(where: { $0.id == selectedMessageID }) }
        set { selectedMessageID = newValue?.id }
    }

    func account(for id: UUID) -> Account? {
        accounts.first(where: { $0.id == id })
    }

    var filteredMessages: [EmailMessage] {
        messages
            .filter { matchesAccountFilter($0) && matchesFolderFilter($0) && matchesSearch($0) }
            .sorted {
                if $0.priority.score == $1.priority.score { return $0.receivedAt > $1.receivedAt }
                return $0.priority.score > $1.priority.score
            }
    }

    var totalUnreadCount: Int {
        messages.filter { !$0.isRead && $0.folder == .inbox }.count
    }

    var highRiskCount: Int {
        messages.filter { $0.securityFlags.riskLevel == .high }.count
    }

    func unreadCount(for folder: MailFolder) -> Int {
        messages.filter { !$0.isRead && matchesFolderLogic(folder, $0) }.count
    }

    // MARK: - Navigation

    func selectSidebarItem(_ item: SidebarItem) {
        sidebarSelection = item
        switch item {
        case .allAccounts:
            selectedAccountID = nil
        case .account(let id):
            selectedAccountID = id
        case .folder(let f):
            selectedAccountID = nil
            selectedFolder = f
        }
        selectFirstVisibleMessageIfNeeded()
    }

    func selectFirstVisibleMessageIfNeeded() {
        if !filteredMessages.contains(where: { $0.id == selectedMessageID }) {
            selectedMessageID = filteredMessages.first?.id
        }
    }

    // MARK: - Filters

    private func matchesAccountFilter(_ message: EmailMessage) -> Bool {
        guard let accountID = selectedAccountID else { return true }
        return message.accountID == accountID
    }

    private func matchesFolderFilter(_ message: EmailMessage) -> Bool {
        matchesFolderLogic(selectedFolder, message)
    }

    private func matchesFolderLogic(_ folder: MailFolder, _ message: EmailMessage) -> Bool {
        switch folder {
        case .actionToday:
            return message.isActionRequired && !message.isSnoozed
                && message.folder != .archive && message.folder != .sent
        case .waitingReply:
            return message.isWaitingReply && !message.isSnoozed
                && message.folder != .archive && message.folder != .sent
        case .snoozed:
            return message.isSnoozed
        default:
            return message.folder == folder
        }
    }

    private func matchesSearch(_ message: EmailMessage) -> Bool {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return true }
        let q = query.lowercased()
        return message.subject.lowercased().contains(q)
            || message.fromName.lowercased().contains(q)
            || message.fromAddress.lowercased().contains(q)
            || message.previewText.lowercased().contains(q)
            || message.tags.joined(separator: " ").lowercased().contains(q)
    }

    // MARK: - Message Mutations

    private func mutate(_ message: EmailMessage, _ transform: (inout EmailMessage) -> Void) {
        guard let index = messages.firstIndex(where: { $0.id == message.id }) else { return }
        transform(&messages[index])
        saveMessages()
    }

    func toggleRead(_ message: EmailMessage) {
        mutate(message) { $0.isRead.toggle() }
    }

    func toggleFlagged(_ message: EmailMessage) {
        mutate(message) { $0.isFlagged.toggle() }
    }

    func toggleActionRequired(_ message: EmailMessage) {
        mutate(message) { $0.isActionRequired.toggle() }
    }

    func toggleWaitingReply(_ message: EmailMessage) {
        mutate(message) { $0.isWaitingReply.toggle() }
    }

    func snooze(_ message: EmailMessage, hours: Double) {
        mutate(message) {
            $0.isSnoozed = true
            $0.folder = .snoozed
            $0.snoozeUntil = Date().addingTimeInterval(hours * 3600)
        }
        if selectedMessageID == message.id {
            selectedMessageID = filteredMessages.first(where: { $0.id != message.id })?.id
        }
    }

    func unsnooze(_ message: EmailMessage) {
        mutate(message) {
            $0.isSnoozed = false
            $0.folder = .inbox
            $0.snoozeUntil = nil
        }
    }

    func archive(_ message: EmailMessage) {
        mutate(message) { $0.folder = .archive }
        if selectedMessageID == message.id {
            selectedMessageID = filteredMessages.first(where: { $0.id != message.id })?.id
        }
    }

    func delete(_ message: EmailMessage) {
        let nextID = filteredMessages.first(where: { $0.id != message.id })?.id
        messages.removeAll { $0.id == message.id }
        if selectedMessageID == message.id { selectedMessageID = nextID }
        saveMessages()
    }

    func markAllRead() {
        for i in messages.indices where !messages[i].isRead && matchesFolderFilter(messages[i]) {
            messages[i].isRead = true
        }
        saveMessages()
    }

    // MARK: - Account Mutations

    func updateAccount(_ account: Account) {
        guard let index = accounts.firstIndex(where: { $0.id == account.id }) else { return }
        accounts[index] = account
        saveAccounts()
    }

    func addAccount(
        displayName: String,
        emailAddress: String,
        provider: Account.Provider,
        colorSeed: String = "blue",
        signature: String,
        customImapHost: String? = nil,
        customImapUsername: String? = nil
    ) {
        let account = Account(
            displayName: displayName,
            emailAddress: emailAddress,
            provider: provider,
            colorSeed: colorSeed,
            signature: signature,
            customImapHost: customImapHost,
            customImapUsername: customImapUsername
        )
        accounts.append(account)
        saveAccounts()
    }

    // MARK: - IMAP Sync

    func syncAccount(_ account: Account, password: String? = nil, settings: AppSettingsStore? = nil) {
        let pwd = password ?? KeychainService.loadPassword(forEmail: account.emailAddress) ?? ""
        guard !pwd.isEmpty else {
            syncStatus[account.id] = "Aucun mot de passe — configurez-le dans les réglages"
            return
        }
        syncStatus[account.id] = "Synchronisation…"
        let accountID = account.id
        Task {
            do {
                let fetched = try await IMAPSyncService.sync(account: account, password: pwd)
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    messages.removeAll { $0.accountID == accountID && $0.folder == .inbox }
                    messages.append(contentsOf: fetched)
                    syncStatus[accountID] = "Sync \(Date().formatted(date: .omitted, time: .shortened))"
                    saveMessages()
                }
                if let settings, settings.aiEnabled, account.smartSummaryEnabled {
                    await self.generateSummariesIfNeeded(accountID: accountID, localOnly: settings.localOnlyAI)
                }
                if let settings, settings.aiEnabled {
                    await self.precacheTranslationsIfNeeded(accountID: accountID, settings: settings)
                }
            } catch {
                await MainActor.run { [weak self] in
                    self?.syncStatus[accountID] = error.localizedDescription
                }
            }
        }
    }

    // Sync only accounts that have a password configured — silently skips others.
    func syncAll(settings: AppSettingsStore? = nil) {
        for account in activeAccounts {
            guard KeychainService.loadPassword(forEmail: account.emailAddress) != nil else { continue }
            syncAccount(account, settings: settings)
        }
    }

    func purgeInboxAndResync(_ account: Account, password: String? = nil, settings: AppSettingsStore? = nil) {
        let accountID = account.id
        messages.removeAll { $0.accountID == accountID && $0.folder == .inbox }
        if selectedMessageID != nil,
           !messages.contains(where: { $0.id == selectedMessageID }) {
            selectedMessageID = filteredMessages.first?.id
        }
        saveMessages()
        syncAccount(account, password: password, settings: settings)
    }

    func generateSummaryIfNeeded(for message: EmailMessage, settings: AppSettingsStore) {
        guard settings.aiEnabled,
              let account = account(for: message.accountID),
              account.smartSummaryEnabled else { return }
        guard let index = messages.firstIndex(where: { $0.id == message.id }) else { return }
        let existing = messages[index].suggestedSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        if !existing.isEmpty && !looksInvalidSummary(existing) { return }

        let target = messages[index]
        Task {
            let summary = await MailSummaryService.summarize(
                body: target.bodyText,
                subject: target.subject,
                localOnly: settings.localOnlyAI
            )
            await MainActor.run { [weak self] in
                guard let self,
                      let i = self.messages.firstIndex(where: { $0.id == target.id }) else { return }
                self.messages[i].suggestedSummary = summary
                self.saveMessages()
            }
        }
    }

    func translatedBody(for messageID: UUID) -> String? {
        translatedBodyByMessageID[messageID]
    }

    func isTranslationInProgress(for messageID: UUID) -> Bool {
        translationInProgressMessageIDs.contains(messageID)
    }

    func translationStatus(for messageID: UUID) -> String? {
        translationStatusByMessageID[messageID]
    }

    func detectedLanguageCode(for messageID: UUID) -> String? {
        detectedLanguageByMessageID[messageID]
    }

    func aiRuntimeStatus() -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) {
            return SystemLanguageModel.default.isAvailable
                ? "Modèle on-device disponible"
                : "Modèle on-device indisponible"
        }
        #endif
        return "FoundationModels indisponible (OS/runtime)"
    }

    func generateFrenchTranslationIfNeeded(for message: EmailMessage, settings: AppSettingsStore) {
        guard settings.aiEnabled else { return }
        if translatedBodyByMessageID[message.id] != nil { return }
        if translationInProgressMessageIDs.contains(message.id) { return }

        let source = sanitizeForTranslation(message.bodyText)
        guard source.count >= 40 else {
            translationStatusByMessageID[message.id] = "Contenu trop court pour traduire."
            saveTranslationCache()
            return
        }
        guard let lang = NLLanguageRecognizer.dominantLanguage(for: source) else {
            translationStatusByMessageID[message.id] = "Langue non reconnue."
            saveTranslationCache()
            return
        }
        detectedLanguageByMessageID[message.id] = lang.rawValue
        if lang == .french {
            translationStatusByMessageID[message.id] = "Mail déjà en français."
            saveTranslationCache()
            return
        }

        translationInProgressMessageIDs.insert(message.id)
        translationStatusByMessageID[message.id] = "Traduction en file d'attente…"
        saveTranslationCache()
        Task {
            let translated = await translateToFrenchWithTimeout(source: source, language: lang, localOnly: settings.localOnlyAI)
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.translationInProgressMessageIDs.remove(message.id)
                if let translated, !translated.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    self.translatedBodyByMessageID[message.id] = translated
                    self.translationStatusByMessageID[message.id] = "Traduit automatiquement en français."
                } else {
                    self.translationStatusByMessageID[message.id] = "Traduction IA indisponible sur cet appareil."
                }
                self.saveTranslationCache()
            }
        }
    }

    private func generateSummariesIfNeeded(accountID: UUID, localOnly: Bool) async {
        let candidates = await MainActor.run { () -> [EmailMessage] in
            messages.filter {
                $0.accountID == accountID
                && $0.folder == .inbox
                && ($0.suggestedSummary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    || looksInvalidSummary($0.suggestedSummary))
                && !$0.bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
        }

        for message in candidates.prefix(20) {
            let summary = await MailSummaryService.summarize(
                body: message.bodyText,
                subject: message.subject,
                localOnly: localOnly
            )
            await MainActor.run { [weak self] in
                guard let self,
                      let index = self.messages.firstIndex(where: { $0.id == message.id }) else { return }
                self.messages[index].suggestedSummary = summary
                self.saveMessages()
            }
        }
    }

    private func precacheTranslationsIfNeeded(accountID: UUID, settings: AppSettingsStore) async {
        let candidates = await MainActor.run { () -> [EmailMessage] in
            messages.filter {
                $0.accountID == accountID
                && $0.folder == .inbox
                && translatedBodyByMessageID[$0.id] == nil
                && !translationInProgressMessageIDs.contains($0.id)
                && !$0.bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            .sorted { $0.receivedAt > $1.receivedAt }
        }

        for message in candidates.prefix(10) {
            await MainActor.run { [weak self] in
                self?.generateFrenchTranslationIfNeeded(for: message, settings: settings)
            }
        }
    }

    private func looksInvalidSummary(_ text: String) -> Bool {
        let lower = text.lowercased()
        return lower.contains("<html")
            || lower.contains("<!doctype")
            || lower.contains("<style")
            || lower.contains("{ color-scheme:")
            || lower.contains("supported-color-schemes")
    }

    func removeAccounts(at offsets: IndexSet) {
        accounts.remove(atOffsets: offsets)
        saveAccounts()
    }

    func saveAccounts() {
        let accounts = self.accounts
        Task.detached(priority: .utility) {
            try? JSONEncoder().encode(accounts).write(to: Self.persistenceURL(for: "accounts.json"))
        }
    }

    // MARK: - Compose / Reply / Forward

    func composeNew(settings: AppSettingsStore) {
        let fromAccount = activeAccounts.first
        composeDraft = ComposeDraft(
            mode: .new,
            fromAccountID: fromAccount?.id,
            signature: fromAccount?.signature ?? settings.defaultSignature
        )
        isComposePresented = true
    }

    func reply(to message: EmailMessage) {
        let fromAccount = account(for: message.accountID)
        composeDraft = ComposeDraft(
            mode: .reply(to: message),
            fromAccountID: message.accountID,
            to: message.fromAddress,
            subject: message.subject.hasPrefix("Re:") ? message.subject : "Re: \(message.subject)",
            signature: fromAccount?.signature ?? "Envoyé depuis MailPilot"
        )
        isComposePresented = true
    }

    func replyAll(to message: EmailMessage) {
        let fromAccount = account(for: message.accountID)
        let myAddress = fromAccount?.emailAddress ?? ""
        let recipients = ([message.fromAddress] + message.to + message.cc)
            .filter { $0 != myAddress }
            .joined(separator: ", ")
        composeDraft = ComposeDraft(
            mode: .replyAll(to: message),
            fromAccountID: message.accountID,
            to: recipients,
            subject: message.subject.hasPrefix("Re:") ? message.subject : "Re: \(message.subject)",
            signature: fromAccount?.signature ?? "Envoyé depuis MailPilot"
        )
        isComposePresented = true
    }

    func forward(_ message: EmailMessage) {
        let fromAccount = account(for: message.accountID)
        composeDraft = ComposeDraft(
            mode: .forward(message: message),
            fromAccountID: message.accountID,
            subject: message.subject.hasPrefix("Fwd:") ? message.subject : "Fwd: \(message.subject)",
            signature: fromAccount?.signature ?? "Envoyé depuis MailPilot"
        )
        isComposePresented = true
    }

    func sendDraft() {
        guard let fromID = composeDraft.fromAccountID,
              let fromAccount = account(for: fromID),
              !composeDraft.to.trimmingCharacters(in: .whitespaces).isEmpty else { return }

        let sentMessage = EmailMessage(
            accountID: fromAccount.id,
            folder: .sent,
            fromName: fromAccount.displayName,
            fromAddress: fromAccount.emailAddress,
            to: composeDraft.to.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) },
            cc: composeDraft.cc.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) },
            subject: composeDraft.subject.isEmpty ? "(Sans objet)" : composeDraft.subject,
            previewText: String(composeDraft.body.prefix(200)),
            bodyText: composeDraft.resolvedBody,
            receivedAt: Date(),
            isRead: true,
            priority: .normal,
            suggestedSummary: "Message envoyé.",
            securityFlags: .safe
        )

        // Mark original as replied if applicable
        switch composeDraft.mode {
        case .reply(let original), .replyAll(let original):
            mutate(original) { $0.isWaitingReply = false }
        default: break
        }

        messages.insert(sentMessage, at: 0)
        sidebarSelection = .folder(.sent)
        selectedFolder = .sent
        selectedAccountID = nil
        selectedMessageID = sentMessage.id
        isComposePresented = false
        composeDraft = ComposeDraft(fromAccountID: fromAccount.id, signature: fromAccount.signature)
        saveMessages()
    }

    // MARK: - Persistence

    private static func persistenceURL(for filename: String) -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(filename)
    }

    private static func load<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private func saveMessages() {
        let messages = self.messages
        Task.detached(priority: .utility) {
            try? JSONEncoder().encode(messages).write(to: Self.persistenceURL(for: "messages.json"))
        }
    }

    private func sanitizeForTranslation(_ body: String) -> String {
        var text = body
            .replacingOccurrences(of: "(?is)<style[^>]*>.*?</style>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "(?is)<script[^>]*>.*?</script>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
        text = text
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        // Keep translation latency acceptable on very large newsletters.
        if text.count > 4_000 {
            let end = text.index(text.startIndex, offsetBy: 4_000)
            return String(text[..<end])
        }
        return text
    }

    private func translateToFrench(source: String, language: NLLanguage, localOnly: Bool) async -> String? {
        #if canImport(FoundationModels)
        if localOnly, #available(iOS 26.0, macOS 26.0, *) {
            do {
                let model = SystemLanguageModel.default
                guard model.isAvailable else { return nil }
                let session = LanguageModelSession(
                    model: model,
                    instructions: Instructions("""
                    Traduis fidèlement le texte en français.
                    Conserve la structure en paragraphes, les URLs et la ponctuation.
                    Ne rajoute aucun commentaire.
                    """)
                )
                let response = try await session.respond(to: Prompt(source))
                return response.content.trimmingCharacters(in: .whitespacesAndNewlines)
            } catch {
                return fallbackNonAITranslation(source: source, language: language)
            }
        }
        #endif
        return fallbackNonAITranslation(source: source, language: language)
    }

    private func translateToFrenchWithTimeout(source: String, language: NLLanguage, localOnly: Bool) async -> String? {
        await withTaskGroup(of: String?.self) { group in
            group.addTask { [self] in
                await self.translateToFrench(source: source, language: language, localOnly: localOnly)
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                return "__TIMEOUT__"
            }

            if let first = await group.next() {
                group.cancelAll()
                if first == "__TIMEOUT__" {
                    return fallbackNonAITranslation(source: source, language: language)
                }
                return first
            }
            return nil
        }
    }

    private func fallbackNonAITranslation(source: String, language: NLLanguage) -> String? {
        guard language == .english else { return nil }
        let map: [String: String] = [
            "hello": "bonjour", "hi": "salut", "thanks": "merci", "thank": "merci",
            "please": "s'il vous plaît", "team": "équipe", "update": "mise à jour",
            "security": "sécurité", "account": "compte", "password": "mot de passe",
            "click": "cliquez", "view": "voir", "online": "en ligne", "news": "actualités",
            "today": "aujourd'hui", "tomorrow": "demain", "urgent": "urgent"
        ]
        let tokens = source.split(separator: " ")
        guard tokens.count > 8 else { return nil }
        let translated = tokens.map { token -> String in
            let cleaned = token.lowercased().trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
            if let replacement = map[cleaned] { return replacement }
            return String(token)
        }.joined(separator: " ")
        return "[Traduction partielle de secours]\n\n" + translated
    }

    private func saveTranslationCache() {
        let translations = self.translatedBodyByMessageID
        let statuses = self.translationStatusByMessageID
        let langs = self.detectedLanguageByMessageID
        Task.detached(priority: .utility) {
            try? JSONEncoder().encode(translations).write(to: Self.persistenceURL(for: "translations.json"))
            try? JSONEncoder().encode(statuses).write(to: Self.persistenceURL(for: "translation_status.json"))
            try? JSONEncoder().encode(langs).write(to: Self.persistenceURL(for: "translation_lang.json"))
        }
    }
}
