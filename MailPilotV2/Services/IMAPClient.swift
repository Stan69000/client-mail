import Foundation
import Network

// MARK: - Errors

enum IMAPError: LocalizedError {
    case connectionFailed(String)
    case authFailed(String)
    case commandFailed(String)
    case notConnected

    var errorDescription: String? {
        switch self {
        case .connectionFailed(let m): return "Connexion impossible : \(m)"
        case .authFailed(_):           return "Identifiants incorrects. Gmail, iCloud et Yahoo exigent un mot de passe d'application (pas votre mot de passe habituel). Suivez l'aide affichée sous le champ."
        case .commandFailed(let m):    return "Erreur IMAP : \(m)"
        case .notConnected:            return "Non connecté au serveur"
        }
    }
}

// MARK: - Raw message from IMAP server

struct IMAPRawMessage {
    let uid: Int
    let flags: [String]
    let internalDate: Date?
    let headers: String
}

// MARK: - IMAP Client (actor for safe async access)

actor IMAPClient {
    private var connection: NWConnection?
    private var buffer = Data()
    private var tagN = 0

    // MARK: Connect

    func connect(host: String, port: UInt16 = 993) async throws {
        let conn = NWConnection(
            host: NWEndpoint.Host(host),
            port: NWEndpoint.Port(integerLiteral: port),
            using: NWParameters.tls
        )
        connection = conn

        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            var done = false
            conn.stateUpdateHandler = { state in
                guard !done else { return }
                switch state {
                case .ready:
                    done = true
                    c.resume()
                case .failed(let e):
                    done = true
                    c.resume(throwing: IMAPError.connectionFailed(e.localizedDescription))
                case .cancelled:
                    if !done { done = true; c.resume(throwing: IMAPError.connectionFailed("Annulé")) }
                default:
                    break
                }
            }
            conn.start(queue: .global(qos: .userInitiated))
        }

        _ = try await readLine() // discard server greeting
    }

    // MARK: Login

    func login(user: String, password: String) async throws {
        _ = try await sendCommand("LOGIN \(user.imapQuoted()) \(password.imapQuoted())")
    }

    // MARK: Select INBOX

    @discardableResult
    func selectInbox() async throws -> Int {
        let lines = try await sendCommand("SELECT INBOX")
        for line in lines where line.hasPrefix("* ") && line.hasSuffix(" EXISTS") {
            if let n = line.split(separator: " ").dropFirst().first.flatMap({ Int($0) }) {
                return n
            }
        }
        return 0
    }

    // MARK: Search UIDs since a date

    func searchUIDs(since date: Date) async throws -> [Int] {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "d-MMM-yyyy"
        let lines = try await sendCommand("UID SEARCH SINCE \(df.string(from: date))")
        for line in lines where line.hasPrefix("* SEARCH") {
            return line.dropFirst("* SEARCH".count)
                .split(separator: " ")
                .compactMap { Int($0) }
        }
        return []
    }

    // MARK: Fetch headers for given UIDs

    func fetchHeaders(uids: [Int]) async throws -> [IMAPRawMessage] {
        guard !uids.isEmpty else { return [] }
        let set = uids.map(String.init).joined(separator: ",")
        let lines = try await sendCommand("UID FETCH \(set) (UID FLAGS INTERNALDATE RFC822.HEADER)")
        return parseFetchLines(lines)
    }

    // MARK: Fetch body text for one UID

    func fetchBodyText(uid: Int) async throws -> String {
        let lines = try await sendCommand("UID FETCH \(uid) (UID BODY[TEXT])")
        var i = 0
        while i < lines.count {
            let line = lines[i]
            if line.hasPrefix("* "), line.contains(" FETCH "), literalSize(in: line) != nil, i + 1 < lines.count {
                return lines[i + 1]
            }
            i += 1
        }
        return ""
    }

    // MARK: Fetch full raw RFC822 source for one UID

    func fetchRawSource(uid: Int) async throws -> String {
        let lines = try await sendCommand("UID FETCH \(uid) (UID RFC822)")
        var i = 0
        while i < lines.count {
            let line = lines[i]
            if line.hasPrefix("* "), line.contains(" FETCH "), literalSize(in: line) != nil, i + 1 < lines.count {
                return lines[i + 1]
            }
            i += 1
        }
        return ""
    }

    // MARK: Logout

    func logout() async {
        _ = try? await sendCommand("LOGOUT")
        connection?.cancel()
        connection = nil
    }

    // MARK: - Protocol layer

    private func sendCommand(_ cmd: String) async throws -> [String] {
        guard let conn = connection else { throw IMAPError.notConnected }
        tagN += 1
        let tag = String(format: "MP%04d", tagN)

        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            conn.send(content: Data("\(tag) \(cmd)\r\n".utf8),
                      completion: .contentProcessed { e in
                if let e { c.resume(throwing: e) } else { c.resume() }
            })
        }

        var lines: [String] = []
        while true {
            let line = try await readLine()
            if let sz = literalSize(in: line) {
                lines.append(line)
                let blob = try await readBytes(sz)
                lines.append(String(data: blob, encoding: .utf8)
                    ?? String(data: blob, encoding: .isoLatin1) ?? "")
                continue
            }
            lines.append(line)
            if line.hasPrefix("\(tag) OK") { break }
            if line.hasPrefix("\(tag) NO") || line.hasPrefix("\(tag) BAD") {
                let msg = line.components(separatedBy: " ").dropFirst(2).joined(separator: " ")
                throw cmd.hasPrefix("LOGIN") ? IMAPError.authFailed(msg) : IMAPError.commandFailed(msg)
            }
        }
        return lines
    }

    private func readLine() async throws -> String {
        let crlf = Data([13, 10])
        while true {
            if let range = buffer.range(of: crlf) {
                let line = Data(buffer[buffer.startIndex..<range.lowerBound])
                buffer = Data(buffer[range.upperBound...])
                return String(data: line, encoding: .utf8) ?? ""
            }
            try await pull()
        }
    }

    private func readBytes(_ n: Int) async throws -> Data {
        while buffer.count < n { try await pull() }
        let d = Data(buffer.prefix(n))
        buffer = Data(buffer.dropFirst(n))
        return d
    }

    private func pull() async throws {
        guard let conn = connection else { throw IMAPError.notConnected }
        let chunk = try await withCheckedThrowingContinuation { (c: CheckedContinuation<Data, Error>) in
            conn.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, complete, error in
                if let e = error { c.resume(throwing: e) }
                else if let d = data, !d.isEmpty { c.resume(returning: d) }
                else if complete { c.resume(throwing: IMAPError.connectionFailed("Connexion fermée")) }
                else { c.resume(returning: Data()) }
            }
        }
        buffer.append(chunk)
    }

    private func literalSize(in line: String) -> Int? {
        guard line.hasSuffix("}") else { return nil }
        guard let a = line.lastIndex(of: "{"),
              let b = line.lastIndex(of: "}"), a < b else { return nil }
        var s = String(line[line.index(after: a)..<b])
        s = s.replacingOccurrences(of: "+", with: "")
        return Int(s)
    }

    // MARK: - FETCH response parser

    private func parseFetchLines(_ lines: [String]) -> [IMAPRawMessage] {
        var result: [IMAPRawMessage] = []
        var i = 0
        while i < lines.count {
            let line = lines[i]
            guard line.hasPrefix("* "), line.contains(" FETCH ") else { i += 1; continue }

            let uid   = extractUID(from: line) ?? 0
            let flags = extractFlags(from: line)
            let date  = extractInternalDate(from: line)

            var headers = ""
            if literalSize(in: line) != nil, i + 1 < lines.count {
                headers = lines[i + 1]
                i += 2
            } else {
                i += 1
            }

            if uid > 0 {
                result.append(IMAPRawMessage(uid: uid, flags: flags, internalDate: date, headers: headers))
            }
        }
        return result
    }

    private func extractUID(from s: String) -> Int? {
        guard let r = s.range(of: "UID ") else { return nil }
        let rest = s[r.upperBound...]
        return rest.split(separator: " ").first.flatMap { Int($0) }
    }

    private func extractFlags(from s: String) -> [String] {
        guard let a = s.range(of: "FLAGS ("),
              let b = s.range(of: ")", range: a.upperBound..<s.endIndex) else { return [] }
        return String(s[a.upperBound..<b.lowerBound]).split(separator: " ").map(String.init)
    }

    private func extractInternalDate(from s: String) -> Date? {
        let marker = "INTERNALDATE \""
        guard let a = s.range(of: marker) else { return nil }
        let rest = s[a.upperBound...]
        guard let b = rest.firstIndex(of: "\"") else { return nil }
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "d-MMM-yyyy HH:mm:ss Z"
        return df.date(from: String(rest[rest.startIndex..<b]))
    }
}

// MARK: - String helper

private extension String {
    func imapQuoted() -> String {
        let escaped = self
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }
}
