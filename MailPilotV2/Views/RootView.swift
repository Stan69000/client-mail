import SwiftUI

struct RootView: View {
    @EnvironmentObject private var mailboxStore: MailboxStore
    @EnvironmentObject private var settings: AppSettingsStore
    @State private var isSettingsPresented = false
    @State private var layoutMode: LayoutMode = .full

    private enum LayoutMode: String {
        case full
        case listWithSidebar
        case listOnly
    }

    var body: some View {
        Group {
            switch layoutMode {
            case .full:
                NavigationSplitView {
                    SidebarView()
                } content: {
                    MessageListView()
                } detail: {
                    MessageDetailHostView()
                }
            case .listWithSidebar:
                NavigationSplitView {
                    SidebarView()
                } detail: {
                    MessageListView()
                }
            case .listOnly:
                NavigationStack {
                    MessageListView()
                }
            }
        }
        .searchable(
            text: $mailboxStore.searchText,
            placement: .sidebar,
            prompt: "Rechercher un mail, expéditeur ou tag…"
        )
        .onChange(of: mailboxStore.searchText) { _, _ in
            mailboxStore.selectFirstVisibleMessageIfNeeded()
        }
        .sheet(isPresented: $mailboxStore.isComposePresented) {
            ComposeView()
                .environmentObject(mailboxStore)
                .environmentObject(settings)
        }
        .sheet(isPresented: $isSettingsPresented) {
            SettingsView()
                .environmentObject(settings)
                .environmentObject(mailboxStore)
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    mailboxStore.syncAll(settings: settings)
                } label: {
                    Label("Relever le courrier", systemImage: "arrow.triangle.2.circlepath")
                }
                .accessibilityLabel("Relever le courrier")
                #if os(macOS)
                .keyboardShortcut("r", modifiers: .command)
                #endif

                Button {
                    mailboxStore.composeNew(settings: settings)
                } label: {
                    Label("Nouveau mail", systemImage: "square.and.pencil")
                }
                .accessibilityLabel("Rédiger un nouveau mail")

                Button {
                    isSettingsPresented = true
                } label: {
                    Label("Réglages", systemImage: "gearshape")
                }
                .accessibilityLabel("Ouvrir les réglages")
                #if os(macOS)
                .keyboardShortcut(",", modifiers: .command)
                #endif

                Menu {
                    Button {
                        layoutMode = .full
                    } label: {
                        Label("Vue complète", systemImage: "rectangle.split.3x1")
                    }

                    Button {
                        layoutMode = .listWithSidebar
                    } label: {
                        Label("Masquer la lecture", systemImage: "sidebar.right")
                    }

                    Button {
                        layoutMode = .listOnly
                    } label: {
                        Label("Liste seule", systemImage: "list.bullet.rectangle")
                    }
                } label: {
                    Label("Affichage", systemImage: "rectangle.split.2x1")
                }
            }
        }
    }
}

struct MessageDetailHostView: View {
    @EnvironmentObject private var mailboxStore: MailboxStore
    @EnvironmentObject private var settings: AppSettingsStore

    var body: some View {
        Group {
            if let message = mailboxStore.selectedMessage {
                MessageDetailView(message: message)
                    .id(message.id)
                    .task(id: message.id) {
                        mailboxStore.generateSummaryIfNeeded(for: message, settings: settings)
                    }
            } else {
                ContentUnavailableView(
                    "Aucun message sélectionné",
                    systemImage: "tray",
                    description: Text("Sélectionne un mail dans la liste pour le lire.")
                )
            }
        }
    }
}
