# MailPilot V2

Projet SwiftUI Xcode avec deux targets :
- **MailPilotV2 iOS**
- **MailPilotV2 macOS**

## Ce que cette V2 fait déjà
- vue unifiée multi-BAL simulée
- sidebar avec boîtes et vues utiles
- inbox, à traiter, en attente, snoozed, envoyés, archives
- aperçu détaillé avec résumé intelligent local simulé
- indicateurs sécurité / phishing / pièces jointes suspectes
- composition d'un mail avec choix de la boîte d'envoi
- réglages globaux + réglages par BAL
- base MVVM propre pour brancher un vrai moteur IMAP/OAuth ensuite

## Limite importante
Cette version est **fonctionnelle en local avec données simulées**.
Elle ne se connecte pas encore aux vraies boîtes Gmail, Yahoo, Infomaniak, Live, o2switch ou iCloud.

## Ouvrir le projet
1. Dézipper.
2. Ouvrir `MailPilotV2.xcodeproj` dans Xcode.
3. Choisir la target `MailPilotV2 macOS` ou `MailPilotV2 iOS`.
4. Lancer.

## Étape logique suivante
Brancher un service réel :
- OAuth Google / Microsoft
- IMAP/SMTP sécurisé pour les autres fournisseurs
- stockage Keychain
- synchronisation locale
