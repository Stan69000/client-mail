import SwiftUI

struct MessageListView: View {
    @EnvironmentObject private var mailboxStore: MailboxStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        List(selection: selectedMessageBinding) {
            ForEach(visibleMessages) { message in
                Group {
                    if settings.compactDensity {
                        CompactMessageRowView(message: message)
                    } else {
                        MessageRowView(message: message)
                    }
                }
                .tag(message.id)
                .swipeActions(edge: .leading, allowsFullSwipe: true) {
                    swipeButton(settings.swipeLeadingAction, message: message)
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    swipeButton(settings.swipeTrailingAction, message: message)
                    Button(role: .destructive) {
                        mailboxStore.delete(message)
                    } label: {
                        Label("Supprimer", systemImage: "trash")
                    }
                }
                .contextMenu { messageContextMenu(message) }
            }
        }
        .navigationTitle(title)
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button {
                    mailboxStore.markAllRead()
                } label: {
                    Label("Tout marquer lu", systemImage: "envelope.open")
                }
                .disabled(visibleMessages.allSatisfy { $0.isRead })
            }
            #if os(macOS)
            ToolbarItem(placement: .automatic) {
                Button {
                    openSelectedMessageInWindow()
                } label: {
                    Label("Ouvrir", systemImage: "macwindow")
                }
                .keyboardShortcut(.return, modifiers: [])
                .disabled(mailboxStore.selectedMessageID == nil)
            }
            #endif
        }
        .overlay {
            if visibleMessages.isEmpty {
                emptyView
            }
        }
    }

    // MARK: - Swipe

    @ViewBuilder
    private func swipeButton(_ action: SwipeAction, message: EmailMessage) -> some View {
        Button {
            performAction(action, on: message)
        } label: {
            Label(action.rawValue, systemImage: resolvedSystemImage(action, message: message))
        }
        .tint(action.tint)
    }

    private func resolvedSystemImage(_ action: SwipeAction, message: EmailMessage) -> String {
        if action == .toggleRead {
            return message.isRead ? "envelope.badge" : "envelope.open"
        }
        if action == .flag {
            return message.isFlagged ? "star.slash" : "star"
        }
        return action.systemImage
    }

    private func performAction(_ action: SwipeAction, on message: EmailMessage) {
        switch action {
        case .toggleRead: mailboxStore.toggleRead(message)
        case .snooze: mailboxStore.snooze(message, hours: settings.preferredSnoozeHours)
        case .archive: mailboxStore.archive(message)
        case .flag: mailboxStore.toggleFlagged(message)
        case .delete: mailboxStore.delete(message)
        }
    }

    // MARK: - Context Menu

    @ViewBuilder
    private func messageContextMenu(_ message: EmailMessage) -> some View {
        #if os(macOS)
        Button {
            mailboxStore.selectedMessageID = message.id
            openWindow(id: "mail-detail", value: message.id)
        } label: {
            Label("Ouvrir dans une fenêtre", systemImage: "macwindow")
        }

        Divider()
        #endif

        Button {
            mailboxStore.reply(to: message)
        } label: {
            Label("Répondre", systemImage: "arrowshape.turn.up.left")
        }
        Button {
            mailboxStore.forward(message)
        } label: {
            Label("Transférer", systemImage: "arrowshape.turn.up.right")
        }

        Divider()

        Button {
            mailboxStore.toggleRead(message)
        } label: {
            Label(
                message.isRead ? "Marquer non lu" : "Marquer lu",
                systemImage: message.isRead ? "envelope.badge" : "envelope.open"
            )
        }
        Button {
            mailboxStore.toggleFlagged(message)
        } label: {
            Label(
                message.isFlagged ? "Retirer l'étoile" : "Marquer d'une étoile",
                systemImage: message.isFlagged ? "star.slash" : "star"
            )
        }
        Button {
            mailboxStore.toggleActionRequired(message)
        } label: {
            Label("À traiter", systemImage: "bolt.badge.clock")
        }

        Divider()

        Button {
            mailboxStore.snooze(message, hours: settings.preferredSnoozeHours)
        } label: {
            Label("Snooze (\(Int(settings.preferredSnoozeHours))h)", systemImage: "moon.zzz")
        }
        Button {
            mailboxStore.archive(message)
        } label: {
            Label("Archiver", systemImage: "archivebox")
        }

        Divider()

        Button(role: .destructive) {
            mailboxStore.delete(message)
        } label: {
            Label("Supprimer", systemImage: "trash")
        }
    }

    // MARK: - Helpers

    private var visibleMessages: [EmailMessage] {
        let base = mailboxStore.filteredMessages
        return settings.showUnreadOnly ? base.filter { !$0.isRead } : base
    }

    private var selectedMessageBinding: Binding<UUID?> {
        Binding<UUID?>(
            get: { mailboxStore.selectedMessageID },
            set: { newValue in
                mailboxStore.selectedMessageID = newValue
                if let id = newValue,
                   let message = mailboxStore.messages.first(where: { $0.id == id }) {
                    mailboxStore.generateFrenchTranslationIfNeeded(for: message, settings: settings)
                }
            }
        )
    }

    private var title: String {
        if let accountID = mailboxStore.selectedAccountID,
           let account = mailboxStore.account(for: accountID) {
            return account.displayName
        }
        return mailboxStore.selectedFolder.label
    }

    private func openSelectedMessageInWindow() {
        #if os(macOS)
        guard let selectedID = mailboxStore.selectedMessageID else { return }
        openWindow(id: "mail-detail", value: selectedID)
        #endif
    }

    @ViewBuilder
    private var emptyView: some View {
        if !mailboxStore.searchText.isEmpty {
            ContentUnavailableView.search(text: mailboxStore.searchText)
        } else if settings.showUnreadOnly {
            ContentUnavailableView(
                "Aucun message non lu",
                systemImage: "checkmark.circle",
                description: Text("Tout est lu dans cette vue.")
            )
        } else {
            ContentUnavailableView(
                "Pas de message",
                systemImage: mailboxStore.selectedFolder.systemImage,
                description: Text("Cette boîte est vide.")
            )
        }
    }
}

// MARK: - Message Row (normal density)

struct MessageRowView: View {
    let message: EmailMessage

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                // Unread dot
                Circle()
                    .fill(message.isRead ? Color.clear : Color.accentColor)
                    .frame(width: 8, height: 8)
                    .padding(.top, 6)

                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(message.fromName)
                            .fontWeight(message.isRead ? .regular : .semibold)
                            .lineLimit(1)
                        if message.isFlagged {
                            Image(systemName: "star.fill")
                                .font(.caption2)
                                .foregroundStyle(.yellow)
                        }
                        if message.securityFlags.riskLevel == .high {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption2)
                                .foregroundStyle(.orange)
                                .accessibilityLabel("Mail suspect")
                        }
                    }
                    Text(message.subject)
                        .font(.headline)
                        .fontWeight(message.isRead ? .regular : .semibold)
                        .lineLimit(1)
                    Text(message.previewText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 6) {
                    Text(message.receivedAt, style: .relative)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if message.priority == .critical || message.priority == .high {
                        Text(message.priority.rawValue)
                            .font(.caption2)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(message.priority.color.opacity(0.15))
                            .foregroundStyle(message.priority.color)
                            .clipShape(Capsule())
                    }
                }
            }

            if message.isActionRequired || message.isWaitingReply || !message.attachments.isEmpty || !message.tags.isEmpty {
                HStack(spacing: 6) {
                    if message.isActionRequired {
                        MiniBadge(text: "À traiter", systemImage: "bolt.fill", tint: .orange)
                    }
                    if message.isWaitingReply {
                        MiniBadge(text: "En attente", systemImage: "hourglass", tint: .blue)
                    }
                    if !message.attachments.isEmpty {
                        MiniBadge(text: "\(message.attachments.count) PJ", systemImage: "paperclip", tint: .secondary)
                    }
                    ForEach(message.tags.prefix(2), id: \.self) { tag in
                        TagBadge(text: tag)
                    }
                }
                .padding(.leading, 16)
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityDescription)
    }

    private var accessibilityDescription: String {
        "\(message.fromName), \(message.subject), \(message.previewText). \(message.isRead ? "Lu" : "Non lu")"
    }
}

// MARK: - Compact Row

struct CompactMessageRowView: View {
    let message: EmailMessage

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(message.isRead ? Color.clear : Color.accentColor)
                .frame(width: 7, height: 7)

            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(message.fromName)
                        .font(.subheadline)
                        .fontWeight(message.isRead ? .regular : .semibold)
                        .lineLimit(1)
                    if message.isFlagged {
                        Image(systemName: "star.fill").font(.caption2).foregroundStyle(.yellow)
                    }
                    Spacer()
                    Text(message.receivedAt, style: .relative)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(message.subject)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(message.fromName), \(message.subject). \(message.isRead ? "Lu" : "Non lu")")
    }
}
