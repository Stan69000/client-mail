import Foundation
import SwiftUI
import WebKit

struct MessageDetailView: View {
    @EnvironmentObject private var mailboxStore: MailboxStore
    @EnvironmentObject private var settings: AppSettingsStore
    let message: EmailMessage
    @State private var renderMode: RenderMode = .rich
    @State private var loadRemoteImagesForMessage = false
    @State private var showOriginalMail = false

    private enum RenderMode: String, CaseIterable, Identifiable {
        case rich = "Mise en forme"
        case plain = "Texte brut"

        var id: String { rawValue }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                if settings.aiEnabled, let account = mailboxStore.account(for: message.accountID), account.smartSummaryEnabled {
                    SmartSummaryCard(summary: message.suggestedSummary, actionHint: message.actionHint)
                }
                if message.securityFlags.riskLevel != .low {
                    securityCard
                }
                attachmentSection
                bodyCard
            }
            .padding(20)
        }
        .navigationTitle(message.subject)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { toolbarContent }
        .onAppear {
            if !message.isRead { mailboxStore.toggleRead(message) }
        }
        .task(id: message.id) {
            mailboxStore.generateFrenchTranslationIfNeeded(for: message, settings: settings)
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            // Reply group
            Button { mailboxStore.reply(to: message) } label: {
                Label("Répondre", systemImage: "arrowshape.turn.up.left")
            }
            .accessibilityLabel("Répondre")

            Menu {
                Button { mailboxStore.reply(to: message) } label: {
                    Label("Répondre", systemImage: "arrowshape.turn.up.left")
                }
                Button { mailboxStore.replyAll(to: message) } label: {
                    Label("Répondre à tous", systemImage: "arrowshape.turn.up.left.2")
                }
                Button { mailboxStore.forward(message) } label: {
                    Label("Transférer", systemImage: "arrowshape.turn.up.right")
                }
            } label: {
                Label("Répondre…", systemImage: "arrowshape.turn.up.left.2")
            }
            .accessibilityLabel("Options de réponse")
        }

        ToolbarItemGroup(placement: .automatic) {
            Button {
                mailboxStore.toggleFlagged(message)
            } label: {
                Label(
                    message.isFlagged ? "Retirer l'étoile" : "Étoile",
                    systemImage: message.isFlagged ? "star.fill" : "star"
                )
            }
            .foregroundStyle(message.isFlagged ? .yellow : .primary)
            .accessibilityLabel(message.isFlagged ? "Retirer l'étoile" : "Marquer d'une étoile")

            Button {
                mailboxStore.toggleRead(message)
            } label: {
                Label(
                    message.isRead ? "Marquer non lu" : "Marquer lu",
                    systemImage: message.isRead ? "envelope.badge" : "envelope.open"
                )
            }

            Button {
                mailboxStore.toggleActionRequired(message)
            } label: {
                Label("À traiter", systemImage: message.isActionRequired ? "bolt.badge.clock.fill" : "bolt.badge.clock")
            }
            .foregroundStyle(message.isActionRequired ? .orange : .primary)
            .accessibilityLabel(message.isActionRequired ? "Retirer de À traiter" : "Marquer À traiter")

            Menu {
                if message.isSnoozed {
                    Button {
                        mailboxStore.unsnooze(message)
                    } label: {
                        Label("Annuler le report", systemImage: "moon.zzz.fill")
                    }
                } else {
                    Button {
                        mailboxStore.snooze(message, hours: settings.preferredSnoozeHours)
                    } label: {
                        Label("Snooze \(Int(settings.preferredSnoozeHours))h", systemImage: "moon.zzz")
                    }
                    Button { mailboxStore.snooze(message, hours: 1) } label: {
                        Label("Dans 1 heure", systemImage: "clock")
                    }
                    Button { mailboxStore.snooze(message, hours: 24) } label: {
                        Label("Demain", systemImage: "sunrise")
                    }
                    Button { mailboxStore.snooze(message, hours: 72) } label: {
                        Label("Dans 3 jours", systemImage: "calendar")
                    }
                }
            } label: {
                Label("Snooze", systemImage: "moon.zzz")
            }

            Button {
                mailboxStore.archive(message)
            } label: {
                Label("Archiver", systemImage: "archivebox")
            }

            Button(role: .destructive) {
                mailboxStore.delete(message)
            } label: {
                Label("Supprimer", systemImage: "trash")
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Subject
            Text(message.subject)
                .font(.title2.bold())
                .fixedSize(horizontal: false, vertical: true)

            // Sender row
            HStack(alignment: .top, spacing: 14) {
                CircleAvatar(text: String(message.fromName.prefix(2)).uppercased(), size: 44)

                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(message.fromName)
                            .font(.headline)
                        if message.isFlagged {
                            Image(systemName: "star.fill").foregroundStyle(.yellow).font(.caption)
                        }
                    }
                    Text(message.fromAddress)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if !message.to.isEmpty {
                        Text("À : \(message.to.joined(separator: ", "))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if !message.cc.isEmpty {
                        Text("Cc : \(message.cc.joined(separator: ", "))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 6) {
                    Text(message.receivedAt.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if message.priority != .normal {
                        Text(message.priority.rawValue)
                            .font(.caption2)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(message.priority.color.opacity(0.12))
                            .foregroundStyle(message.priority.color)
                            .clipShape(Capsule())
                    }

                    if let account = mailboxStore.account(for: message.accountID) {
                        Text(account.emailAddress)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        }
    }

    // MARK: - Security Card

    private var securityCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Sécurité", systemImage: "shield.checkered")
                .font(.headline)
                .foregroundStyle(message.securityFlags.riskLevel == .high ? .orange : .primary)

            ForEach(message.securityFlags.summary, id: \.self) { flag in
                HStack(spacing: 10) {
                    Image(systemName: message.securityFlags.riskLevel == .high
                          ? "exclamationmark.triangle.fill"
                          : "info.circle.fill")
                        .foregroundStyle(message.securityFlags.riskLevel == .high ? .orange : .secondary)
                    Text(flag)
                        .font(.subheadline)
                }
            }
        }
        .padding(18)
        .background(message.securityFlags.riskLevel == .high ? Color.orange.opacity(0.08) : Color.secondary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(message.securityFlags.riskLevel == .high ? Color.orange.opacity(0.3) : Color.clear)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Sécurité : \(message.securityFlags.summary.joined(separator: ". "))")
    }

    // MARK: - Attachments

    @ViewBuilder
    private var attachmentSection: some View {
        if !message.attachments.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Label("Pièces jointes (\(message.attachments.count))", systemImage: "paperclip")
                    .font(.headline)

                ForEach(message.attachments) { attachment in
                    HStack(spacing: 12) {
                        Image(systemName: attachment.riskLevel == .high ? "doc.badge.exclamationmark" : "doc.fill")
                            .font(.title3)
                            .foregroundStyle(attachment.riskLevel.color)
                            .frame(width: 32)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(attachment.fileName)
                                .font(.subheadline)
                                .fontWeight(.medium)
                            Text("\(attachment.fileExtension.uppercased()) · \(attachment.sizeLabel)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Text(attachment.riskLevel.label)
                            .font(.caption)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(attachment.riskLevel.color.opacity(0.12))
                            .foregroundStyle(attachment.riskLevel.color)
                            .clipShape(Capsule())
                    }
                    .padding(14)
                    .background(.thinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(attachment.fileName), \(attachment.sizeLabel), \(attachment.riskLevel.label)")
                }
            }
        }
    }

    // MARK: - Body

    private var bodyCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Contenu", systemImage: "text.alignleft")
                .font(.headline)

            if mailboxStore.isTranslationInProgress(for: message.id)
                || mailboxStore.translatedBody(for: message.id) != nil
                || mailboxStore.translationStatus(for: message.id) != nil {
                HStack(spacing: 10) {
                    if mailboxStore.isTranslationInProgress(for: message.id) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Traduction en cours…")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if let status = mailboxStore.translationStatus(for: message.id) {
                        Text(status)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if mailboxStore.translatedBody(for: message.id) != nil {
                        Button(showOriginalMail ? "Traduction FR" : "Mail original") {
                            showOriginalMail.toggle()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }

            if shouldShowRenderControls {
                Picker("Mode", selection: $renderMode) {
                    ForEach(RenderMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
            }

            if shouldShowRemoteImageButton {
                Button {
                    loadRemoteImagesForMessage = true
                } label: {
                    Label("Charger les images distantes", systemImage: "photo")
                }
                .buttonStyle(.bordered)
            }

            if let translated = mailboxStore.translatedBody(for: message.id), !showOriginalMail {
                Text(translated)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .lineSpacing(4)
            } else if renderMode == .plain {
                Text(plainTextBody)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .lineSpacing(4)
            } else if isHTML(message.bodyText) {
                MailHTMLView(html: message.bodyText, allowRemoteImages: allowRemoteImages)
                    .frame(minHeight: 520)
            } else if isMarkdown(message.bodyText) {
                MailHTMLView(html: markdownToHTML(message.bodyText), allowRemoteImages: allowRemoteImages)
                    .frame(minHeight: 520)
            } else {
                Text(message.bodyText)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .lineSpacing(4)
            }
        }
        .padding(18)
        .background(.thinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func isHTML(_ text: String) -> Bool {
        let lower = text.lowercased()
        return lower.contains("<html") || lower.contains("<body") || lower.contains("<div") || lower.contains("<table") || lower.contains("<img")
    }

    private func isMarkdown(_ text: String) -> Bool {
        text.contains("![") || text.contains("](http") || text.contains("**") || text.contains("\n---\n")
    }

    private var shouldShowRenderControls: Bool {
        isHTML(message.bodyText) || isMarkdown(message.bodyText)
    }

    private var shouldShowRemoteImageButton: Bool {
        !allowRemoteImages && (message.bodyText.lowercased().contains("<img") || message.bodyText.contains("!["))
    }

    private var allowRemoteImages: Bool {
        if loadRemoteImagesForMessage { return true }
        if let account = mailboxStore.account(for: message.accountID), account.allowRemoteImages { return true }
        return !settings.blockRemoteImages
    }

    private var plainTextBody: String {
        if isHTML(message.bodyText) {
            return message.bodyText
                .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
                .replacingOccurrences(of: "&nbsp;", with: " ")
                .replacingOccurrences(of: "&amp;", with: "&")
                .replacingOccurrences(of: "&lt;", with: "<")
                .replacingOccurrences(of: "&gt;", with: ">")
                .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return message.bodyText
    }
}

#if os(iOS)
private struct MailHTMLView: UIViewRepresentable {
    let html: String
    let allowRemoteImages: Bool

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let view = WKWebView(frame: .zero, configuration: config)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.isScrollEnabled = false
        return view
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        webView.loadHTMLString(wrappedHTML(html, allowRemoteImages: allowRemoteImages), baseURL: nil)
    }
}
#else
private struct MailHTMLView: NSViewRepresentable {
    let html: String
    let allowRemoteImages: Bool

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let view = WKWebView(frame: .zero, configuration: config)
        view.setValue(false, forKey: "drawsBackground")
        return view
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        webView.loadHTMLString(wrappedHTML(html, allowRemoteImages: allowRemoteImages), baseURL: nil)
    }
}
#endif

private func wrappedHTML(_ html: String, allowRemoteImages: Bool) -> String {
    let finalHTML = allowRemoteImages ? html : stripRemoteImages(in: html)
    return """
    <html>
      <head>
        <meta name="viewport" content="width=device-width, initial-scale=1.0" />
        <style>
          body { font: -apple-system-body; color: #111; margin: 0; background: transparent; }
          img { max-width: 100%; height: auto; }
          table { max-width: 100%; }
          pre { white-space: pre-wrap; word-wrap: break-word; }
        </style>
      </head>
      <body>
        \(finalHTML)
      </body>
    </html>
    """
}

private func stripRemoteImages(in html: String) -> String {
    replacingRegex(
        pattern: #"<img\b[^>]*\bsrc\s*=\s*[\"']https?://[^\"']*[\"'][^>]*>"#,
        in: html,
        template: "<div style=\"font: -apple-system-body; color:#666; padding:8px 0;\">[Image distante bloquée]</div>"
    )
}

private func markdownToHTML(_ markdown: String) -> String {
    var html = escapeHTML(markdown)
    html = html.replacingOccurrences(of: "\r\n", with: "\n")

    // Images: ![alt](url)
    html = replacingRegex(
        pattern: #"!\[([^\]]*)\]\(([^\s\)]+)(?:\s+\"[^\"]*\")?\)"#,
        in: html,
        template: "<img alt=\"$1\" src=\"$2\" />"
    )

    // Links: [text](url)
    html = replacingRegex(
        pattern: #"\[([^\]]+)\]\(([^\s\)]+)(?:\s+\"[^\"]*\")?\)"#,
        in: html,
        template: "<a href=\"$2\">$1</a>"
    )

    // Horizontal rules
    html = replacingRegex(pattern: #"(?m)^-{3,}$"#, in: html, template: "<hr />")

    // Bold markdown
    html = replacingRegex(pattern: #"\*\*(.+?)\*\*"#, in: html, template: "<strong>$1</strong>")

    // Paragraphs / line breaks
    let paragraphs = html
        .components(separatedBy: "\n\n")
        .map { block in
            let lineBroken = block.replacingOccurrences(of: "\n", with: "<br />")
            return "<p>\(lineBroken)</p>"
        }
        .joined(separator: "")

    return paragraphs
}

private func escapeHTML(_ text: String) -> String {
    text
        .replacingOccurrences(of: "&", with: "&amp;")
        .replacingOccurrences(of: "<", with: "&lt;")
        .replacingOccurrences(of: ">", with: "&gt;")
}

private func replacingRegex(pattern: String, in source: String, template: String) -> String {
    guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return source }
    let range = NSRange(source.startIndex..<source.endIndex, in: source)
    return regex.stringByReplacingMatches(in: source, options: [], range: range, withTemplate: template)
}

// MARK: - Smart Summary Card

struct SmartSummaryCard: View {
    let summary: String
    let actionHint: String?

    var body: some View {
        let trimmed = summary.trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(alignment: .leading, spacing: 12) {
            Label("Résumé intelligent", systemImage: "sparkles")
                .font(.headline)

            if trimmed.isEmpty {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Génération du résumé…")
                        .foregroundStyle(.secondary)
                }
            } else {
                Text(trimmed)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let actionHint, !trimmed.isEmpty {
                Divider()
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "checklist")
                        .foregroundStyle(.blue)
                    Text(actionHint)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(18)
        .background(
            LinearGradient(
                colors: [.blue.opacity(0.10), .purple.opacity(0.10)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Résumé : \(summary)\(actionHint.map { ". Action : \($0)" } ?? "")")
    }
}
