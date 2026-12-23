import Foundation

// The chat's pure half: what the suite's feed says about a message waiting, and the room's messages,
// reactions and layout. `BMChatScreen` draws the shared room, `BMQuestLogRoomView` draws Quest Log's locked
// one, and the bridge's chat routes read and write the shared room.

/// The shared room's messages, as `/vivarium/chat` answers them.
struct BMChatMessage: Decodable, Hashable, Identifiable {
    var id: Int
    var userId: String
    var name: String
    var body: String
    /// The app it was written in: BookMaster, Kindred, Quest Log or Vivarium Reader.
    var app: String
    /// Milliseconds since 1970 — BookMaster's own clock.
    var at: Double
    /// Emoji → who gave it, only while somebody has.
    var reactions: [String: [String]]?

    init(id: Int, userId: String, name: String, body: String, app: String = "bookmaster",
         at: Double, reactions: [String: [String]]? = nil) {
        self.id = id
        self.userId = userId
        self.name = name
        self.body = body
        self.app = app
        self.at = at
        self.reactions = reactions
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: BMKey.self)
        guard let id = c.int("id") else {
            throw DecodingError.keyNotFound(BMKey("id"), .init(codingPath: c.codingPath,
                                                               debugDescription: "a chat message has no id"))
        }
        self.id = id
        userId = c.string("user_id") ?? c.string("userId") ?? ""
        name = c.string("name") ?? ""
        body = c.string("body") ?? ""
        app = c.string("app") ?? "bookmaster"
        at = c.double("at") ?? 0
        reactions = c.one("reactions", as: [String: [String]].self)
    }

    var date: Date { Date(timeIntervalSince1970: at / 1000) }
}

/// One of the two readers in the room.
struct BMChatPerson: Decodable, Hashable, Identifiable {
    var id: String
    var displayName: String

    init(id: String, displayName: String) {
        self.id = id
        self.displayName = displayName
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: BMKey.self)
        id = c.string("id") ?? ""
        displayName = c.string("display_name") ?? c.string("displayName") ?? c.string("name") ?? ""
    }
}

/// The newest message each of you has seen — "Seen" is the other reader having read up to yours.
struct BMChatRead: Decodable, Hashable {
    var mine: Int
    var theirs: Int

    init(mine: Int, theirs: Int) {
        self.mine = mine
        self.theirs = theirs
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: BMKey.self)
        mine = c.int("mine") ?? 0
        theirs = c.int("theirs") ?? 0
    }
}

/// The shared room as the bridge answers it: the newest page, who is in it, and how far each has read.
struct BMChatView: Decodable, Hashable {
    var messages: [BMChatMessage]
    var me: BMChatPerson
    var partner: BMChatPerson?
    var read: BMChatRead
    var unread: Int
    /// Whether the page reaches the first message there is.
    var complete: Bool
    /// For how much longer (milliseconds) the other reader counts as typing; 0 for not.
    var typing: Double
    /// Which Quest Log role this reader plays, for the locked room. Nil: none.
    var questLogRole: String?

    init(messages: [BMChatMessage], me: BMChatPerson, partner: BMChatPerson?,
         read: BMChatRead, unread: Int, complete: Bool, typing: Double,
         questLogRole: String? = nil) {
        self.messages = messages
        self.me = me
        self.partner = partner
        self.read = read
        self.unread = unread
        self.complete = complete
        self.typing = typing
        self.questLogRole = questLogRole
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: BMKey.self)
        messages = c.list("messages")
        me = c.one("me", as: BMChatPerson.self) ?? BMChatPerson(id: "", displayName: "")
        partner = c.one("partner", as: BMChatPerson.self)
        read = c.one("read", as: BMChatRead.self) ?? BMChatRead(mine: 0, theirs: 0)
        unread = c.int("unread") ?? 0
        complete = c.bool("complete") ?? true
        typing = max(0, c.double("typing") ?? 0)
        questLogRole = c.string("questLogRole")
    }
}

/// What `POST /vivarium/chat` answers: the message as BookMaster stored it.
struct BMChatSendReply: Decodable {
    var message: BMChatMessage

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: BMKey.self)
        guard let message: BMChatMessage = c.one("message") else {
            throw DecodingError.keyNotFound(BMKey("message"), .init(codingPath: c.codingPath,
                                                                     debugDescription: "no message"))
        }
        self.message = message
    }
}

/// What `POST /vivarium/chat-react` answers: the message's reactions as they now are.
struct BMChatReactReply: Decodable {
    var id: Int?
    var reactions: [String: [String]]

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: BMKey.self)
        id = c.int("id")
        reactions = c.one("reactions", as: [String: [String]].self) ?? [:]
    }
}

/// A reaction under a bubble: one emoji, how many gave it, and whether one of them is yours.
struct BMReaction: Hashable, Identifiable {
    var emoji: String
    var count: Int
    var mine: Bool

    var id: String { emoji }
}

/// One message as the thread draws it, whichever room it came from — the shared room or Quest Log's locked one.
struct BMChatLine: Hashable, Identifiable {
    /// Stable: the shared room's message id as text, or Quest Log's own message id.
    var id: String
    /// Who said it: the shared room's reader id, or Quest Log's role.
    var from: String
    var name: String
    var text: String
    /// Milliseconds since 1970, on BookMaster's clock or Quest Log's.
    var at: Double
    var mine: Bool
    /// This key does not open it (Quest Log's room after a changed passphrase).
    var failed: Bool
    var canDelete: Bool
    var reactions: [BMReaction]

    init(id: String, from: String, name: String, text: String, at: Double, mine: Bool,
         failed: Bool = false, canDelete: Bool? = nil, reactions: [BMReaction] = []) {
        self.id = id
        self.from = from
        self.name = name
        self.text = text
        self.at = at
        self.mine = mine
        self.failed = failed
        self.canDelete = canDelete ?? mine
        self.reactions = reactions
    }

    var date: Date { Date(timeIntervalSince1970: at / 1000) }
}

/// "Seen" or "Sent" under the last thing you said: which message it belongs to and whether it has been read.
struct BMChatReceipt: Equatable {
    let messageID: String
    let seen: Bool
}

/// One message as the thread lays it out: whether a day begins, whether it opens or closes a burst, and
/// whether a day-and-time stamp sits over it.
struct BMChatRow: Hashable, Identifiable {
    var line: BMChatLine
    var newDay: Bool
    var head: Bool
    var tail: Bool
    var stamp: Bool

    var id: String { line.id }
}

/// The two rooms the chat reaches: the shared one, and Quest Log's own locked one, both drawn natively.
enum BMChatRoom: String, CaseIterable, Identifiable {
    case us
    case questLog

    var id: String { rawValue }

    var title: String {
        switch self {
        case .us: return "Us"
        case .questLog: return "Quest Log"
        }
    }
}

/// What the suite's feed says about the chat, apart from any screen: whether a message waits in the shared
/// room, and the room's pure rules — reactions, paging, burst and day grouping. Pure, so it is checked
/// off-device; `BMChatScreen` draws the room and `BookMaster` asks the bridge.
enum BMChat {
    /// The feed carries one notice with this prefix while anything is unread.
    static let noticePrefix = "bookmaster:chat:"

    /// How many messages the newest-page request asks for.
    static let pageSize = 60

    /// Messages from the same person this close together read as one burst.
    static let burstMs = 5.0 * 60 * 1000

    /// A pause this long between messages gets the day and time said again above the next.
    static let stampGapMs = 45.0 * 60 * 1000

    /// The five reactions the room offers, in Quest Log's order.
    static let reactionEmoji = ["❤️", "👍", "🔥", "😂", "😮"]

    /// The notice that says a message is waiting, if one is.
    static func unreadNotice(_ notices: [BMNotice]) -> BMNotice? {
        notices.first { $0.id.hasPrefix(noticePrefix) }
    }

    /// The same, unless it is the one already opened: a newer message carries a new notice id, so its
    /// dot comes back on its own.
    static func unread(_ notices: [BMNotice], seen: String?) -> BMNotice? {
        guard let notice = unreadNotice(notices), notice.id != seen else { return nil }
        return notice
    }

    /// A message's reactions, one chip each: the five in their order, then anything else by name.
    /// Only the people who gave one are kept, so a reaction taken back leaves no chip.
    static func reactions(_ map: [String: [String]]?, mine: String) -> [BMReaction] {
        guard let map else { return [] }
        let known = reactionEmoji.compactMap { emoji -> BMReaction? in
            let who = map[emoji] ?? []
            guard !who.isEmpty else { return nil }
            return BMReaction(emoji: emoji, count: who.count, mine: who.contains(mine))
        }
        let other = map.keys.filter { !reactionEmoji.contains($0) && !(map[$0]?.isEmpty ?? true) }
            .sorted().compactMap { emoji -> BMReaction? in
                let who = map[emoji] ?? []
                guard !who.isEmpty else { return nil }
                return BMReaction(emoji: emoji, count: who.count, mine: who.contains(mine))
            }
        return known + other
    }

    /// The reactions with `user` added to (or taken from) `emoji` — what the room shows at once, before
    /// BookMaster's answer settles it.
    static func toggled(_ map: [String: [String]]?, emoji: String, user: String,
                        on: Bool) -> [String: [String]] {
        var out = map ?? [:]
        var who = (out[emoji] ?? []).filter { $0 != user }
        if on { who.append(user) }
        if who.isEmpty { out.removeValue(forKey: emoji) } else { out[emoji] = who }
        return out
    }

    /// The newest page, fetched again, folded into what is already held. It replaces everything from its
    /// first message on — so a message taken back inside it disappears, and a new one appears — while
    /// older messages loaded earlier stay as they were. An empty page is an empty room.
    static func replaceNewest(_ held: [BMChatMessage], page: [BMChatMessage],
                              pageSize: Int = BMChat.pageSize) -> [BMChatMessage] {
        guard let first = page.first else { return [] }
        let newest = held.last
        if page.count >= pageSize, let newest, newest.id < first.id { return page }
        return held.filter { $0.id < first.id } + page
    }

    /// Earlier messages, put in front of what is held (each once, in order).
    static func prependOlder(_ held: [BMChatMessage], older: [BMChatMessage]) -> [BMChatMessage] {
        let have = Set(held.map(\.id))
        return (older.filter { !have.contains($0.id) } + held).sorted { $0.id < $1.id }
    }

    /// One message added where it belongs — a sent message, or one the room already has left as it was.
    static func adding(_ message: BMChatMessage, to held: [BMChatMessage]) -> [BMChatMessage] {
        if held.contains(where: { $0.id == message.id }) { return held }
        return (held + [message]).sorted { $0.id < $1.id }
    }

    /// `text` cut to at most `max` UTF-16 units without splitting a character — BookMaster's own message limit.
    static func capped(_ text: String, max: Int = 2000) -> String {
        guard max > 0 else { return "" }
        var out = ""
        var units = 0
        for character in text {
            let piece = String(character)
            let add = piece.utf16.count
            if units + add > max { break }
            out += piece
            units += add
        }
        return out
    }

    /// The shared room's messages as the thread draws them.
    static func lines(_ messages: [BMChatMessage], mine: String) -> [BMChatLine] {
        messages.map { message in
            BMChatLine(id: String(message.id), from: message.userId, name: message.name, text: message.body,
                       at: message.at, mine: message.userId == mine, canDelete: message.userId == mine,
                       reactions: reactions(message.reactions, mine: mine))
        }
    }

    /// The thread's rows: a day begins, a burst opens and closes, and a stamp waits over a pause.
    static func rows(_ messages: [BMChatMessage], calendar: Calendar = .current) -> [BMChatRow] {
        rows(lines(messages, mine: ""), calendar: calendar)
    }

    /// The thread's rows for either room: a day begins, a burst opens and closes, and a stamp waits over a pause.
    static func rows(_ lines: [BMChatLine], calendar: Calendar = .current) -> [BMChatRow] {
        func start(_ line: BMChatLine) -> Date { calendar.startOfDay(for: line.date) }
        func continues(_ earlier: BMChatLine?, _ later: BMChatLine) -> Bool {
            guard let earlier else { return false }
            return earlier.from == later.from && later.at - earlier.at < burstMs
                && start(earlier) == start(later)
        }
        return lines.enumerated().map { i, line in
            let prev = i > 0 ? lines[i - 1] : nil
            let next = i + 1 < lines.count ? lines[i + 1] : nil
            let newDay = prev.map { start($0) != start(line) } ?? true
            let paused = prev == nil || newDay || line.at - (prev?.at ?? 0) >= stampGapMs
            let tail = !(next.map { continues(line, $0) } ?? false)
            return BMChatRow(line: line, newDay: newDay, head: !continues(prev, line),
                             tail: tail, stamp: paused)
        }
    }

    /// "Today", "Yesterday", the weekday within the past week, else the date — as a phone says a day.
    static func dayLabel(_ at: Date, now: Date = Date(), calendar: Calendar = .current,
                         locale: Locale = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: at),
                                           to: calendar.startOfDay(for: now)).day ?? 0
        if days <= 0 { return "Today" }
        if days == 1 { return "Yesterday" }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        let sameYear = calendar.component(.year, from: at) == calendar.component(.year, from: now)
        if days < 7 {
            formatter.setLocalizedDateFormatFromTemplate("EEEE")
        } else {
            formatter.setLocalizedDateFormatFromTemplate(sameYear ? "MMMd" : "yMMMd")
        }
        return formatter.string(from: at)
    }

    /// A clock time, in the reader's own locale.
    static func clock(_ at: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: at)
    }
}
