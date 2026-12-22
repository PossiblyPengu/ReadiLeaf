import Foundation
#if canImport(Security)
import Security
#endif

/// One of Quest Log's two roles — which reader this phone is in the locked room.
enum BMQuestRole: String, CaseIterable, Identifiable, Hashable {
    case giver
    case adventurer

    var id: String { rawValue }

    var title: String {
        switch self {
        case .giver: return "The giver"
        case .adventurer: return "The adventurer"
        }
    }

    var other: BMQuestRole {
        switch self {
        case .giver: return .adventurer
        case .adventurer: return .giver
        }
    }
}

/// One stored message in Quest Log's locked room: the ciphertext and its IV, never the words.
struct BMQuestLogEntry: Decodable, Hashable, Identifiable {
    var id: String
    var role: String
    var ciphertext: String
    var iv: String
    var ts: Double

    init(id: String, role: String, ciphertext: String, iv: String, ts: Double) {
        self.id = id
        self.role = role
        self.ciphertext = ciphertext
        self.iv = iv
        self.ts = ts
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: BMKey.self)
        guard let id = c.string("id"), let ciphertext = c.string("ciphertext"),
              let iv = c.string("iv") else {
            throw DecodingError.dataCorrupted(.init(codingPath: c.codingPath,
                                                    debugDescription: "not a Quest Log message"))
        }
        self.id = id
        role = c.string("role") ?? ""
        self.ciphertext = ciphertext
        self.iv = iv
        ts = c.double("ts") ?? 0
    }
}

/// One stored reaction: one role's sealed emoji list for a message.
struct BMQuestLogReactionRow: Decodable, Hashable, Identifiable {
    var id: String
    var role: String
    var ciphertext: String
    var iv: String
    var ts: Double

    init(id: String, role: String, ciphertext: String, iv: String, ts: Double) {
        self.id = id
        self.role = role
        self.ciphertext = ciphertext
        self.iv = iv
        self.ts = ts
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: BMKey.self)
        guard let id = c.string("id"), let ciphertext = c.string("ciphertext"),
              let iv = c.string("iv") else {
            throw DecodingError.dataCorrupted(.init(codingPath: c.codingPath,
                                                    debugDescription: "not a Quest Log reaction"))
        }
        self.id = id
        role = c.string("role") ?? ""
        self.ciphertext = ciphertext
        self.iv = iv
        ts = c.double("ts") ?? 0
    }
}

/// A message in Quest Log's room after this phone opened it — or one this passphrase cannot open.
struct BMQuestLogMessage: Hashable, Identifiable {
    var id: String
    var role: String
    var text: String
    var ts: Double
    var failed: Bool

    init(id: String, role: String, text: String, ts: Double, failed: Bool = false) {
        self.id = id
        self.role = role
        self.text = text
        self.ts = ts
        self.failed = failed
    }
}

/// One role's reactions on a message, after this phone opened them.
struct BMQuestLogOpenedReaction: Hashable {
    var id: String
    var role: String
    var emojis: [String]
}

/// What Quest Log's heartbeat says about one role: when it was last here, typing and how far it has read.
struct BMQuestBeat: Decodable, Hashable {
    var lastActive: Double = 0
    var typing: Double = 0
    var lastRead: Double = 0
    var currentTab: String = ""
    var leftAt: Double = 0

    init(lastActive: Double = 0, typing: Double = 0, lastRead: Double = 0,
         currentTab: String = "", leftAt: Double = 0) {
        self.lastActive = lastActive
        self.typing = typing
        self.lastRead = lastRead
        self.currentTab = currentTab
        self.leftAt = leftAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: BMKey.self)
        lastActive = c.double("lastActive") ?? 0
        typing = c.double("typing") ?? 0
        lastRead = c.double("lastRead") ?? 0
        currentTab = c.string("currentTab") ?? ""
        leftAt = c.double("leftAt") ?? 0
    }
}

/// Quest Log's heartbeat: the server's `now`, and each role's beat.
struct BMQuestHeartbeat: Decodable, Hashable {
    var now: Double = 0
    var giver: BMQuestBeat?
    var adventurer: BMQuestBeat?

    init(now: Double = 0, giver: BMQuestBeat? = nil, adventurer: BMQuestBeat? = nil) {
        self.now = now
        self.giver = giver
        self.adventurer = adventurer
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: BMKey.self)
        now = c.double("now") ?? 0
        giver = c.one("giver", as: BMQuestBeat.self)
        adventurer = c.one("adventurer", as: BMQuestBeat.self)
    }

    func beat(_ role: BMQuestRole?) -> BMQuestBeat? {
        switch role {
        case .giver: return giver
        case .adventurer: return adventurer
        case nil: return nil
        }
    }
}

/// Quest Log's locked room, pure rules: what its messages, reactions, receipts and typing mean. The crypto and
/// the bridge to Quest Log live beside it (`BMQuestLogCrypto.swift`, `BMQuestLogRoom.swift`).
enum BMQuestLogChat {
    /// The longest message Quest Log's room takes, in characters.
    static let maxPlaintext = 2_000

    /// How long after its last word someone counts as typing: Quest Log's own window.
    static let typingWindowMs = 6_000.0

    /// How often, while you type, Quest Log is told so: inside the window, so it does not lapse.
    static let typingEveryMs = 3.0

    /// The messages in an answer, a row this build cannot read left out.
    static func entries(from data: Data) -> [BMQuestLogEntry] {
        let rows = (try? JSONDecoder().decode([BMLossy<BMQuestLogEntry>].self, from: data)) ?? []
        return rows.compactMap(\.value)
    }

    /// The reaction rows in an answer, a row this build cannot read left out.
    static func reactions(from data: Data) -> [BMQuestLogReactionRow] {
        let rows = (try? JSONDecoder().decode([BMLossy<BMQuestLogReactionRow>].self, from: data)) ?? []
        return rows.compactMap(\.value)
    }

    /// A message as the thread draws it: yours or theirs, with its reactions, and only yours to delete.
    static func lines(_ messages: [BMQuestLogMessage], myRole: BMQuestRole?, meName: String,
                      partnerName: String, reactions: [String: [String: [String]]]) -> [BMChatLine] {
        let mine = myRole?.rawValue ?? ""
        return messages.map { message in
            let isMine = message.role == mine
            return BMChatLine(id: message.id, from: message.role,
                              name: isMine ? meName : partnerName, text: message.text, at: message.ts,
                              mine: isMine, failed: message.failed, canDelete: isMine,
                              reactions: BMChat.reactions(reactions[message.id], mine: mine))
        }
    }

    /// A message's words: Quest Log wraps some as `{"text": …}`, and a plain string is taken as it comes.
    static func unpacked(_ plaintext: String) -> String {
        guard let data = plaintext.data(using: .utf8),
              let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return plaintext
        }
        return (parsed["text"] as? String) ?? ""
    }

    /// One opened reaction row: the emoji it names that this room offers (`BMChat.reactionEmoji`), none twice.
    static func openedReaction(id: String, role: String, plaintext: String?) -> BMQuestLogOpenedReaction? {
        guard let plaintext, let data = plaintext.data(using: .utf8),
              let parsed = try? JSONSerialization.jsonObject(with: data) as? [Any] else { return nil }
        var emojis: [String] = []
        for value in parsed {
            guard let emoji = value as? String, BMChat.reactionEmoji.contains(emoji),
                  !emojis.contains(emoji) else { continue }
            emojis.append(emoji)
        }
        return BMQuestLogOpenedReaction(id: id, role: role, emojis: emojis)
    }

    /// The opened rows as `{ messageId: { emoji: [roles] } }`, one role once for each emoji.
    static func reactionMap(_ rows: [BMQuestLogOpenedReaction]) -> [String: [String: [String]]] {
        var map: [String: [String: [String]]] = [:]
        for row in rows {
            for emoji in row.emojis {
                var onMessage = map[row.id] ?? [:]
                var roles = onMessage[emoji] ?? []
                if !roles.contains(row.role) { roles.append(row.role) }
                onMessage[emoji] = roles
                map[row.id] = onMessage
            }
        }
        return map
    }

    /// The emoji `role` has on a message, in the room's own order.
    static func myEmojis(_ map: [String: [String: [String]]], messageID: String,
                         role: String) -> [String] {
        let onMessage = map[messageID] ?? [:]
        return BMChat.reactionEmoji.filter { (onMessage[$0] ?? []).contains(role) }
    }

    /// The emoji `role` has on a message after tapping `emoji`: on if it was off, off if it was on.
    static func toggledEmojis(_ map: [String: [String: [String]]], messageID: String, emoji: String,
                              role: String) -> [String] {
        var mine = myEmojis(map, messageID: messageID, role: role)
        if mine.contains(emoji) {
            mine.removeAll { $0 == emoji }
        } else {
            mine.append(emoji)
        }
        return BMChat.reactionEmoji.filter(mine.contains)
    }

    /// The map with `role`'s emoji on a message replaced by `emojis` (none takes them all off); the map it
    /// came from is left as it was.
    static func withEmojis(_ map: [String: [String: [String]]], messageID: String, role: String,
                           emojis: [String]) -> [String: [String: [String]]] {
        var next = map
        var onMessage = next[messageID] ?? [:]
        for emoji in Array(onMessage.keys) {
            var roles = (onMessage[emoji] ?? []).filter { $0 != role }
            if roles.isEmpty { onMessage.removeValue(forKey: emoji) } else { onMessage[emoji] = roles }
        }
        for emoji in emojis where BMChat.reactionEmoji.contains(emoji) {
            var roles = onMessage[emoji] ?? []
            if !roles.contains(role) { roles.append(role) }
            onMessage[emoji] = roles
        }
        if onMessage.isEmpty { next.removeValue(forKey: messageID) } else { next[messageID] = onMessage }
        return next
    }

    /// How the reaction rows are told apart from the last look: an id, a role and when each was written.
    static func reactionSignature(_ rows: [BMQuestLogReactionRow]) -> String {
        rows.map { "\($0.id):\($0.role):\($0.ts)" }.joined(separator: "|")
    }

    /// Whether the other reader has read up to the last thing you said.
    static func seen(lastMineTs: Double, theirRead: Double) -> Bool {
        theirRead > 0 && lastMineTs <= theirRead
    }

    /// Whether the other role counts as typing, by Quest Log's clock.
    static func typing(_ beat: BMQuestBeat?, now: Double) -> Bool {
        guard let beat, beat.typing > 0, now > 0 else { return false }
        return now - beat.typing < typingWindowMs
    }

    /// A message id Quest Log accepts (6–40 of letters, digits, `_`, `-`), unique enough to dedupe a resend.
    static func newMessageID(now: Date = Date()) -> String {
        let stamp = String(Int(now.timeIntervalSince1970 * 1000), radix: 36)
        let alphabet = Array("abcdefghijklmnopqrstuvwxyz0123456789")
        let tail = String((0..<6).map { _ in alphabet.randomElement() ?? "a" })
        return "m\(stamp)\(tail)"
    }
}

/// Quest Log's passphrase and a role chosen when BookMaster could not say one: this device only, in the Keychain,
/// until the room is locked or the reader signs out. (The check build has no Keychain: the memory stands in.)
enum BMQuestLogVault {
    #if canImport(Security)
    private static let service = "io.github.possiblypengu.vivarium.personal.questlog"

    static func passphrase() -> String? { read("passphrase") }
    static func setPassphrase(_ value: String?) { write("passphrase", value) }
    static func role() -> BMQuestRole? { read("role").flatMap(BMQuestRole.init(rawValue:)) }
    static func setRole(_ role: BMQuestRole?) { write("role", role?.rawValue) }

    /// Forget both: the room is locked, or the reader signed out.
    static func clear() {
        setPassphrase(nil)
        setRole(nil)
    }

    private static func read(_ account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func write(_ account: String, _ value: String?) {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(base as CFDictionary)
        guard let value, !value.isEmpty, let data = value.data(using: .utf8) else { return }
        var add = base
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }
    #else
    static func passphrase() -> String? { nil }
    static func setPassphrase(_ value: String?) {}
    static func role() -> BMQuestRole? { nil }
    static func setRole(_ role: BMQuestRole?) {}
    static func clear() {}
    #endif
}
