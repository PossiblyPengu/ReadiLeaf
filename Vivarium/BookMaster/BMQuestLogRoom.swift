import Foundation
import Observation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// What Quest Log's API says when it refuses: the passphrase, too many wrong tries, a role another device holds,
/// a message that is gone, or no answer at all.
enum BMQuestLogClientError: LocalizedError {
    case unauthorized
    case tooMany
    case slowDown
    case roleTaken
    case notFound
    case server(Int)
    case offline

    var errorDescription: String? {
        switch self {
        case .unauthorized: return "That is not the Quest Log passphrase."
        case .tooMany: return "Too many wrong passphrases. Try again in a little while."
        case .slowDown: return "Slow down a little — too many messages at once."
        case .roleTaken: return "Quest Log says that role belongs to another device."
        case .notFound: return "That message is no longer there."
        case let .server(code): return "Quest Log did not answer (\(code))."
        case .offline: return "Could not reach Quest Log. Try again in a moment."
        }
    }
}

/// Quest Log's own API, reached on BookMaster's address (its forward to Quest Log) with the sign-in token the
/// passphrase makes — never the passphrase itself.
struct BMQuestLogClient {
    static let base = URL(string: "https://vivarium-personal.pages.dev/quest-log/api")!

    var session: URLSession = .shared

    func chat(token: String) async throws -> [BMQuestLogEntry] {
        BMQuestLogChat.entries(from: try await send("GET", "chat", token: token))
    }

    func sendMessage(token: String, id: String, ciphertext: String, iv: String,
                     role: BMQuestRole) async throws {
        let body = try JSONSerialization.data(withJSONObject: [
            "id": id, "ciphertext": ciphertext, "iv": iv, "role": role.rawValue,
        ])
        _ = try await send("POST", "chat", token: token, body: body)
    }

    func deleteMessage(token: String, id: String) async throws {
        _ = try await send("DELETE", "chat", token: token, query: [URLQueryItem(name: "id", value: id)])
    }

    func heartbeats(token: String) async throws -> BMQuestHeartbeat {
        let data = try await send("GET", "heartbeat", token: token)
        return try JSONDecoder().decode(BMQuestHeartbeat.self, from: data)
    }

    func heartbeat(token: String, role: BMQuestRole, typing: Bool? = nil,
                   lastRead: Double? = nil) async throws {
        var fields: [String: Any] = ["role": role.rawValue, "elsewhere": true]
        if let typing { fields["typing"] = typing ? true : 0 }
        if let lastRead, lastRead > 0 { fields["lastRead"] = lastRead }
        let body = try JSONSerialization.data(withJSONObject: fields)
        _ = try await send("POST", "heartbeat", token: token, body: body)
    }

    func reactions(token: String) async throws -> [BMQuestLogReactionRow] {
        BMQuestLogChat.reactions(from: try await send("GET", "reactions", token: token))
    }

    func saveReaction(token: String, id: String, role: BMQuestRole, ciphertext: String,
                      iv: String) async throws {
        let body = try JSONSerialization.data(withJSONObject: [
            "id": id, "role": role.rawValue, "ciphertext": ciphertext, "iv": iv,
        ])
        _ = try await send("PUT", "reactions", token: token, body: body)
    }

    func clearReaction(token: String, id: String, role: BMQuestRole) async throws {
        _ = try await send("DELETE", "reactions", token: token, query: [
            URLQueryItem(name: "id", value: id), URLQueryItem(name: "role", value: role.rawValue),
        ])
    }

    private func send(_ method: String, _ path: String, token: String, query: [URLQueryItem] = [],
                      body: Data? = nil) async throws -> Data {
        var parts = URLComponents(url: Self.base.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { parts.queryItems = query }
        var request = URLRequest(url: parts.url!)
        request.httpMethod = method
        request.timeoutInterval = 20
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let data: Data
        let code: Int
        do {
            let (answer, response) = try await session.data(for: request)
            data = answer
            code = (response as? HTTPURLResponse)?.statusCode ?? 0
        } catch {
            throw BMQuestLogClientError.offline
        }
        switch code {
        case 200..<300: return data
        case 401: throw BMQuestLogClientError.unauthorized
        case 403: throw BMQuestLogClientError.roleTaken
        case 404: throw BMQuestLogClientError.notFound
        case 429:
            // the same answer for too many wrong passphrases and for sending too fast; Quest Log's own words say which
            let message = String(data: data, encoding: .utf8) ?? ""
            if message.localizedCaseInsensitiveContains("Too many wrong") {
                throw BMQuestLogClientError.tooMany
            }
            throw BMQuestLogClientError.slowDown
        default: throw BMQuestLogClientError.server(code)
        }
    }
}

/// Quest Log's locked room in the chat: its passphrase, the key it makes, and the room's messages, reactions,
/// heartbeats and typing. The passphrase lives in the Keychain until the room is locked or the reader signs out;
/// everything said in the room is opened on this phone, and BookMaster holds none of it.
@Observable
@MainActor
final class BMQuestLogRoomModel {
    enum Stage: Equatable {
        case locked
        case role
        case open
    }

    private(set) var stage: Stage = .locked
    /// What the passphrase step says when the room did not open.
    private(set) var gateError: String?
    /// What a reaction or a deletion that did not land says.
    private(set) var actionError: String?
    /// A remembered passphrase is being tried (the room opens on its own if it still fits).
    private(set) var openingRemembered = false
    /// The passphrase step is checking one right now.
    private(set) var working = false
    /// A message is on its way to Quest Log.
    private(set) var sending = false
    /// The room's messages, oldest first, as this phone opened them.
    private(set) var messages: [BMQuestLogMessage] = []
    /// `{ messageId: { emoji: [roles] } }`, as this phone opened them.
    private(set) var reactions: [String: [String: [String]]] = [:]
    /// When the other role last read the room, by Quest Log's clock.
    private(set) var otherRead: Double = 0
    /// Whether the other role counts as typing right now.
    private(set) var otherTyping = false
    /// Bumped when you send: the thread goes back to the bottom.
    private(set) var sent = 0
    /// Which role this reader plays in Quest Log's room.
    private(set) var role: BMQuestRole?
    /// This reader's name in the room, as BookMaster or the chat gave it.
    private(set) var readerName: String?
    /// The other reader's name in the room, as BookMaster or the chat gave it.
    private(set) var partnerTitle: String?

    var isOpen: Bool { stage == .open }

    /// The room's rows as the thread draws them: its messages opened here, with this reader's role.
    func rows(calendar: Calendar = .current) -> [BMChatRow] {
        BMChat.rows(BMQuestLogChat.lines(messages, myRole: role, meName: readerName ?? "You",
                                          partnerName: partnerTitle ?? "Them", reactions: reactions),
                    calendar: calendar)
    }

    /// "Seen" or "Sent" for the last thing this reader said, by Quest Log's beat of the other role.
    var receipt: BMChatReceipt? {
        guard let role else { return nil }
        let mine = role.rawValue
        guard let last = messages.last(where: { $0.role == mine }) else { return nil }
        return BMChatReceipt(messageID: last.id,
                             seen: BMQuestLogChat.seen(lastMineTs: last.ts, theirRead: otherRead))
    }

    @ObservationIgnored private var token: String?
    @ObservationIgnored private var key: Data?
    @ObservationIgnored private var cache: [String: BMQuestLogMessage] = [:]
    @ObservationIgnored private var reactionSignature = ""
    @ObservationIgnored private var lastReportedRead: Double = 0
    @ObservationIgnored private var lastTypedAt = Date.distantPast
    @ObservationIgnored private var knownRoleName: String?
    @ObservationIgnored private var askedBookMaster = false
    @ObservationIgnored private var client = BMQuestLogClient()
    @ObservationIgnored private var outbox: [String: OutboxEntry] = [:]

    /// A message this phone sent, kept briefly so one the room's answer lacks after a near-simultaneous write
    /// is posted again, as Quest Log's page does.
    private struct OutboxEntry {
        var ciphertext: String
        var iv: String
        var role: BMQuestRole
        var firstSentAt: Date
        var lastSentAt: Date
        var attempts: Int
    }

    /// About Quest Log's propagation window, plus margin: how long a missing sent message is posted again.
    private nonisolated static let resendWindow: TimeInterval = 90
    private nonisolated static let resendGap: TimeInterval = 5
    private nonisolated static let resendMax = 4

    /// The room is shown (or came back to front): try a remembered passphrase, or wait at the passphrase step.
    func start(knownRole: String?, meName: String?, partnerName: String?) async {
        self.knownRoleName = knownRole
        if let meName, let name = Self.trimmed(meName) { readerName = name }
        if let partnerName, let name = Self.trimmed(partnerName) { partnerTitle = name }
        if stage == .open { return }
        if role == nil, let known = knownRole.flatMap(BMQuestRole.init(rawValue:)) { role = known }
        if stage == .role {
            if role != nil { stage = .open }
            return
        }
        guard stage == .locked, !working, !openingRemembered else { return }
        guard let remembered = BMQuestLogVault.passphrase() else { return }
        openingRemembered = true
        await unlock(remembered, remembered: true)
        openingRemembered = false
    }

    /// The passphrase given at the step: the same one Quest Log's page takes. A wrong one is said under the step;
    /// a right one is kept in the Keychain until the room is locked or the reader signs out.
    func unlock(_ passphrase: String) async {
        await unlock(passphrase, remembered: false)
    }

    private func unlock(_ passphrase: String, remembered: Bool) async {
        guard stage != .open, !working else { return }
        if passphrase.isEmpty {
            gateError = "Enter Quest Log’s passphrase."
            return
        }
        working = true
        gateError = nil
        defer { working = false }
        let token = BMQuestLogCrypto.authToken(passphrase)
        let key = BMQuestLogCrypto.chatKey(passphrase)
        do {
            _ = try await client.chat(token: token)
        } catch let error as BMQuestLogClientError {
            if case .unauthorized = error { BMQuestLogVault.clear() }
            gateError = error.errorDescription
            stage = .locked
            return
        } catch {
            gateError = BMQuestLogClientError.offline.errorDescription
            stage = .locked
            return
        }
        BMQuestLogVault.setPassphrase(passphrase)
        self.token = token
        self.key = key
        cache.removeAll()
        outbox.removeAll()
        reactionSignature = ""
        lastReportedRead = 0
        askedBookMaster = false
        if role == nil {
            if let known = knownRoleName.flatMap(BMQuestRole.init(rawValue:)) { role = known }
            else if let stored = BMQuestLogVault.role() { role = stored }
        }
        if role == nil || readerName == nil || partnerTitle == nil { await resolveReader() }
        stage = role == nil ? .role : .open
        if !remembered { gateError = nil }
    }

    /// What BookMaster knows of this reader in Quest Log's room: which role they play (its chat answer names it)
    /// and the two names the room shows. When it says none of that, a role picked here is remembered with the
    /// passphrase, and the names stay as they are.
    private func resolveReader() async {
        guard !askedBookMaster else { return }
        askedBookMaster = true
        guard let fresh = try? await BookMaster.shared.fetchChat(limit: 1) else { return }
        if readerName == nil, let name = Self.trimmed(fresh.me.displayName) { readerName = name }
        if partnerTitle == nil, let partner = fresh.partner?.displayName, let name = Self.trimmed(partner) {
            partnerTitle = name
        }
        if role == nil, let name = fresh.questLogRole, let parsed = BMQuestRole(rawValue: name) {
            role = parsed
        }
    }

    private static func trimmed(_ text: String) -> String? {
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }

    /// A role chosen when BookMaster could not say one.
    func choose(_ role: BMQuestRole) {
        guard stage == .role else { return }
        self.role = role
        BMQuestLogVault.setRole(role)
        gateError = nil
        stage = .open
    }

    /// Lock the room and forget the passphrase: the chat's header asks for it again next time.
    func lock() {
        token = nil
        key = nil
        role = nil
        stage = .locked
        gateError = nil
        actionError = nil
        openingRemembered = false
        working = false
        sending = false
        messages = []
        reactions = [:]
        otherRead = 0
        otherTyping = false
        sent = 0
        cache.removeAll()
        outbox.removeAll()
        reactionSignature = ""
        lastReportedRead = 0
        lastTypedAt = .distantPast
        askedBookMaster = false
        BMQuestLogVault.clear()
    }

    /// One look at the room: the messages, reactions and the other reader's beat. While the room is in front,
    /// reading it is reported to Quest Log, so the other reader's "Seen" lights.
    func refresh() async {
        guard stage == .open, let token, let key, let role else { return }
        do {
            let entries = try await client.chat(token: token)
            applyMessages(entries, key: key)
            reconcileOutbox(entries, token: token)
            if let beats = try? await client.heartbeats(token: token) { applyHeartbeat(beats) }
            if let rows = try? await client.reactions(token: token) { applyReactions(rows, key: key) }
            let newest = messages.map(\.ts).max() ?? 0
            if newest > lastReportedRead {
                do {
                    try await client.heartbeat(token: token, role: role, lastRead: newest)
                    lastReportedRead = newest
                } catch {
                    // tried again with the next look
                }
            }
        } catch let error as BMQuestLogClientError {
            if case .unauthorized = error { lockWithError(error.errorDescription) }
        } catch {
            // a look that failed leaves what is here as it was
        }
    }

    private func lockWithError(_ message: String?) {
        lock()
        gateError = message
    }

    private func applyMessages(_ entries: [BMQuestLogEntry], key: Data) {
        var out: [BMQuestLogMessage] = []
        var seen = Set<String>()
        for entry in entries {
            if seen.contains(entry.id) { continue }
            seen.insert(entry.id)
            if let cached = cache[entry.id] { out.append(cached); continue }
            let plain = BMQuestLogCrypto.decrypt(entry.ciphertext, iv: entry.iv, key: key)
            let message: BMQuestLogMessage
            if let plain {
                message = BMQuestLogMessage(id: entry.id, role: entry.role,
                                            text: BMQuestLogChat.unpacked(plain), ts: entry.ts)
                cache[entry.id] = message
            } else {
                message = BMQuestLogMessage(id: entry.id, role: entry.role, text: "🔒", ts: entry.ts,
                                            failed: true)
            }
            out.append(message)
        }
        if cache.count > entries.count + 50 {
            for id in Array(cache.keys) where !seen.contains(id) { cache.removeValue(forKey: id) }
        }
        messages = out
    }

    private func applyHeartbeat(_ beats: BMQuestHeartbeat) {
        guard let role else { return }
        let other = beats.beat(role.other)
        otherRead = other?.lastRead ?? 0
        otherTyping = BMQuestLogChat.typing(other, now: beats.now)
    }

    private func applyReactions(_ rows: [BMQuestLogReactionRow], key: Data) {
        let signature = BMQuestLogChat.reactionSignature(rows)
        if signature == reactionSignature { return }
        var opened: [BMQuestLogOpenedReaction] = []
        for row in rows {
            let plain = BMQuestLogCrypto.decrypt(row.ciphertext, iv: row.iv, key: key)
            if let reaction = BMQuestLogChat.openedReaction(id: row.id, role: row.role, plaintext: plain) {
                opened.append(reaction)
            }
        }
        reactions = BMQuestLogChat.reactionMap(opened)
        reactionSignature = signature
    }

    // MARK: Sending and its company

    /// A private word, sealed on this phone before it leaves it.
    func send(_ text: String) async throws {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        guard stage == .open, let role, let token, let key else { throw BMQuestLogClientError.offline }
        guard !sending else { return }
        sending = true
        defer { sending = false }
        actionError = nil
        let id = BMQuestLogChat.newMessageID()
        let sealed = try BMQuestLogCrypto.encrypt(body, key: key)
        try await client.sendMessage(token: token, id: id, ciphertext: sealed.ciphertext, iv: sealed.iv,
                                     role: role)
        let delivered = Date()
        outbox[id] = OutboxEntry(ciphertext: sealed.ciphertext, iv: sealed.iv, role: role,
                                  firstSentAt: delivered, lastSentAt: delivered, attempts: 1)
        await stopTyping()
        lastTypedAt = .distantPast
        sent += 1
        do {
            let entries = try await client.chat(token: token)
            applyMessages(entries, key: key)
            reconcileOutbox(entries, token: token)
        } catch {
            // it is stored; the next look brings it, and the local copy shows it now
            let at = Date().timeIntervalSince1970 * 1000
            messages.append(BMQuestLogMessage(id: id, role: role.rawValue, text: body, ts: at))
        }
    }

    /// Quest Log's chat is one value written by read-modify-write, so a message sent at nearly the same moment
    /// as the other reader's can be overwritten. A recent message the answer lacks is posted again, as Quest Log's
    /// page does (and with its trade-off: one the other reader deletes within the window comes back).
    private func reconcileOutbox(_ entries: [BMQuestLogEntry], token: String) {
        guard !outbox.isEmpty else { return }
        if entries.isEmpty {
            outbox.removeAll()
            return
        }
        let ids = Set(entries.map(\.id))
        let now = Date()
        for (id, entry) in Array(outbox) {
            if ids.contains(id) || now.timeIntervalSince(entry.firstSentAt) > Self.resendWindow {
                outbox.removeValue(forKey: id)
            } else if now.timeIntervalSince(entry.lastSentAt) >= Self.resendGap,
                      entry.attempts < Self.resendMax {
                var next = entry
                next.lastSentAt = now
                next.attempts += 1
                outbox[id] = next
                let client = self.client
                Task {
                    try? await client.sendMessage(token: token, id: id, ciphertext: entry.ciphertext,
                                                  iv: entry.iv, role: entry.role)
                }
            }
        }
    }

    /// Words going into the box are said to Quest Log every few seconds while they come, not on every key.
    func noteTyping() {
        guard stage == .open, let role, let token else { return }
        let now = Date()
        guard now.timeIntervalSince(lastTypedAt) >= BMQuestLogChat.typingEveryMs else { return }
        lastTypedAt = now
        Task { @MainActor in
            try? await client.heartbeat(token: token, role: role, typing: true)
        }
    }

    func stopTyping() async {
        lastTypedAt = .distantPast
        guard stage == .open, let role, let token else { return }
        try? await client.heartbeat(token: token, role: role, typing: false)
    }

    /// A reaction on a message, sealed on this phone; shown at once and put back if Quest Log did not take it.
    func react(_ messageID: String, _ emoji: String, on: Bool) async {
        guard stage == .open, let role, let token, let key else { return }
        actionError = nil
        let before = reactions
        var mine = BMQuestLogChat.myEmojis(reactions, messageID: messageID, role: role.rawValue)
        if on {
            if !mine.contains(emoji) { mine.append(emoji) }
        } else {
            mine.removeAll { $0 == emoji }
        }
        let emojis = BMChat.reactionEmoji.filter(mine.contains)
        reactions = BMQuestLogChat.withEmojis(reactions, messageID: messageID, role: role.rawValue,
                                              emojis: emojis)
        do {
            if emojis.isEmpty {
                try await client.clearReaction(token: token, id: messageID, role: role)
            } else {
                let data = try JSONSerialization.data(withJSONObject: emojis)
                let plaintext = String(data: data, encoding: .utf8) ?? "[]"
                let sealed = try BMQuestLogCrypto.encrypt(plaintext, key: key)
                try await client.saveReaction(token: token, id: messageID, role: role,
                                              ciphertext: sealed.ciphertext, iv: sealed.iv)
            }
            reactionSignature = ""
            if let rows = try? await client.reactions(token: token) { applyReactions(rows, key: key) }
        } catch let error as BMQuestLogClientError {
            reactions = before
            actionError = error.errorDescription
        } catch {
            reactions = before
            actionError = "That reaction did not save. Try again."
        }
    }

    /// Take back one of your own messages — for both of you.
    func delete(_ messageID: String) async {
        guard stage == .open, let token else { return }
        actionError = nil
        do {
            try await client.deleteMessage(token: token, id: messageID)
            messages.removeAll { $0.id == messageID }
            cache.removeValue(forKey: messageID)
            outbox.removeValue(forKey: messageID)
            reactions.removeValue(forKey: messageID)
        } catch let error as BMQuestLogClientError {
            actionError = error.errorDescription
        } catch {
            actionError = "That message could not be deleted. Try again in a moment."
        }
    }

    /// "Scroll to the newest" after a send: the view reads `sent`.
    func noteSent() { sent += 1 }
}
