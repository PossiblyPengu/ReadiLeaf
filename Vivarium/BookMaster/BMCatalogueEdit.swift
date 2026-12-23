import Foundation

/// A book's details edited in Vivarium Reader, carried on to BookMaster. The catalogue row there is one shared entry per
/// title (an edit corrects it for both readers, as it does when made on BookMaster's own book page), and the bridge's
/// `edit-book` writes the whole row: a field left out is cleared, the genres and the cover link among them. So what
/// is sent is made from two things — what the reader changed here (`changes`), and the row as it stands there now
/// (`merged`) — and a field they did not touch keeps BookMaster's own value, which may have been edited there since.
/// That is the blurb and the genres too: a change goes over, and the row's own go back as they are so the write does
/// not clear them.
///
/// The series goes to BookMaster's own series (`BookMaster.syncSeries`, through the bridge's `series-book`).
/// Pure, so it is checked on Linux.
enum BMCatalogueEdit {
    /// The bridge's names for the facts both sides hold.
    static let keys = ["title", "author", "total_pages", "published_year", "isbn", "description", "genres"]
    /// The most genres either side keeps — the bridge and BookMaster's own forms take ten.
    static let maxGenres = 10
    /// How long a blurb may be — BookMaster's `LIMITS.description`, past which the bridge refuses the edit.
    static let maxBlurb = 5_000

    /// The shared catalogue's facts of a book as an edit form holds them — title, author, pages, year, ISBN,
    /// genres and blurb. Both Book Info's Edit Details and a BookMaster book's page start from these and save
    /// them.
    struct Details: Equatable {
        var title: String
        var author: String
        var pages: Int?
        var year: String?
        var isbn: String?
        var description: String?
        var genres: [String]
    }

    /// The details of a phone's book.
    static func details(_ book: Book) -> Details {
        Details(title: book.title, author: book.author, pages: book.pages, year: book.year, isbn: book.isbn,
                description: book.bookDescription, genres: book.genres)
    }

    /// The details of a BookMaster shelf row — a catalogue entry behind it fills what the row does not carry.
    static func details(_ row: BMShelfRow, catalogue: BMCatalogue? = nil) -> Details {
        let year = row.publishedYear ?? catalogue?.publishedYear
        return Details(title: row.title, author: row.author ?? "",
                       pages: row.totalPages ?? catalogue?.totalPages,
                       year: year.map(String.init),
                       isbn: row.isbn ?? catalogue?.isbn,
                       description: row.description ?? catalogue?.description,
                       genres: row.genres ?? catalogue?.genres ?? [])
    }

    /// What the reader changed between `before` (the book as Edit Details opened) and `after`, in the bridge's terms;
    /// an empty answer means nothing BookMaster holds changed. A cleared pages, year, ISBN or blurb is `NSNull` —
    /// clearing it there too. A title or author cannot be cleared (BookMaster needs both), a year that is not a number
    /// cannot be sent, and an author is sent in display order (`sendableAuthor`). Genres are tidied the one way
    /// (`cleaned`, at most ten) and sent as the list, an empty one clearing them; a blurb is trimmed and capped to
    /// what the bridge takes, so a long EPUB blurb cannot fail the whole edit.
    static func changes(from before: Details, to after: Details) -> [String: Any] {
        var out: [String: Any] = [:]
        let title = after.title.trimmingCharacters(in: .whitespaces)
        if !title.isEmpty, title != before.title.trimmingCharacters(in: .whitespaces) { out["title"] = title }
        let author = sendableAuthor(after.author).trimmingCharacters(in: .whitespaces)
        if !author.isEmpty, author != sendableAuthor(before.author).trimmingCharacters(in: .whitespaces) {
            out["author"] = author
        }
        if after.pages != before.pages {
            if let pages = after.pages, pages > 0 { out["total_pages"] = pages } else if after.pages == nil { out["total_pages"] = NSNull() }
        }
        if (after.year ?? "") != (before.year ?? "") {
            let text = (after.year ?? "").trimmingCharacters(in: .whitespaces)
            if text.isEmpty {
                out["published_year"] = NSNull()
            } else if let year = Int(text), (1...3000).contains(year) {
                out["published_year"] = year
            }
        }
        if after.isbn != before.isbn { out["isbn"] = after.isbn ?? NSNull() }
        let blurb = capped(after.description), was = capped(before.description)
        if blurb != was { out["description"] = blurb.isEmpty ? NSNull() : blurb }
        let tags = cleaned(after.genres)
        if tags != cleaned(before.genres) { out["genres"] = tags }
        return out
    }

    /// What the reader changed on a phone's book — the same rules, read off the books themselves.
    static func changes(from before: Book, to after: Book) -> [String: Any] {
        changes(from: details(before), to: details(after))
    }

    // MARK: The copy

    /// The most an audiobook's length may be, in minutes — what the bridge takes.
    static let maxAudioMinutes = 6_000

    /// The copy's own facts — the format it is read or listened to in, and an audiobook's length in minutes.
    /// They live on the reader's shelf row, not the shared catalogue, and go up through the bridge's `shelf`
    /// route.
    struct Copy: Equatable {
        var format: String
        var audioMinutes: Int?
    }

    /// The copy of a BookMaster shelf row, as an edit form holds it.
    static func copy(_ row: BMShelfRow) -> Copy {
        Copy(format: row.isAudio ? "audio" : "ebook", audioMinutes: row.audioMinutes)
    }

    /// What to send for the copy through the bridge's `shelf` route: the format when it changed, and an
    /// audiobook's length when the copy is an audiobook and the length changed (`.some(nil)` — `NSNull` — clears
    /// it). A length left alone stays BookMaster's, and an ebook carries none.
    static func copyChanges(from before: Copy, to after: Copy) -> [String: Any] {
        var out: [String: Any] = [:]
        if after.format != before.format { out["format"] = after.format }
        if after.format == "audio", after.audioMinutes != before.audioMinutes {
            out["audio_minutes"] = after.audioMinutes ?? NSNull()
        }
        return out
    }

    /// An audiobook's length as typed: "10:05", "10h 5m", or whole minutes (1 to 6,000 — the most the bridge
    /// takes). `.some(nil)` for an empty field — no length, which clears BookMaster's — and nil when the text
    /// cannot be read as a length.
    static func audioLength(_ text: String) -> Int?? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return .some(nil) }
        guard let minutes = BMReadingLog.duration(trimmed) else { return nil }
        let whole = Int(minutes.rounded())
        guard (1...maxAudioMinutes).contains(whole) else { return nil }
        return .some(whole)
    }

    // MARK: By hand

    /// A book added by hand, as the bridge's `shelf` route takes it (Find a Book's by-hand form): the details the
    /// form holds, tidied the way every edit tidies them — the title and author trimmed (a blank one is refused:
    /// BookMaster needs both), an author in display order (`sendableAuthor`), genres up to ten (`cleaned`), the
    /// blurb capped, a year that is not a number dropped, and an ISBN that does not check out left out of the
    /// matching. Nil when the title or author is blank.
    static func handmade(_ details: Details) -> BMBookRef? {
        let title = details.title.trimmingCharacters(in: .whitespaces)
        let author = sendableAuthor(details.author).trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty, !author.isEmpty else { return nil }
        let blurb = capped(details.description)
        let tags = cleaned(details.genres)
        var year: Int?
        if let text = details.year?.trimmingCharacters(in: .whitespaces), let value = Int(text),
           (1...3000).contains(value) {
            year = value
        }
        return BMBookRef(title: title, author: author, isbn: ISBN.normalize(details.isbn ?? ""),
                         openLibraryId: nil, userBookId: nil,
                         bookDescription: blurb.isEmpty ? nil : blurb,
                         publishedYear: year, totalPages: details.pages.flatMap { $0 > 0 ? $0 : nil },
                         genres: tags.isEmpty ? nil : tags)
    }

    /// The `edit-book` body for `changes` laid over the catalogue row as BookMaster has it now (`catalogue` from the
    /// `book` route): the changed facts, the row's own for the rest, and its blurb, genres and cover link sent back
    /// as they are so the write does not clear them. Nil when the row has no title or author to send.
    static func merged(_ changes: [String: Any], onto catalogue: [String: Any]) -> [String: Any]? {
        guard let bookID = catalogue["id"] as? String, !bookID.isEmpty else { return nil }
        func text(_ key: String) -> String? {
            let value = ((changes[key] as? String) ?? (catalogue[key] as? String))?.trimmingCharacters(in: .whitespaces)
            return value?.isEmpty == false ? value : nil
        }
        func number(_ key: String) -> Any {
            let value = changes.keys.contains(key) ? changes[key] : catalogue[key]
            if let n = value as? Int, n > 0 { return n }
            if let d = value as? Double, d.isFinite, d >= 1 { return Int(d) }
            return NSNull()
        }
        guard let title = text("title"), let author = text("author") else { return nil }
        var isbn: Any = NSNull()
        if changes.keys.contains("isbn") {
            if let s = changes["isbn"] as? String, !s.isEmpty { isbn = s }
        } else if let s = catalogue["isbn"] as? String, !s.isEmpty {
            isbn = s
        }
        var blurb: Any = NSNull()
        if changes.keys.contains("description") {
            let changed = capped(changes["description"] as? String)
            if !changed.isEmpty { blurb = changed }
        } else {
            let kept = capped(catalogue["description"] as? String)
            if !kept.isEmpty { blurb = kept }
        }
        let tags = changes.keys.contains("genres") ? genres(changes["genres"]) : genres(catalogue["genres"])
        return [
            "book_id": bookID,
            "title": title,
            "author": author,
            "total_pages": number("total_pages"),
            "published_year": number("published_year"),
            "isbn": isbn,
            "description": blurb,
            "genres": tags,
            "cover_url": coverLink(catalogue["cover_url"]),
        ]
    }

    /// The row's genres: stored as JSON text, and read here whether it comes as that or as a list.
    static func genres(_ raw: Any?) -> [String] {
        var list: [String] = []
        if let array = raw as? [Any] {
            list = array.compactMap { $0 as? String }
        } else if let text = raw as? String, let data = text.data(using: .utf8),
                  let array = (try? JSONSerialization.jsonObject(with: data)) as? [Any] {
            list = array.compactMap { $0 as? String }
        }
        return cleaned(list)
    }

    /// Genres tidied the one way: trimmed, no empties, no repeats (case aside), at most ten. Both the list read
    /// off a row and the field typed in Edit Details go through it, so the two agree with the bridge.
    static func cleaned(_ list: [String]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for raw in list {
            let tag = raw.trimmingCharacters(in: .whitespaces)
            guard !tag.isEmpty, seen.insert(tag.lowercased()).inserted else { continue }
            out.append(tag)
            if out.count >= maxGenres { break }
        }
        return out
    }

    /// The genres field as the reader typed it — comma separated (a semicolon too, as BookMaster's CSV writes
    /// them), tidied as `cleaned` does. An empty field clears the genres.
    static func typed(_ text: String) -> [String] {
        cleaned(text.split(whereSeparator: { $0 == "," || $0 == ";" }).map(String.init))
    }

    /// A blurb as the bridge takes it: edges trimmed and no longer than `maxBlurb`.
    static func capped(_ raw: String?) -> String {
        String((raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxBlurb))
    }

    /// The cover link to send back so the write leaves the cover as it is: a provider's `https` link as it is (an
    /// `http` one upgraded — the bridge refuses any other), nothing for none. BookMaster keeps a jacket this app
    /// pushed (`/api/covers/…`) by itself when the edit does not pick a new one, whatever is sent for it.
    static func coverLink(_ raw: Any?) -> Any {
        guard let url = (raw as? String)?.trimmingCharacters(in: .whitespaces), !url.isEmpty else { return NSNull() }
        if url.hasPrefix("https://") { return url }
        if url.hasPrefix("http://") { return "https://" + url.dropFirst("http://".count) }
        return NSNull()
    }

    // MARK: Parked edits

    /// Two parked edits are for the same shelf row.
    static func sameRow(_ left: Data, _ right: Data) -> Bool {
        guard let a = (try? JSONSerialization.jsonObject(with: left)) as? [String: Any],
              let b = (try? JSONSerialization.jsonObject(with: right)) as? [String: Any],
              let x = a["user_book_id"] as? String, let y = b["user_book_id"] as? String else { return false }
        return x == y && (a["username"] as? String) == (b["username"] as? String)
    }

    /// An edit parked while offline, then another to the same row: one edit, the later change winning field by field.
    static func merging(older: Data, newer: Data) -> Data {
        guard var fresh = (try? JSONSerialization.jsonObject(with: newer)) as? [String: Any],
              let before = (try? JSONSerialization.jsonObject(with: older)) as? [String: Any]
        else { return newer }
        var set = (before["set"] as? [String: Any]) ?? [:]
        for (key, value) in (fresh["set"] as? [String: Any]) ?? [:] { set[key] = value }
        fresh["set"] = set
        return (try? JSONSerialization.data(withJSONObject: fresh)) ?? newer
    }
}
