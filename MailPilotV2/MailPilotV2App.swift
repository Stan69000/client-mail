import SwiftUI
import LocalAuthentication

@main
struct MailPilotV2App: App {
    @StateObject private var settings = AppSettingsStore()
    @StateObject private var mailboxStore = MailboxStore()
    @State private var isUnlocked = false

    var body: some Scene {
        WindowGroup {
            Group {
                if settings.biometricLockEnabled && !isUnlocked {
                    LockScreenView(isUnlocked: $isUnlocked)
                } else {
                    RootView()
                        .environmentObject(settings)
                        .environmentObject(mailboxStore)
                }
            }
            .task {
                if !settings.biometricLockEnabled {
                    isUnlocked = true
                } else {
                    await authenticate()
                }
            }
        }
        #if os(macOS)
        .defaultSize(width: 1280, height: 800)
        #endif

        #if os(macOS)
        WindowGroup("Mail", id: "mail-detail", for: UUID.self) { $messageID in
            Group {
                if let messageID,
                   let message = mailboxStore.messages.first(where: { $0.id == messageID }) {
                    MessageDetailView(message: message)
                        .environmentObject(settings)
                        .environmentObject(mailboxStore)
                        .frame(minWidth: 900, minHeight: 700)
                } else {
                    ContentUnavailableView(
                        "Message indisponible",
                        systemImage: "envelope.badge",
                        description: Text("Le message n'existe plus ou n'est pas encore chargé.")
                    )
                    .frame(minWidth: 700, minHeight: 520)
                }
            }
        }
        #endif
    }

    private func authenticate() async {
        let context = LAContext()
        var error: NSError?
        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) {
            let success = (try? await context.evaluatePolicy(
                .deviceOwnerAuthenticationWithBiometrics,
                localizedReason: "Déverrouillez MailPilot"
            )) ?? false
            await MainActor.run { isUnlocked = success }
        } else {
            await MainActor.run { isUnlocked = true }
        }
    }
}

// MARK: - Lock Screen

struct LockScreenView: View {
    @Binding var isUnlocked: Bool

    var body: some View {
        VStack(spacing: 32) {
            Spacer()

            Image(systemName: "lock.shield.fill")
                .font(.system(size: 72))
                .foregroundStyle(.tint)
                .symbolEffect(.pulse)

            VStack(spacing: 8) {
                Text("MailPilot")
                    .font(.largeTitle.bold())
                Text("Déverrouillez pour accéder à vos mails")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            Spacer()

            Button {
                Task { await authenticate() }
            } label: {
                Label("Déverrouiller", systemImage: biometricSystemImage)
                    .frame(maxWidth: 280)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .accessibilityLabel("Déverrouiller avec biométrie")

            Spacer()
        }
        .padding(32)
        .task { await authenticate() }
    }

    private var biometricSystemImage: String {
        #if os(iOS)
        let context = LAContext()
        var error: NSError?
        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) {
            return context.biometryType == .faceID ? "faceid" : "touchid"
        }
        return "lock.open"
        #else
        return "touchid"
        #endif
    }

    private func authenticate() async {
        let context = LAContext()
        var error: NSError?
        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) {
            let success = (try? await context.evaluatePolicy(
                .deviceOwnerAuthenticationWithBiometrics,
                localizedReason: "Déverrouillez MailPilot"
            )) ?? false
            await MainActor.run { isUnlocked = success }
        } else {
            await MainActor.run { isUnlocked = true }
        }
    }
}
