import SwiftUI

struct ComposeView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var mailboxStore: MailboxStore

    @State private var showDiscardConfirmation = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Expéditeur") {
                    Picker("Depuis", selection: fromAccountBinding) {
                        ForEach(mailboxStore.activeAccounts) { account in
                            HStack {
                                AccountAvatar(account: account, size: 20)
                                Text("\(account.displayName) — \(account.emailAddress)")
                            }
                            .tag(Optional(account.id))
                        }
                    }
                }

                Section("Destinataires") {
                    recipientField(label: "À", text: $mailboxStore.composeDraft.to)
                    recipientField(label: "Cc", text: $mailboxStore.composeDraft.cc)
                }

                Section {
                    TextField("Sujet", text: $mailboxStore.composeDraft.subject)
                        .accessibilityLabel("Sujet")
                }

                Section("Message") {
                    TextEditor(text: $mailboxStore.composeDraft.body)
                        .frame(minHeight: 200)
                        .accessibilityLabel("Corps du message")

                    TextField("Signature", text: $mailboxStore.composeDraft.signature, axis: .vertical)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(3...6)
                        .accessibilityLabel("Signature")
                }

                if let quoted = mailboxStore.composeDraft.quotedContent {
                    Section("Message original") {
                        Text(quoted)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
            }
            .navigationTitle(mailboxStore.composeDraft.navigationTitle)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") {
                        if mailboxStore.composeDraft.hasContent {
                            showDiscardConfirmation = true
                        } else {
                            dismiss()
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Envoyer") {
                        mailboxStore.sendDraft()
                    }
                    .fontWeight(.semibold)
                    .disabled(!isReadyToSend)
                }
            }
            .confirmationDialog(
                "Abandonner ce message ?",
                isPresented: $showDiscardConfirmation,
                titleVisibility: .visible
            ) {
                Button("Abandonner le brouillon", role: .destructive) { dismiss() }
                Button("Annuler", role: .cancel) { }
            }
        }
    }

    @ViewBuilder
    private func recipientField(label: String, text: Binding<String>) -> some View {
        #if os(iOS)
        TextField(label, text: text)
            .textInputAutocapitalization(.never)
            .keyboardType(.emailAddress)
            .accessibilityLabel(label)
        #else
        TextField(label, text: text)
            .accessibilityLabel(label)
        #endif
    }

    private var fromAccountBinding: Binding<UUID?> {
        Binding(
            get: { mailboxStore.composeDraft.fromAccountID ?? mailboxStore.activeAccounts.first?.id },
            set: { newID in
                mailboxStore.composeDraft.fromAccountID = newID
                if let id = newID, let account = mailboxStore.account(for: id) {
                    mailboxStore.composeDraft.signature = account.signature
                }
            }
        )
    }

    private var isReadyToSend: Bool {
        !mailboxStore.composeDraft.to.trimmingCharacters(in: .whitespaces).isEmpty
    }
}
