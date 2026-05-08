import SwiftUI

struct SidebarView: View {
    @EnvironmentObject private var mailboxStore: MailboxStore

    var body: some View {
        List(selection: sidebarBinding) {
            Section("Boîtes") {
                Label("Toutes les boîtes", systemImage: "tray.2")
                    .tag(SidebarItem.allAccounts)
                    .accessibilityLabel("Toutes les boîtes")

                ForEach(mailboxStore.activeAccounts) { account in
                    HStack(spacing: 12) {
                        AccountAvatar(account: account, size: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(account.displayName)
                                .fontWeight(.medium)
                            Text(account.emailAddress)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .tag(SidebarItem.account(account.id))
                    .accessibilityLabel("\(account.displayName), \(account.emailAddress)")
                }
            }

            Section("Vues") {
                ForEach(MailFolder.allCases) { folder in
                    HStack {
                        Label(folder.label, systemImage: folder.systemImage)
                        Spacer()
                        if folder.showsUnreadBadge {
                            let count = mailboxStore.unreadCount(for: folder)
                            if count > 0 {
                                UnreadBadge(count: count)
                            }
                        }
                    }
                    .tag(SidebarItem.folder(folder))
                    .accessibilityLabel(folder.label)
                }
            }

            Section("Résumé") {
                HStack {
                    Label("Non lus", systemImage: "envelope.badge")
                    Spacer()
                    if mailboxStore.totalUnreadCount > 0 {
                        Text("\(mailboxStore.totalUnreadCount)")
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("\(mailboxStore.totalUnreadCount) non lus")
                    }
                }

                HStack {
                    Label("Mails suspects", systemImage: "shield.lefthalf.filled.badge.exclamationmark")
                    Spacer()
                    if mailboxStore.highRiskCount > 0 {
                        Text("\(mailboxStore.highRiskCount)")
                            .foregroundStyle(.orange)
                            .accessibilityLabel("\(mailboxStore.highRiskCount) mails suspects")
                    }
                }
            }
        }
        .navigationTitle("MailPilot")
        .listStyle(.sidebar)
    }

    private var sidebarBinding: Binding<SidebarItem?> {
        Binding<SidebarItem?>(
            get: { mailboxStore.sidebarSelection },
            set: { newValue in
                if let newValue { mailboxStore.selectSidebarItem(newValue) }
            }
        )
    }
}

struct UnreadBadge: View {
    let count: Int

    var body: some View {
        Text("\(count)")
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Color.accentColor)
            .clipShape(Capsule())
            .accessibilityLabel("\(count) non lus")
    }
}
