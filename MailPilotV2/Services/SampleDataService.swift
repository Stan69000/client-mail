import Foundation

enum SampleDataService {
    static func accounts() -> [Account] {
        [
            Account(displayName: "Stan Gmail", emailAddress: "stan@gmail.com", provider: .gmail, colorSeed: "red", previewMode: .smart, allowRemoteImages: false, smartSummaryEnabled: true),
            Account(displayName: "Yahoo Perso", emailAddress: "stan_yahoo@yahoo.com", provider: .yahoo, colorSeed: "purple", previewMode: .compact, allowRemoteImages: false, smartSummaryEnabled: false),
            Account(displayName: "Infomaniak Pro", emailAddress: "contact@monsite.fr", provider: .infomaniak, colorSeed: "blue", previewMode: .readingPane, allowRemoteImages: false, smartSummaryEnabled: true),
            Account(displayName: "Live Ancien", emailAddress: "stan@live.fr", provider: .live, colorSeed: "cyan", previewMode: .compact, allowRemoteImages: false, smartSummaryEnabled: false),
            Account(displayName: "o2switch Support", emailAddress: "support@domaine.fr", provider: .o2switch, colorSeed: "green", previewMode: .readingPane, allowRemoteImages: false, smartSummaryEnabled: true),
            Account(displayName: "iCloud Perso", emailAddress: "stan@icloud.com", provider: .icloud, colorSeed: "gray", previewMode: .smart, allowRemoteImages: false, smartSummaryEnabled: true)
        ]
    }

    static func messages(accounts: [Account]) -> [EmailMessage] {
        let now = Date()
        func account(_ index: Int) -> UUID { accounts[index].id }
        return [
            EmailMessage(
                accountID: account(2),
                fromName: "Julie Martin",
                fromAddress: "julie@client.fr",
                to: [accounts[2].emailAddress],
                subject: "Validation devis campagne de mai",
                previewText: "Peux-tu valider le devis avant vendredi 16h ? Le PDF est joint.",
                bodyText: "Bonjour Stan,\n\nPeux-tu valider le devis avant vendredi 16h ? Le PDF est joint et l'équipe attend ton feu vert pour lancer la campagne.\n\nMerci !",
                receivedAt: now.addingTimeInterval(-3600),
                isActionRequired: true,
                priority: .high,
                attachments: [Attachment(fileName: "Devis_Mai.pdf", fileExtension: "pdf", sizeLabel: "420 Ko")],
                tags: ["Client", "Validation"],
                suggestedSummary: "Validation demandée avant vendredi 16h avec un PDF joint.",
                actionHint: "Valider ou répondre avant 16h.",
                securityFlags: .safe
            ),
            EmailMessage(
                accountID: account(0),
                fromName: "Google Workspace",
                fromAddress: "workspace-noreply@google.com",
                to: [accounts[0].emailAddress],
                subject: "Nouvelle connexion détectée",
                previewText: "Un nouvel appareil s'est connecté à votre compte.",
                bodyText: "Bonjour,\n\nNous avons détecté une nouvelle connexion sur votre compte. Si ce n'est pas vous, changez votre mot de passe immédiatement.",
                receivedAt: now.addingTimeInterval(-7200),
                isRead: false,
                priority: .critical,
                attachments: [],
                tags: ["Sécurité"],
                suggestedSummary: "Alerte sécurité Google concernant une nouvelle connexion.",
                actionHint: "Vérifier l'activité récente du compte.",
                securityFlags: MailSecurityFlags(suspiciousLink: false, spoofingRisk: false, trackingPixelBlocked: true, riskyAttachment: false)
            ),
            EmailMessage(
                accountID: account(4),
                fromName: "Faux Amazon",
                fromAddress: "delivery@amaz0n-help-pay.com",
                to: [accounts[4].emailAddress],
                subject: "Paiement refusé - action urgente",
                previewText: "Votre colis est bloqué. Ouvrez le fichier joint pour valider.",
                bodyText: "Bonjour,\n\nVotre colis est bloqué. Ouvrez le fichier joint et confirmez votre carte dans l'heure.\n\nMerci.",
                receivedAt: now.addingTimeInterval(-9800),
                priority: .critical,
                attachments: [Attachment(fileName: "Facture_transport.zip", fileExtension: "zip", sizeLabel: "2,1 Mo")],
                tags: ["Sécurité"],
                suggestedSummary: "Mail suspect demandant une action urgente avec archive jointe.",
                actionHint: "Ne pas ouvrir la pièce jointe.",
                securityFlags: MailSecurityFlags(suspiciousLink: true, spoofingRisk: true, trackingPixelBlocked: true, riskyAttachment: true)
            ),
            EmailMessage(
                accountID: account(5),
                fromName: "Photoweb",
                fromAddress: "news@photoweb.fr",
                to: [accounts[5].emailAddress],
                subject: "Vos tirages photo du week-end",
                previewText: "-30% jusqu'à ce soir sur les albums photo.",
                bodyText: "Profitez de -30% jusqu'à ce soir sur les albums photo.\n\nVoir l'offre.",
                receivedAt: now.addingTimeInterval(-14400),
                priority: .low,
                tags: ["Newsletter"],
                suggestedSummary: "Newsletter promotionnelle sans action prioritaire.",
                actionHint: nil,
                securityFlags: MailSecurityFlags(suspiciousLink: false, spoofingRisk: false, trackingPixelBlocked: true, riskyAttachment: false)
            ),
            EmailMessage(
                accountID: account(1),
                fromName: "Pierre",
                fromAddress: "pierre.ami@gmail.com",
                to: [accounts[1].emailAddress],
                subject: "Tu as vu pour samedi ?",
                previewText: "Je t'ai envoyé les détails, j'attends ton retour.",
                bodyText: "Hello,\n\nJe t'ai envoyé les détails pour samedi. Dis-moi vite si c'est bon pour toi.\n\nPierre",
                receivedAt: now.addingTimeInterval(-20000),
                isWaitingReply: true,
                priority: .normal,
                tags: ["Perso"],
                suggestedSummary: "Attente d'une réponse pour organiser samedi.",
                actionHint: "Répondre à Pierre aujourd'hui.",
                securityFlags: .safe
            ),
            EmailMessage(
                accountID: account(3),
                fromName: "Microsoft",
                fromAddress: "account-security-noreply@accountprotection.microsoft.com",
                to: [accounts[3].emailAddress],
                subject: "Code d'accès temporaire",
                previewText: "Votre code d'accès temporaire est 482913.",
                bodyText: "Votre code d'accès temporaire est 482913.\n\nSi vous n'avez rien demandé, sécurisez votre compte.",
                receivedAt: now.addingTimeInterval(-30000),
                isRead: true,
                priority: .high,
                tags: ["Sécurité", "OTP"],
                suggestedSummary: "Code temporaire Microsoft reçu récemment.",
                securityFlags: .safe
            ),
            EmailMessage(
                accountID: account(0),
                folder: .snoozed,
                fromName: "Compta",
                fromAddress: "factures@saas.com",
                to: [accounts[0].emailAddress],
                subject: "Facture avril disponible",
                previewText: "La facture d'avril est prête au téléchargement.",
                bodyText: "Bonjour,\n\nLa facture d'avril est disponible.\n\nCordialement",
                receivedAt: now.addingTimeInterval(-86000),
                isRead: true,
                isSnoozed: true,
                snoozeUntil: now.addingTimeInterval(86000),
                priority: .normal,
                attachments: [Attachment(fileName: "facture-avril.pdf", fileExtension: "pdf", sizeLabel: "212 Ko")],
                tags: ["Finance"],
                suggestedSummary: "Facture mise en attente jusqu'à demain.",
                securityFlags: .safe
            ),
            EmailMessage(
                accountID: account(2),
                folder: .sent,
                fromName: accounts[2].displayName,
                fromAddress: accounts[2].emailAddress,
                to: ["team@client.fr"],
                subject: "Compte-rendu envoyé",
                previewText: "Voici le compte-rendu promis après le call.",
                bodyText: "Bonjour,\n\nVoici le compte-rendu du point de ce matin.\n\nBien à vous.",
                receivedAt: now.addingTimeInterval(-100000),
                isRead: true,
                priority: .normal,
                tags: ["Suivi"],
                suggestedSummary: "Message envoyé avec le CR du matin.",
                securityFlags: .safe
            )
        ]
    }
}
