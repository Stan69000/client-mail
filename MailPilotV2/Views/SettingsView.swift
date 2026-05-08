import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var mailboxStore: MailboxStore
    @State private var showAddAccount = false

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Réglages")
                    .font(.headline)
                    .fontWeight(.semibold)
                Spacer()
                Button("OK") { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(.bar)

            Divider()

            // Scrollable content
            Form {
                aiSection
                privacySection
                displaySection
                swipeSection
                accountsSection
                aboutSection
            }
            .formStyle(.grouped)
        }
        .sheet(isPresented: $showAddAccount) {
            AddAccountView()
                .environmentObject(mailboxStore)
                .environmentObject(settings)
        }
    }

    // MARK: - AI

    private var aiSection: some View {
        Section {
            Toggle("Résumés et aides IA", isOn: $settings.aiEnabled)

            Toggle("IA locale uniquement", isOn: $settings.localOnlyAI)
                .disabled(!settings.aiEnabled)

            if settings.aiEnabled && !settings.localOnlyAI {
                Label("Les résumés peuvent transiter par un serveur distant.", systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            Divider()

            LabeledContent("Diagnostic modèle", value: mailboxStore.aiRuntimeStatus())
            LabeledContent("Mode IA", value: settings.localOnlyAI ? "Local uniquement" : "Local + distant")

            if let selected = mailboxStore.selectedMessage {
                LabeledContent("Mail sélectionné", value: selected.subject)
                LabeledContent("Langue détectée", value: mailboxStore.detectedLanguageCode(for: selected.id) ?? "—")
                LabeledContent("Traduction", value: mailboxStore.translationStatus(for: selected.id) ?? "Pas de tentative")
            } else {
                LabeledContent("Mail sélectionné", value: "Aucun")
            }
        } header: {
            Label("Intelligence artificielle", systemImage: "sparkles")
        }
    }

    // MARK: - Privacy

    private var privacySection: some View {
        Section {
            Toggle("Bloquer les images distantes", isOn: $settings.blockRemoteImages)

            Toggle("Verrouillage biométrique", isOn: $settings.biometricLockEnabled)

            if settings.biometricLockEnabled {
                Label("L'app se verrouillera au prochain lancement.", systemImage: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Label("Confidentialité & Sécurité", systemImage: "lock.shield")
        }
    }

    // MARK: - Display

    private var displaySection: some View {
        Section {
            Toggle("Afficher seulement les non lus", isOn: $settings.showUnreadOnly)
            Toggle("Affichage compact", isOn: $settings.compactDensity)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Snooze par défaut")
                    Spacer()
                    Text("\(Int(settings.preferredSnoozeHours)) h")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Slider(value: $settings.preferredSnoozeHours, in: 1...72, step: 1)
            }
        } header: {
            Label("Affichage", systemImage: "rectangle.split.3x1")
        }
    }

    // MARK: - Swipe Actions

    private var swipeSection: some View {
        Section {
            Picker("Glissement gauche", selection: $settings.swipeLeadingAction) {
                ForEach(SwipeAction.allCases) { action in
                    Label(action.rawValue, systemImage: action.systemImage).tag(action)
                }
            }
            Picker("Glissement droit", selection: $settings.swipeTrailingAction) {
                ForEach(SwipeAction.allCases) { action in
                    Label(action.rawValue, systemImage: action.systemImage).tag(action)
                }
            }
        } header: {
            Label("Gestes de liste", systemImage: "hand.draw")
        } footer: {
            Text("La suppression est toujours disponible en glissement droit complet.")
        }
    }

    // MARK: - Accounts

    private var accountsSection: some View {
        Section {
            ForEach($mailboxStore.accounts) { $account in
                AccountSettingsRow(account: $account) {
                    mailboxStore.accounts.removeAll { $0.id == account.id }
                    mailboxStore.saveAccounts()
                }
                .onChange(of: account) { _, newValue in
                    mailboxStore.updateAccount(newValue)
                }
            }

            Button {
                showAddAccount = true
            } label: {
                Label("Ajouter une boîte mail", systemImage: "plus.circle.fill")
                    .foregroundStyle(Color.accentColor)
            }

            Button {
                mailboxStore.syncAll(settings: settings)
            } label: {
                Label("Synchroniser toutes les boîtes", systemImage: "arrow.triangle.2.circlepath")
            }
        } header: {
            Label("Boîtes mail", systemImage: "envelope.open")
        } footer: {
            Text("Gmail, iCloud et Yahoo nécessitent un mot de passe d'application. Configurez-le en dépliant chaque boîte.")
        }
    }

    // MARK: - About

    private var aboutSection: some View {
        Section {
            LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—")
            LabeledContent("Build", value: Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—")

            Button(role: .destructive) {
                let sampleAccounts = SampleDataService.accounts()
                mailboxStore.accounts = sampleAccounts
                mailboxStore.messages = SampleDataService.messages(accounts: sampleAccounts)
                mailboxStore.saveAccounts()
            } label: {
                Label("Réinitialiser les données", systemImage: "arrow.counterclockwise")
            }
        } header: {
            Label("À propos", systemImage: "info.circle")
        }
    }
}

// MARK: - Account Settings Row

struct AccountSettingsRow: View {
    @Binding var account: Account
    var onDelete: (() -> Void)? = nil

    @EnvironmentObject private var mailboxStore: MailboxStore
    @EnvironmentObject private var settings: AppSettingsStore
    @State private var passwordInput = ""
    @State private var hasPassword = false
    @State private var editingPassword = false
    @State private var passwordSavedFeedback = false
    @State private var passwordSaveFailed = false

    private func commitPassword() {
        guard !passwordInput.isEmpty else { return }
        let ok = KeychainService.savePassword(passwordInput, forEmail: account.emailAddress)
        passwordSaveFailed = !ok
        if ok {
            hasPassword = true
            editingPassword = false
            passwordSavedFeedback = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { passwordSavedFeedback = false }
        }
        passwordInput = ""
    }

    var body: some View {
        DisclosureGroup {
            Toggle("Activer cette boîte", isOn: $account.isEnabled)

            Picker("Aperçu", selection: $account.previewMode) {
                ForEach(PreviewMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }

            Toggle("Images distantes", isOn: $account.allowRemoteImages)
            Toggle("Résumé IA", isOn: $account.smartSummaryEnabled)

            VStack(alignment: .leading, spacing: 4) {
                Text("Signature")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Signature", text: $account.signature, axis: .vertical)
                    .font(.subheadline)
                    .lineLimit(3...6)
            }
            .padding(.vertical, 4)

            // MARK: IMAP Sync
            Divider()

            VStack(alignment: .leading, spacing: 10) {
                Label("Synchronisation IMAP", systemImage: "arrow.triangle.2.circlepath")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                if hasPassword && !editingPassword {
                    HStack {
                        Label("Mot de passe enregistré", systemImage: "lock.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                        Spacer()
                        Button("Modifier") {
                            editingPassword = true
                            passwordInput = ""
                        }
                        .font(.caption)
                    }
                } else {
                    HStack {
                        SecureField(
                            hasPassword ? "Nouveau mot de passe d'app" : "Mot de passe d'application",
                            text: $passwordInput
                        )
                        .font(.subheadline)
                        .onSubmit { commitPassword() }

                        if !passwordInput.isEmpty {
                            Button { commitPassword() } label: {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                            }
                            .buttonStyle(.plain)
                        } else if editingPassword {
                            Button("Annuler") {
                                editingPassword = false
                                passwordInput = ""
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    }

                    if passwordSavedFeedback {
                        Text("Mot de passe enregistré ✓")
                            .font(.caption2)
                            .foregroundStyle(.green)
                    }
                    if passwordSaveFailed {
                        Text("Échec — vérifiez que l'app est bien signée dans Xcode.")
                            .font(.caption2)
                            .foregroundStyle(.red)
                    }
                }

                providerHint

                HStack {
                    if let status = mailboxStore.syncStatus[account.id] {
                        Text(status)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    Spacer()
                    Button {
                        // Save password first if the field has unsaved content
                        if !passwordInput.isEmpty { commitPassword() }
                        let pwd = KeychainService.loadPassword(forEmail: account.emailAddress)
                        mailboxStore.syncAccount(account, password: pwd, settings: settings)
                    } label: {
                        Label("Sync", systemImage: "arrow.clockwise")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(!hasPassword && passwordInput.isEmpty)

                    Button {
                        if !passwordInput.isEmpty { commitPassword() }
                        let pwd = KeychainService.loadPassword(forEmail: account.emailAddress)
                        mailboxStore.purgeInboxAndResync(account, password: pwd, settings: settings)
                    } label: {
                        Label("Purger + Resync", systemImage: "arrow.clockwise.circle")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(!hasPassword && passwordInput.isEmpty)
                }
            }
            .padding(.vertical, 4)

        } label: {
            HStack(spacing: 12) {
                ZStack(alignment: .bottomTrailing) {
                    AccountAvatar(account: account, size: 36)
                    Image(systemName: account.provider.systemImage)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(2)
                        .background(account.avatarColor)
                        .clipShape(Circle())
                        .offset(x: 4, y: 4)
                }
                .padding(.trailing, 4)

                VStack(alignment: .leading, spacing: 2) {
                    Text(account.displayName)
                        .fontWeight(.medium)
                    Text(account.emailAddress)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(account.provider.rawValue)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                Spacer()
                if !account.isEnabled {
                    Text("Désactivé")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let onDelete {
                    Button(role: .destructive) {
                        onDelete()
                    } label: {
                        Image(systemName: "trash")
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Supprimer cette boîte")
                }
            }
        }
        .onAppear {
            hasPassword = KeychainService.loadPassword(forEmail: account.emailAddress) != nil
        }
    }

    @ViewBuilder
    private var providerHint: some View {
        let text: String = {
            switch account.provider {
            case .gmail:
                return "Gmail → Mon compte Google → Sécurité → Mots de passe des applications"
            case .icloud:
                return "iCloud → appleid.apple.com → Sécurité → Mots de passe propres à l'app"
            case .yahoo:
                return "Yahoo → Sécurité du compte → Générer un mot de passe d'app"
            case .live:
                return "Outlook → Sécurité → Mot de passe d'application"
            default:
                return "Utilisez votre mot de passe habituel ou le mot de passe IMAP de votre hébergeur."
            }
        }()
        Text(text)
            .font(.caption2)
            .foregroundStyle(.tertiary)
    }
}

// MARK: - Add Account View

struct AddAccountView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var mailboxStore: MailboxStore
    @EnvironmentObject private var settings: AppSettingsStore

    @State private var displayName = ""
    @State private var emailAddress = ""
    @State private var provider: Account.Provider = .gmail
    @State private var colorSeed = "blue"
    @State private var signature = ""
    @State private var password = ""
    @State private var customImapHost = ""
    @State private var customImapUsername = ""

    private let colorOptions: [(String, Color)] = [
        ("red", .red), ("orange", .orange), ("yellow", .yellow),
        ("green", .green), ("blue", .blue), ("purple", .purple),
        ("cyan", .cyan), ("pink", .pink), ("gray", Color(.systemGray))
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("Identité") {
                    TextField("Nom affiché", text: $displayName)
                    #if os(iOS)
                    TextField("Adresse email", text: $emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    #else
                    TextField("Adresse email", text: $emailAddress)
                        .autocorrectionDisabled()
                    #endif
                }

                Section("Fournisseur") {
                    Picker("Service", selection: $provider) {
                        ForEach(Account.Provider.allCases) { p in
                            Label(p.rawValue, systemImage: p.systemImage).tag(p)
                        }
                    }
                    #if os(macOS)
                    .pickerStyle(.radioGroup)
                    #else
                    .pickerStyle(.menu)
                    #endif
                }

                Section("Couleur de l'avatar") {
                    LazyVGrid(columns: Array(repeating: .init(.flexible()), count: 9), spacing: 12) {
                        ForEach(colorOptions, id: \.0) { seed, color in
                            Button {
                                colorSeed = seed
                            } label: {
                                Circle()
                                    .fill(color)
                                    .frame(width: 28, height: 28)
                                    .overlay(Circle().strokeBorder(.white, lineWidth: colorSeed == seed ? 3 : 0))
                                    .shadow(color: colorSeed == seed ? color : .clear, radius: 4)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 8)
                }

                Section("Signature") {
                    TextField(
                        "Signature",
                        text: $signature,
                        prompt: Text("Envoyé depuis MailPilot"),
                        axis: .vertical
                    )
                    .lineLimit(3...6)
                }

                Section {
                    SecureField(
                        "Mot de passe",
                        text: $password,
                        prompt: Text("Mot de passe ou mot de passe d'app")
                    )

                    if provider == .custom {
                        TextField(
                            "Serveur IMAP",
                            text: $customImapHost,
                            prompt: Text("imap.example.com")
                        )
                        .autocorrectionDisabled()
                        TextField(
                            "Identifiant",
                            text: $customImapUsername,
                            prompt: Text("Si différent de l'email")
                        )
                        .autocorrectionDisabled()
                    }
                } header: {
                    Label("Connexion IMAP", systemImage: "network")
                } footer: {
                    Group {
                        switch provider {
                        case .gmail:
                            Text("Gmail → Mots de passe des applications (Mon compte Google → Sécurité).")
                        case .icloud:
                            Text("iCloud → Mots de passe propres à l'app (appleid.apple.com → Sécurité).")
                        case .yahoo:
                            Text("Yahoo → Générer un mot de passe d'app (Sécurité du compte Yahoo).")
                        default:
                            Text("Utilisez votre mot de passe habituel ou le mot de passe IMAP de votre hébergeur.")
                        }
                    }
                    .font(.caption)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Nouvelle boîte mail")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ajouter") {
                        let email = emailAddress.trimmingCharacters(in: .whitespaces)
                        let host  = customImapHost.trimmingCharacters(in: .whitespaces)
                        let user  = customImapUsername.trimmingCharacters(in: .whitespaces)
                        mailboxStore.addAccount(
                            displayName: displayName.trimmingCharacters(in: .whitespaces),
                            emailAddress: email,
                            provider: provider,
                            colorSeed: colorSeed,
                            signature: signature.isEmpty ? settings.defaultSignature : signature,
                            customImapHost: host.isEmpty ? nil : host,
                            customImapUsername: user.isEmpty ? nil : user
                        )
                        if !password.isEmpty {
                            KeychainService.savePassword(password, forEmail: email)
                        }
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(!isValid)
                }
            }
        }
    }

    private var isValid: Bool {
        !displayName.trimmingCharacters(in: .whitespaces).isEmpty
        && emailAddress.contains("@")
    }
}
