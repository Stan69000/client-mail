import Foundation

// MARK: - IMAP Sync Service

enum IMAPSyncService {

    /// Connect, authenticate, fetch up to 100 recent messages from INBOX, return as EmailMessage array.
    static func sync(account: Account, password: String) async throws -> [EmailMessage] {
        let client = IMAPClient()
        do {
            try await client.connect(host: account.imapHost, port: account.imapPort)
            try await client.login(user: account.imapUsername, password: password)
            try await client.selectInbox()

            let since = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()
            let allUIDs = try await client.searchUIDs(since: since)
            let uids = Array(allUIDs.suffix(100)) // keep newest 100

            let rawMessages = try await client.fetchHeaders(uids: uids)
            var bodyByUID: [Int: String] = [:]
            var sourceByUID: [Int: String] = [:]
            for uid in uids {
                bodyByUID[uid] = (try? await client.fetchBodyText(uid: uid)) ?? ""
                sourceByUID[uid] = (try? await client.fetchRawSource(uid: uid)) ?? ""
            }
            await client.logout()

            return rawMessages.compactMap { raw in
                convert(
                    raw,
                    bodyText: bodyByUID[raw.uid] ?? "",
                    fullSource: sourceByUID[raw.uid] ?? "",
                    account: account
                )
            }
        } catch {
            await client.logout()
            throw error
        }
    }

    // MARK: - Conversion

    private static func convert(_ raw: IMAPRawMessage, bodyText: String, fullSource: String, account: Account) -> EmailMessage? {
        guard raw.uid > 0 else { return nil }
        let h = parseHeaders(raw.headers)
        let decoded = decodeBodyText(fullSource.isEmpty ? bodyText : fullSource)
        return EmailMessage(
            accountID: account.id,
            folder: .inbox,
            fromName: h.fromName.isEmpty ? h.fromAddress : h.fromName,
            fromAddress: h.fromAddress,
            to: h.to,
            cc: h.cc,
            subject: h.subject.isEmpty ? "(Sans objet)" : h.subject,
            previewText: makePreview(from: decoded.preview),
            bodyText: decoded.content,
            receivedAt: raw.internalDate ?? h.date ?? Date(),
            isRead: raw.flags.contains("\\Seen"),
            isFlagged: raw.flags.contains("\\Flagged"),
            priority: .normal,
            suggestedSummary: "",
            securityFlags: .safe
        )
    }

    // MARK: - Header parsing

    private struct ParsedHeaders {
        var subject = ""
        var fromName = ""
        var fromAddress = ""
        var to: [String] = []
        var cc: [String] = []
        var date: Date? = nil
    }

    private static func parseHeaders(_ raw: String) -> ParsedHeaders {
        var h = ParsedHeaders()
        // Normalize + unfold continuation lines
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\n ", with: " ")
            .replacingOccurrences(of: "\n\t", with: " ")
        for line in normalized.components(separatedBy: "\n") {
            let lower = line.lowercased()
            if lower.hasPrefix("subject:") {
                h.subject = decodeRFC2047(String(line.dropFirst("subject:".count)).trimmingCharacters(in: .whitespaces))
            } else if lower.hasPrefix("from:") {
                let v = String(line.dropFirst("from:".count)).trimmingCharacters(in: .whitespaces)
                (h.fromName, h.fromAddress) = parseAddress(v)
            } else if lower.hasPrefix("to:") {
                let v = String(line.dropFirst("to:".count)).trimmingCharacters(in: .whitespaces)
                h.to = splitAddresses(v).map { parseAddress($0).1 }.filter { !$0.isEmpty }
            } else if lower.hasPrefix("cc:") {
                let v = String(line.dropFirst("cc:".count)).trimmingCharacters(in: .whitespaces)
                h.cc = splitAddresses(v).map { parseAddress($0).1 }.filter { !$0.isEmpty }
            } else if lower.hasPrefix("date:") {
                let v = String(line.dropFirst("date:".count)).trimmingCharacters(in: .whitespaces)
                h.date = parseRFC2822Date(v)
            }
        }
        return h
    }

    private struct DecodedBody {
        var content: String
        var preview: String
    }

    private static func decodeBodyText(_ raw: String) -> DecodedBody {
        let normalized = raw.replacingOccurrences(of: "\r\n", with: "\n")
        if let multipart = decodeMultipartBody(normalized) {
            return multipart
        }

        let text = normalized.trimmingCharacters(in: .whitespacesAndNewlines)
        if looksLikeHTML(text) {
            return DecodedBody(content: text, preview: stripHTML(text).trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return DecodedBody(content: text, preview: text)
    }

    private static func decodeMultipartBody(_ raw: String) -> DecodedBody? {
        guard let boundary = extractBoundary(from: raw) else { return nil }
        let marker = "--\(boundary)"
        let parts = raw.components(separatedBy: marker)

        var textPlain: String?
        var textHTML: String?

        for part in parts {
            let trimmed = part.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || trimmed == "--" || trimmed.hasPrefix("--") { continue }
            let (headers, body) = splitHeadersAndBody(trimmed)
            let contentType = headerValue("content-type", in: headers).lowercased()
            let transfer = headerValue("content-transfer-encoding", in: headers).lowercased()
            let decoded = decodeTransfer(body, encoding: transfer).trimmingCharacters(in: .whitespacesAndNewlines)

            if contentType.contains("text/plain"), !decoded.isEmpty {
                textPlain = decoded
            } else if contentType.contains("text/html"), !decoded.isEmpty {
                textHTML = decoded
            }
        }

        if let html = textHTML, !html.isEmpty {
            return DecodedBody(content: html, preview: stripHTML(html).trimmingCharacters(in: .whitespacesAndNewlines))
        }
        if let plain = textPlain, !plain.isEmpty {
            return DecodedBody(content: plain, preview: plain)
        }
        return nil
    }

    private static func extractBoundary(from raw: String) -> String? {
        let headerSection = splitHeadersAndBody(raw).headers
        let contentType = headerValue("content-type", in: headerSection)
        if let range = contentType.range(of: "boundary=", options: .caseInsensitive) {
            var value = String(contentType[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            if let semi = value.firstIndex(of: ";") { value = String(value[..<semi]) }
            value = value.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            if !value.isEmpty { return value }
        }

        // BODY[TEXT] can arrive without parent Content-Type header.
        // Infer the boundary from delimiter lines like: ------=_NextPart_...
        for line in raw.components(separatedBy: "\n") {
            let t = line.trimmingCharacters(in: .whitespaces)
            guard t.hasPrefix("--"), t.count > 4 else { continue }
            let candidate = t.hasSuffix("--") ? String(t.dropLast(2)) : t
            let boundary = String(candidate.dropFirst(2))
            if !boundary.isEmpty {
                return boundary
            }
        }
        return nil
    }

    private static func splitHeadersAndBody(_ raw: String) -> (headers: String, body: String) {
        if let r = raw.range(of: "\n\n") {
            return (String(raw[..<r.lowerBound]), String(raw[r.upperBound...]))
        }
        return ("", raw)
    }

    private static func headerValue(_ key: String, in headers: String) -> String {
        let normalized = headers
            .replacingOccurrences(of: "\n ", with: " ")
            .replacingOccurrences(of: "\n\t", with: " ")
        for line in normalized.components(separatedBy: "\n") {
            if line.lowercased().hasPrefix("\(key.lowercased()):") {
                return String(line.dropFirst(key.count + 1)).trimmingCharacters(in: .whitespaces)
            }
        }
        return ""
    }

    private static func decodeTransfer(_ body: String, encoding: String) -> String {
        if encoding.contains("base64") {
            let compact = body.replacingOccurrences(of: "\n", with: "")
            if let data = Data(base64Encoded: compact), let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) {
                return text
            }
        }
        if encoding.contains("quoted-printable") {
            let data = decodeQuotedPrintable(body)
            return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? body
        }
        return body
    }

    private static func decodeQuotedPrintable(_ input: String) -> Data {
        var bytes: [UInt8] = []
        var idx = input.startIndex
        while idx < input.endIndex {
            let ch = input[idx]
            if ch == "=" {
                let n1 = input.index(after: idx)
                if n1 < input.endIndex, input[n1] == "\n" {
                    idx = input.index(after: n1)
                    continue
                }
                if n1 < input.endIndex {
                    let n2 = input.index(after: n1)
                    if n2 < input.endIndex, let v = UInt8(String(input[n1...n2]), radix: 16) {
                        bytes.append(v)
                        idx = input.index(after: n2)
                        continue
                    }
                }
                bytes.append(61)
            } else {
                bytes.append(ch.asciiValue ?? 63)
            }
            idx = input.index(after: idx)
        }
        return Data(bytes)
    }

    private static func looksLikeHTML(_ text: String) -> Bool {
        let lower = text.lowercased()
        return lower.contains("<html") || lower.contains("<body") || lower.contains("<div") || lower.contains("<table")
    }

    private static func stripHTML(_ html: String) -> String {
        var text = html
        text = text.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: "&nbsp;", with: " ")
        text = text.replacingOccurrences(of: "&amp;", with: "&")
        text = text.replacingOccurrences(of: "&lt;", with: "<")
        text = text.replacingOccurrences(of: "&gt;", with: ">")
        text = text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return text
    }

    private static func makePreview(from body: String) -> String {
        let normalized = body
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard normalized.count > 160 else { return normalized }
        let end = normalized.index(normalized.startIndex, offsetBy: 160)
        return String(normalized[..<end]) + "…"
    }

    private static func splitAddresses(_ s: String) -> [String] {
        var parts: [String] = []
        var current = ""
        var depth = 0
        for ch in s {
            if ch == "<" { depth += 1 }
            else if ch == ">" { depth -= 1 }
            else if ch == "," && depth == 0 {
                parts.append(current.trimmingCharacters(in: .whitespaces))
                current = ""; continue
            }
            current.append(ch)
        }
        let last = current.trimmingCharacters(in: .whitespaces)
        if !last.isEmpty { parts.append(last) }
        return parts
    }

    private static func parseAddress(_ s: String) -> (name: String, address: String) {
        let t = s.trimmingCharacters(in: .whitespaces)
        if let open = t.lastIndex(of: "<"), let close = t.lastIndex(of: ">"), open < close {
            let addr = String(t[t.index(after: open)..<close]).trimmingCharacters(in: .whitespaces)
            var name = String(t[..<open])
                .trimmingCharacters(in: .whitespaces)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            name = decodeRFC2047(name)
            return (name, addr)
        }
        return ("", t)
    }

    private static func parseRFC2822Date(_ s: String) -> Date? {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        for fmt in ["EEE, d MMM yyyy HH:mm:ss Z", "d MMM yyyy HH:mm:ss Z",
                    "EEE, d MMM yyyy HH:mm:ss z", "d MMM yyyy HH:mm:ss z"] {
            df.dateFormat = fmt
            if let d = df.date(from: s) { return d }
        }
        return nil
    }

    // MARK: - RFC 2047 decoder (=?charset?B/Q?...?=)

    static func decodeRFC2047(_ input: String) -> String {
        var result = input
        let pattern = #"=\?[^?]+\?[BbQq]\?[^?]*\?="#
        while let range = result.range(of: pattern, options: .regularExpression) {
            let encoded = String(result[range])
            let inner = String(encoded.dropFirst(2).dropLast(2))
            let parts = inner.components(separatedBy: "?")
            guard parts.count >= 3 else { result.replaceSubrange(range, with: ""); continue }
            let charset  = parts[0].lowercased()
            let method   = parts[1].uppercased()
            let text     = parts[2]
            let enc: String.Encoding = charset.contains("utf") ? .utf8 : .isoLatin1
            var decoded  = text
            if method == "B" {
                let padded = text + String(repeating: "=", count: (4 - text.count % 4) % 4)
                if let data = Data(base64Encoded: padded),
                   let str = String(data: data, encoding: enc) ?? String(data: data, encoding: .utf8) {
                    decoded = str
                }
            } else if method == "Q" {
                var bytes = [UInt8]()
                var idx = text.startIndex
                while idx < text.endIndex {
                    let ch = text[idx]
                    if ch == "=" {
                        let n1 = text.index(after: idx)
                        if n1 < text.endIndex {
                            let n2 = text.index(after: n1)
                            if n2 < text.endIndex {
                                if let byte = UInt8(String(text[n1...n2]), radix: 16) {
                                    bytes.append(byte)
                                    idx = text.index(after: n2)
                                    continue
                                }
                            }
                        }
                        bytes.append(63)
                    } else if ch == "_" {
                        bytes.append(32)
                    } else {
                        bytes.append(ch.asciiValue ?? 63)
                    }
                    idx = text.index(after: idx)
                }
                decoded = String(bytes: bytes, encoding: enc) ?? String(bytes: bytes, encoding: .utf8) ?? text
            }
            result.replaceSubrange(range, with: decoded)
        }
        return result
    }
}
