import Foundation
import SwiftUI

final class AppSettingsStore: ObservableObject {
    private let defaults = UserDefaults.standard

    @Published var aiEnabled: Bool              { didSet { save(aiEnabled, for: .aiEnabled) } }
    @Published var localOnlyAI: Bool            { didSet { save(localOnlyAI, for: .localOnlyAI) } }
    @Published var blockRemoteImages: Bool      { didSet { save(blockRemoteImages, for: .blockRemoteImages) } }
    @Published var biometricLockEnabled: Bool   { didSet { save(biometricLockEnabled, for: .biometricLockEnabled) } }
    @Published var showUnreadOnly: Bool         { didSet { save(showUnreadOnly, for: .showUnreadOnly) } }
    @Published var compactDensity: Bool         { didSet { save(compactDensity, for: .compactDensity) } }
    @Published var preferredSnoozeHours: Double { didSet { save(preferredSnoozeHours, for: .preferredSnoozeHours) } }
    @Published var defaultSignature: String     { didSet { save(defaultSignature, for: .defaultSignature) } }
    @Published var swipeLeadingAction: SwipeAction {
        didSet { save(swipeLeadingAction.rawValue, for: .swipeLeadingAction) }
    }
    @Published var swipeTrailingAction: SwipeAction {
        didSet { save(swipeTrailingAction.rawValue, for: .swipeTrailingAction) }
    }

    private enum Keys: String {
        case aiEnabled, localOnlyAI, blockRemoteImages, biometricLockEnabled
        case showUnreadOnly, compactDensity, preferredSnoozeHours, defaultSignature
        case swipeLeadingAction, swipeTrailingAction
    }

    init() {
        defaults.register(defaults: [
            Keys.aiEnabled.rawValue: true,
            Keys.localOnlyAI.rawValue: true,
            Keys.blockRemoteImages.rawValue: true,
            Keys.biometricLockEnabled.rawValue: false,
            Keys.showUnreadOnly.rawValue: false,
            Keys.compactDensity.rawValue: false,
            Keys.preferredSnoozeHours.rawValue: 24.0,
            Keys.defaultSignature.rawValue: "Envoyé depuis MailPilot",
            Keys.swipeLeadingAction.rawValue: SwipeAction.toggleRead.rawValue,
            Keys.swipeTrailingAction.rawValue: SwipeAction.snooze.rawValue,
        ])

        aiEnabled = defaults.bool(forKey: Keys.aiEnabled.rawValue)
        localOnlyAI = defaults.bool(forKey: Keys.localOnlyAI.rawValue)
        blockRemoteImages = defaults.bool(forKey: Keys.blockRemoteImages.rawValue)
        biometricLockEnabled = defaults.bool(forKey: Keys.biometricLockEnabled.rawValue)
        showUnreadOnly = defaults.bool(forKey: Keys.showUnreadOnly.rawValue)
        compactDensity = defaults.bool(forKey: Keys.compactDensity.rawValue)
        preferredSnoozeHours = defaults.double(forKey: Keys.preferredSnoozeHours.rawValue)
        defaultSignature = defaults.string(forKey: Keys.defaultSignature.rawValue) ?? "Envoyé depuis MailPilot"
        swipeLeadingAction = SwipeAction(rawValue: defaults.string(forKey: Keys.swipeLeadingAction.rawValue) ?? "") ?? .toggleRead
        swipeTrailingAction = SwipeAction(rawValue: defaults.string(forKey: Keys.swipeTrailingAction.rawValue) ?? "") ?? .snooze
    }

    private func save(_ value: any Any, for key: Keys) {
        defaults.set(value, forKey: key.rawValue)
    }
}

enum SwipeAction: String, CaseIterable, Identifiable {
    case toggleRead = "Marquer lu/non lu"
    case snooze = "Snooze"
    case archive = "Archiver"
    case flag = "Marquer d'une étoile"
    case delete = "Supprimer"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .toggleRead: return "envelope.open"
        case .snooze: return "moon.zzz"
        case .archive: return "archivebox"
        case .flag: return "star"
        case .delete: return "trash"
        }
    }

    var tint: Color {
        switch self {
        case .toggleRead: return .blue
        case .snooze: return .orange
        case .archive: return .green
        case .flag: return .yellow
        case .delete: return .red
        }
    }
}
