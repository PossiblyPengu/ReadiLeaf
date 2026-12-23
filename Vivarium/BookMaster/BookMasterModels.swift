import Foundation
#if canImport(Security)
import Security
#endif

/// The reader this device is linked as. The bridge secret lives in the Pages
/// Function; `deviceKey` is this device's own credential, minted at link and
/// sent as X-TL-Key — BookMaster requires it once VIVARIUM_REQUIRE_KEY is on.
struct BMUser: Codable, Equatable {
    var username: String
    var displayName: String?
    var deviceKey: String?

    enum CodingKeys: String, CodingKey {
        case username
        case displayName = "display_name"
        case deviceKey = "device_key"
    }
}

/// The per-device key BookMaster mints at link. A credential, so it lives in the
/// Keychain — this device only, while it is unlocked — rather than inside the account
/// record in the settings plist. (The check build has no Keychain: there the key simply
/// is not persisted, which changes nothing a check can see.)
enum BMKeychain {
    private static let service = "io.github.possiblypengu.vivarium.personal.bookmaster"

    static func key(for username: String) -> String? {
        #if canImport(Security)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: username,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
        #else
        return nil
        #endif
    }

    static func setKey(_ key: String?, for username: String) {
        #if canImport(Security)
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: username,
        ]
        SecItemDelete(base as CFDictionary)
        guard let key, !key.isEmpty, let data = key.data(using: .utf8) else { return }
        var add = base
        add[kSecValueData as String] = data
        // the key names this device: a backup or another device has no use for it
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
        #endif
    }
}

/// An achievement the bridge hydrated for display.
struct BMAchievement: Decodable, Hashable {
    var id: String?
    var name: String?
    var icon: String?
}

struct BMUserBook: Decodable {
    var id: String?
}

/// What `progress` and `session` answer with.
struct BMPushReply: Decodable {
    var userBook: BMUserBook?
    var newAchievements: [BMAchievement]?
}

/// The fields every push uses to say which book it means — identity first,
/// then the catalogue facts this copy already knows, so a push fills gaps in
/// BookMaster's row rather than leaving them for a later lookup.
struct BMBookRef: Encodable {
    var title: String
    var author: String
    var isbn: String?
    var openLibraryId: String?
    /// The shelf row BookMaster gave back last time; pinning beats guessing.
    var userBookId: String?
    var bookDescription: String?
    var publishedYear: Int?
    /// A real page count, when the file has one — BookMaster converts the
    /// pushed percent into pages so a PDF or a page-listed EPUB can say
    /// "page 138 of 320" rather than a bare 43%.
    var totalPages: Int?
    /// The book's genres, when this copy knows them — a row BookMaster makes from a push keeps them, and an
    /// existing row only where it has none (`fillBookGaps`).
    var genres: [String]? = nil

    enum CodingKeys: String, CodingKey {
        case title, author, isbn, genres
        case openLibraryId = "open_library_id"
        case userBookId = "user_book_id"
        case bookDescription = "description"
        case publishedYear = "published_year"
        case totalPages = "total_pages"
    }
}

struct BMProgressPush: Encodable {
    var username: String
    var book: BMBookRef
    var percent: Double
    var format: String
    var status: String?
    var rating: Int?
    /// The minute got to in a timed audiobook — its position said to the minute, beside the percent.
    var listenedMinutes: Int? = nil

    enum CodingKeys: String, CodingKey {
        case username, percent, format, status, rating
        case listenedMinutes = "listened_minutes"
    }

    // The book fields sit at the top level of the JSON, not under "book".
    func encode(to encoder: Encoder) throws {
        try book.encode(to: encoder)
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(username, forKey: .username)
        try c.encode(percent, forKey: .percent)
        try c.encode(format, forKey: .format)
        try c.encodeIfPresent(status, forKey: .status)
        try c.encodeIfPresent(rating, forKey: .rating)
        try c.encodeIfPresent(listenedMinutes, forKey: .listenedMinutes)
    }
}

/// A jacket for BookMaster to show on the shelf: the book fields at the top level, then the image and what kind of
/// cover it is (`CoverRule`) — BookMaster takes it only where it beats the cover the book has there.
struct BMCoverPush: Encodable {
    var username: String
    var book: BMBookRef
    var coverB64: String
    var coverMime: String
    var state: CoverState

    enum CodingKeys: String, CodingKey {
        case username
        case coverB64 = "cover_b64"
        case coverMime = "cover_mime"
        case coverSource = "cover_source"
        case coverAt = "cover_at"
        case coverSquare = "cover_square"
    }

    func encode(to encoder: Encoder) throws {
        try book.encode(to: encoder)
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(username, forKey: .username)
        try c.encode(coverB64, forKey: .coverB64)
        try c.encode(coverMime, forKey: .coverMime)
        try c.encode((state.source ?? .file).rawValue, forKey: .coverSource)
        // a whole number of ms, as BookMaster keeps it
        if let at = state.at { try c.encode(Int64(at.rounded()), forKey: .coverAt) }
        try c.encode(state.square, forKey: .coverSquare)
    }
}

/// BookMaster's answer to a cover push: whether it took it, and the cover the book wears there now either way.
/// A BookMaster from before the rule answers only `ok`.
struct BMCoverReply: Decodable, Equatable {
    struct Cover: Decodable, Equatable {
        var url: String?
        var source: String?
        var at: Double?
        var square: Bool?
    }

    var ok: Bool?
    var applied: Bool?
    var cover: Cover?
}

struct BMSessionPush: Encodable {
    var username: String
    var book: BMBookRef
    var percentStart: Double
    var percentEnd: Double
    var durationMinutes: Int?
    /// When the stretch ended, in milliseconds since 1970 — what the bridge requires.
    var at: Double
    /// The sitting's id on this phone (32 hex letters), which BookMaster keeps as the row's own id so the two logs
    /// hold one sitting under one id. A BookMaster from before this ignores it and makes its own id.
    var clientId: String? = nil
    /// A timed audiobook's sitting, to the minute: where it started and stopped listening. A short listen may
    /// not move the percent at all, and the minutes are the ground covered.
    var listenedStart: Int? = nil
    var listenedEnd: Int? = nil

    enum CodingKeys: String, CodingKey {
        case username, at
        case percentStart = "percent_start"
        case percentEnd = "percent_end"
        case durationMinutes = "duration_minutes"
        case clientId = "client_id"
        case listenedStart = "listened_start"
        case listenedEnd = "listened_end"
    }

    func encode(to encoder: Encoder) throws {
        try book.encode(to: encoder)
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(username, forKey: .username)
        try c.encode(percentStart, forKey: .percentStart)
        try c.encode(percentEnd, forKey: .percentEnd)
        try c.encodeIfPresent(durationMinutes, forKey: .durationMinutes)
        try c.encode(at, forKey: .at)
        try c.encodeIfPresent(clientId, forKey: .clientId)
        try c.encodeIfPresent(listenedStart, forKey: .listenedStart)
        try c.encodeIfPresent(listenedEnd, forKey: .listenedEnd)
    }
}

/// What `POST session` answers for a sitting logged on a book's page: the sitting as BookMaster stored it
/// (nil when it moved no ground), and any badges it earned.
struct BMSessionLog: Decodable {
    var session: BMSitting?
    var newAchievements: [BMAchievement]

    init(session: BMSitting?, newAchievements: [BMAchievement] = []) {
        self.session = session
        self.newAchievements = newAchievements
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: BMKey.self)
        session = c.one("session")
        newAchievements = c.list("newAchievements")
    }
}

struct BMQuotePush: Encodable {
    var username: String
    var book: BMBookRef
    var content: String
    var percent: Double?
    /// The note kept under the passage on BookMaster, when it has one.
    var note: String?
    /// The highlight's colour (`HighlightColor` raw value: yellow, green, blue, pink, purple).
    var color: String?
    /// `quote` (a passage) or `note` (a note on the book with no passage).
    var type: String?
    /// An existing BookMaster quote or note to update in place (a linked highlight edited here).
    var id: String?

    enum CodingKeys: String, CodingKey { case username, content, percent, note, color, type, id }

    func encode(to encoder: Encoder) throws {
        try book.encode(to: encoder)
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(username, forKey: .username)
        try c.encode(content, forKey: .content)
        try c.encodeIfPresent(percent, forKey: .percent)
        try c.encodeIfPresent(note, forKey: .note)
        try c.encodeIfPresent(color, forKey: .color)
        try c.encodeIfPresent(type, forKey: .type)
        try c.encodeIfPresent(id, forKey: .id)
    }
}

/// A bookmark pushed to BookMaster: the book fields at the top level (as every push carries them), then the
/// bookmark's own title, place, note and colour. `title` is the book's — the bookmark's comes as `bookmark_title`.
struct BMBookmarkPush: Encodable {
    var username: String
    var book: BMBookRef
    /// What the bookmark is called in the reader's lists: its chapter or page, or its moment in an audiobook.
    var bookmarkTitle: String
    /// The page's place, as a Readium `Locator` in JSON; nil for an audiobook's moment.
    var locator: String?
    /// 0…100 through the book — the bridge's percent shape, turned back to 0…1 by BookMaster.
    var percent: Double?
    /// The moment in an audiobook, in seconds from the start of the book.
    var audioPosition: Double?
    var note: String?
    /// The bookmark's colour (`HighlightColor` raw value: yellow, green, blue, pink, purple).
    var color: String?
    /// An existing BookMaster bookmark to update in place; nil for a new one.
    var id: String?
    /// A new bookmark's row id: the bookmark's own id here (32 hex letters), so both sides keep one id.
    var clientId: String?
    /// When it was marked, in milliseconds since 1970.
    var createdAt: Double?

    enum CodingKeys: String, CodingKey {
        case username, locator, percent, note, color, id
        case bookmarkTitle = "bookmark_title"
        case audioPosition = "audio_position"
        case clientId = "client_id"
        case createdAt = "created_at"
    }

    func encode(to encoder: Encoder) throws {
        try book.encode(to: encoder)
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(username, forKey: .username)
        try c.encode(bookmarkTitle, forKey: .bookmarkTitle)
        try c.encodeIfPresent(locator, forKey: .locator)
        try c.encodeIfPresent(percent, forKey: .percent)
        try c.encodeIfPresent(audioPosition, forKey: .audioPosition)
        try c.encodeIfPresent(note, forKey: .note)
        try c.encodeIfPresent(color, forKey: .color)
        try c.encodeIfPresent(id, forKey: .id)
        try c.encodeIfPresent(clientId, forKey: .clientId)
        try c.encodeIfPresent(createdAt, forKey: .createdAt)
    }
}

enum BMError: LocalizedError {
    case notLinked
    case server(Int, String?)

    var errorDescription: String? {
        switch self {
        case .notLinked: return "Not linked to BookMaster"
        case let .server(code, message): return message ?? "BookMaster answered \(code)"
        }
    }
}

/// "Herbert, Frank" and "Frank Herbert (Author)" both go up as "Frank Herbert",
/// so a row created by a push doesn't read backwards forever.
func sendableAuthor(_ raw: String) -> String {
    var clean = raw
    while let open = clean.firstIndex(of: "("), let close = clean[open...].firstIndex(of: ")") {
        clean.replaceSubrange(open...close, with: " ")
    }
    clean = clean.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    let parts = clean.split(separator: ",", omittingEmptySubsequences: false).map {
        $0.trimmingCharacters(in: .whitespaces)
    }
    let ambiguous = clean.contains(";") || clean.contains("&")
    if parts.count == 2, !ambiguous, !parts[0].isEmpty, !parts[1].isEmpty {
        return "\(parts[1]) \(parts[0])"
    }
    return clean
}

// MARK: - Together

struct BMReading: Decodable, Hashable {
    var title: String
    var author: String?
    var format: String?
    var percent: Double?
    var updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case title, author, format, percent
        case updatedAt = "updated_at"
    }
}

struct BMPartner: Decodable {
    var name: String
    var online: Bool
    var reading: BMReading?
    /// Where they are across the suite, by app (`/vivarium/together`'s `partner.apps`) — for the
    /// presence line on their shelf. Empty from a bridge older than it.
    var apps: [String: BMAppPresence] = [:]

    init(name: String, online: Bool, reading: BMReading?, apps: [String: BMAppPresence] = [:]) {
        self.name = name
        self.online = online
        self.reading = reading
        self.apps = apps
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: BMKey.self)
        name = c.string("name") ?? "The other reader"
        online = c.bool("online") ?? false
        reading = c.one("reading")
        apps = (try? c.decodeIfPresent([String: BMAppPresence].self, forKey: BMKey("apps"))) ?? [:]
    }
}

struct BMNudge: Decodable, Identifiable, Hashable {
    var id: String
    var note: String?
    var fromName: String
    var title: String
    var author: String?
    var coverUrl: String?
    var openLibraryId: String?
    var isbn: String?

    enum CodingKeys: String, CodingKey {
        case id, note, fromName, title, author, isbn
        case coverUrl = "cover_url"
        case openLibraryId = "openLibraryId"
    }
}

/// A line another suite app wants this one to show.
struct BMNotice: Decodable, Identifiable, Hashable {
    var id: String
    var app: String
    var text: String
    /// Where it opens, a path inside its own app.
    var path: String? = nil
}

/// A suggestion you sent and have not heard back about yet.
struct BMSentNudge: Decodable, Identifiable, Hashable {
    var id: String
    var status: String
    var note: String?
    var title: String
    var toName: String
}

struct BMTogether: Decodable {
    var partner: BMPartner?
    var nudges: [BMNudge]
    /// Suggestions of yours still out with the other reader.
    var sent: [BMSentNudge]
    var notices: [BMNotice]
    /// Both readers' figures this year and this month, and the month's race — nil from a bridge older than it.
    var compare: BMCompare?

    enum CodingKeys: String, CodingKey {
        case partner, nudges, sent, notices, compare
    }

    init(partner: BMPartner?, nudges: [BMNudge], sent: [BMSentNudge], notices: [BMNotice],
         compare: BMCompare? = nil) {
        self.partner = partner
        self.nudges = nudges
        self.sent = sent
        self.notices = notices
        self.compare = compare
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        partner = try c.decodeIfPresent(BMPartner.self, forKey: .partner)
        nudges = try c.decodeIfPresent([BMNudge].self, forKey: .nudges) ?? []
        sent = try c.decodeIfPresent([BMSentNudge].self, forKey: .sent) ?? []
        notices = try c.decodeIfPresent([BMNotice].self, forKey: .notices) ?? []
        compare = try? c.decodeIfPresent(BMCompare.self, forKey: .compare)
    }
}

// MARK: - Comments

struct BMComment: Decodable, Identifiable, Hashable {
    var id: String
    /// Nil while sealed: a note left further on than the reader has got.
    var content: String?
    var displayName: String
    var userId: String
    var atPercent: Double?
    var ahead: Bool

    enum CodingKeys: String, CodingKey {
        case id, content, ahead
        case displayName = "display_name"
        case userId = "user_id"
        case atPercent = "at_percent"
    }
}

struct BMThread: Decodable {
    var comments: [BMComment]
    var you: String?
}

// MARK: - Chat

// MARK: - Overview (stats)

// MARK: - The deep bridge

/// What POST /shelf answers: the row as it now stands, and any badges the
/// change earned — the same reply a progress push gets, with the fuller row.
struct BMShelfWriteReply: Decodable {
    var userBook: BMShelfRow?
    var newAchievements: [BMAchievement]?
}

/// What the row means for a status change. `abandoned` is BookMaster's word
/// for the shelf a reader set a book aside on.
enum BMShelfStatus: String, CaseIterable, Identifiable {
    case wantToRead = "want_to_read"
    case reading
    case read
    case abandoned

    var id: String { rawValue }

    var label: String {
        switch self {
        case .wantToRead: return "Want to Read"
        case .reading: return "Reading"
        case .read: return "Finished"
        case .abandoned: return "Abandoned"
        }
    }
}

// MARK: - Series

// MARK: - Up next

// MARK: - Goodreads import

/// What `POST /import` answers before writing anything (`preview: true`): how many rows the export holds,
/// how many are already on the shelf, how many are new, the shelf each will land on and a few samples.
struct BMImportPreview: Decodable, Hashable {
    struct Sample: Decodable, Hashable {
        var title: String
        var author: String
        var status: String
        var rating: Int?

        init(title: String, author: String, status: String, rating: Int? = nil) {
            self.title = title
            self.author = author
            self.status = status
            self.rating = rating
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: BMKey.self)
            title = c.string("title") ?? ""
            author = c.string("author") ?? ""
            status = c.string("status") ?? "want_to_read"
            rating = c.int("rating")
        }
    }

    var total: Int
    var alreadyHave: Int
    var willAdd: Int
    var byStatus: [String: Int]
    var sample: [Sample]

    init(total: Int, alreadyHave: Int, willAdd: Int, byStatus: [String: Int] = [:],
         sample: [Sample] = []) {
        self.total = total
        self.alreadyHave = alreadyHave
        self.willAdd = willAdd
        self.byStatus = byStatus
        self.sample = sample
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: BMKey.self)
        total = c.int("total") ?? 0
        alreadyHave = c.int("alreadyHave") ?? 0
        willAdd = c.int("willAdd") ?? max(0, total - alreadyHave)
        byStatus = c.one("byStatus", as: [String: Int].self) ?? [:]
        sample = c.list("sample")
    }

    /// The shelves the preview counts, in BookMaster's own shelf order — each with its label and count.
    var shelves: [(status: BMShelfStatus, count: Int)] {
        var out: [(status: BMShelfStatus, count: Int)] = []
        for status in BMShelfStatus.allCases {
            let count = byStatus[status.rawValue] ?? 0
            if count > 0 { out.append((status, count)) }
        }
        return out
    }
}

/// What `POST /import` answers once the rows are shelved: what was imported, what was already on the
/// shelf, how many rows there were, and any badges it earned — named when the bridge names them (ids from
/// a bridge from before that does not, which the app looks up in the badge wall).
struct BMImportReply: Decodable, Hashable {
    var imported: Int
    var duplicates: Int
    var alreadyHave: Int
    var total: Int
    /// Badges the bridge named (its `{id, name, icon}` objects).
    var newAchievements: [BMAchievement]
    /// Badge ids from a bridge that names only those.
    var achievementIDs: [String]

    init(imported: Int, duplicates: Int, alreadyHave: Int, total: Int,
         newAchievements: [BMAchievement] = [], achievementIDs: [String] = []) {
        self.imported = imported
        self.duplicates = duplicates
        self.alreadyHave = alreadyHave
        self.total = total
        self.newAchievements = newAchievements
        self.achievementIDs = achievementIDs
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: BMKey.self)
        imported = c.int("imported") ?? 0
        duplicates = c.int("duplicates") ?? 0
        alreadyHave = c.int("alreadyHave") ?? 0
        total = c.int("total") ?? 0
        newAchievements = c.list("newAchievements", of: BMAchievement.self)
        achievementIDs = newAchievements.isEmpty ? c.list("newAchievements", of: String.self) : []
    }

    /// How many badges the import earned, whether this bridge named them or only numbered them.
    var badgeCount: Int { max(newAchievements.count, achievementIDs.count) }
}
