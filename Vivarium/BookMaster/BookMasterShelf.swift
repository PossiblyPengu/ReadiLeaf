import Foundation

/// One row of the reader's BookMaster shelf. The shelf is kept on the phone (`BookMaster.shelfRows`), so
/// every field the screens use is optional: a row cached by an older build still reads.
struct BMShelfRow: Codable, Hashable, Identifiable {
    var userBookId: String
    var bookId: String
    var title: String
    var author: String?
    var status: String
    var rating: Int?
    var upNext: Int?
    var percent: Double?
    var format: String?
    var totalPages: Int?
    var openLibraryId: String?
    var isbn: String?
    /// Catalogue facts the bridge shares so this device can fill what its own
    /// file never said — a year, a blurb, the genres, the jacket.
    var publishedYear: Int?
    var description: String?
    /// The book's genres as BookMaster keeps them: a list of tags (a BookMaster from before this sends none).
    var genres: [String]?
    /// The cover BookMaster actually serves for the row, already absolute —
    /// including jackets this app pushed up (`/api/covers/…`).
    var coverUrl: String?
    /// What kind of cover that is, since when (ms), and whether it is square (`CoverRule`). A BookMaster from
    /// before the rule sends none of these; `coverState` reads such a row the way BookMaster reads its own.
    var coverSource: String?
    var coverAt: Double?
    var coverSquare: Bool?
    /// The series BookMaster has the book filed in — its id, name and place in it — when it is in one. A BookMaster
    /// from before this sends none: those fields read as nil.
    var seriesId: String?
    var seriesName: String?
    var seriesPosition: Double?
    /// When it was finished, and when the row last moved — the "recently
    /// finished" list a member card draws.
    var finishDate: String?
    var updatedAt: String?

    var id: String { userBookId }
    var isAudio: Bool { format == "audio" }

    /// Jacket guesses for the row, best first: the stored cover when
    /// BookMaster knows one, then Open Library's by ISBN and work id and the
    /// Amazon ISBN-10 last resort — each guess 404ing cleanly so the next is tried.
    var coverURLs: [URL] {
        var urls = coverUrl.flatMap { URL(string: $0) }.map { [$0] } ?? []
        urls += CoverLinks.isbn(isbn) + CoverLinks.openLibraryWork(openLibraryId) + CoverLinks.amazon(isbn)
        return urls
    }

    var coverURL: URL? { coverURLs.first }

    /// The guesses alone — what is tried for a book neither side has a cover for.
    var coverGuesses: [URL] {
        CoverLinks.isbn(isbn) + CoverLinks.openLibraryWork(openLibraryId) + CoverLinks.amazon(isbn)
    }

    /// The row's cover as the rule weighs it.
    var coverState: CoverState {
        CoverRule.remote(url: coverUrl, source: coverSource, at: coverAt, square: coverSquare)
    }
}

/// One book's cover after a shelf pull: what to do with it (`CoverRule.move`), and what the decision was made on —
/// the work is done a step at a time, and a step whose book has changed since is skipped.
struct BMCoverStep: Equatable {
    enum Kind: String { case push, pull, guess }
    var book: UUID
    var kind: Kind
    var local: CoverState
    var remote: CoverState
    /// The shelf row it is.
    var pin: String
    /// A pull's: the row's cover. A guess's: Open Library's and Amazon's, for a book neither side has one for.
    var urls: [URL] = []
}

enum BMCoverPlan {
    /// The cover steps for the library's books on the shelf. `local` says what cover a book wears here; `sent` is
    /// what was last sent up for each book (by id) — a cover sent before and not taken (a BookMaster from before
    /// the rule keeps its own and does not say so) is not sent again until it changes here. `missed`: books whose
    /// cover download came to nothing lately, not asked again yet.
    static func steps(books: [Book], rows: [BMShelfRow], local: (Book) -> CoverState,
                      sent: [String: CoverState], missed: (UUID) -> Bool = { _ in false }) -> [BMCoverStep] {
        books.compactMap { book -> BMCoverStep? in
            guard let row = BMShelf.match(book, in: rows) else { return nil }
            let mine = local(book), theirs = row.coverState
            var step = BMCoverStep(book: book.id, kind: .push, local: mine, remote: theirs, pin: row.userBookId)
            switch CoverRule.move(local: mine, remote: theirs) {
            case .push:
                if sent[book.id.uuidString] == mine { return nil }
            case .pull:
                guard !missed(book.id), let url = row.coverUrl.flatMap({ URL(string: $0) }) else { return nil }
                step.kind = .pull
                step.urls = [url]
            case .none:
                guard mine.source == nil, theirs.source == nil, !missed(book.id) else { return nil }
                let guesses = row.coverGuesses
                guard !guesses.isEmpty else { return nil }
                step.kind = .guess
                step.urls = guesses
            }
            return step
        }
    }
}

private struct BMShelfReply: Decodable { var books: [BMShelfRow] }

/// Which shelf row a local book is — the ladder the push side runs: the pin,
/// then a folded title + author match.
enum BMShelf {
    private static func fold(_ s: String) -> String {
        s.lowercased().split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    private static func stripBrackets(_ s: String) -> String {
        var out = s
        for (open, close) in [("(", ")"), ("[", "]")] as [(Character, Character)] {
            while let a = out.firstIndex(of: open), let b = out[a...].firstIndex(of: close) {
                out.replaceSubrange(a...b, with: " ")
            }
        }
        return out
    }

    /// The shapes a file's title can take: itself, the series note stripped
    /// ("Dune (Dune Chronicles, #1)" files as "Dune"), and the part ahead of a
    /// subtitle marker.
    static func titleForms(_ s: String) -> Set<String> {
        if let hit = formsMemo.get(s) { return hit }
        let forms = computeTitleForms(s)
        formsMemo.set(s, forms)
        return forms
    }

    /// `titleForms` is pure and `match` asks for the same few thousand titles over and over (every
    /// book against every row), so the answers are remembered. Capped so it cannot grow without end.
    private final class FormsMemo: @unchecked Sendable {
        private let lock = NSLock()
        private var table: [String: Set<String>] = [:]

        func get(_ key: String) -> Set<String>? {
            lock.lock(); defer { lock.unlock() }
            return table[key]
        }

        func set(_ key: String, _ value: Set<String>) {
            lock.lock(); defer { lock.unlock() }
            if table.count >= 8_000 { table.removeAll(keepingCapacity: true) }
            table[key] = value
        }
    }

    private static let formsMemo = FormsMemo()

    private static func computeTitleForms(_ s: String) -> Set<String> {
        var forms: Set<String> = [fold(s), fold(stripBrackets(s))]
        func head(_ t: String) -> String {
            var h = t
            for marker in [" — ", " – ", ": ", " - "] {
                if let r = h.range(of: marker) { h = String(h[..<r.lowerBound]) }
            }
            return h
        }
        forms.insert(fold(head(s)))
        forms.insert(fold(head(stripBrackets(s))))
        forms.remove("")
        return forms
    }

    static func titlesAgree(_ want: String, _ got: String) -> Bool {
        let ws = titleForms(want)
        return titleForms(got).contains { g in
            ws.contains { w in
                w == g
                    || (w.count >= 8 && g.hasPrefix(w + " "))
                    || (g.count >= 8 && w.hasPrefix(g + " "))
            }
        }
    }

    /// First initial + surname, so "Herbert, Frank" and "Frank Herbert (Author)" agree.
    private static func nameKey(_ s: String) -> String? {
        let parts = fold(stripBrackets(s)).split(separator: " ").map(String.init)
        guard let first = parts.first, let last = parts.last else { return nil }
        return "\(first.prefix(1)) \(last)"
    }

    static func authorsAgree(_ want: String, _ got: String?) -> Bool {
        guard !want.isEmpty, let got, !got.isEmpty else { return true } // a missing author never decides
        let gotKeys = Set(
            got.replacingOccurrences(of: " and ", with: ";")
                .replacingOccurrences(of: "&", with: ";")
                .split(separator: ";").compactMap { nameKey(String($0)) })
        let wanted = sendableAuthor(want)
        return gotKeys.contains(nameKey(wanted) ?? "") || gotKeys.contains(nameKey(want) ?? "")
    }

    /// Two author lines name the same person, either way round ("Melville, Herman" and "Herman Melville & …") — and
    /// a missing author is nobody's, where `authorsAgree` lets it pass so a match by title can decide.
    static func sameAuthor(_ a: String, _ b: String) -> Bool {
        let a = a.trimmingCharacters(in: .whitespaces), b = b.trimmingCharacters(in: .whitespaces)
        guard !a.isEmpty, !b.isEmpty else { return false }
        return authorsAgree(a, b) || authorsAgree(b, a)
    }

    static func match(_ book: Book, in rows: [BMShelfRow]) -> BMShelfRow? {
        if let pin = book.bookmasterId, let hit = rows.first(where: { $0.userBookId == pin }) {
            return hit
        }
        return match(title: book.title, author: book.author, isbn: book.isbn,
                     openLibraryId: book.openLibraryId, in: rows)
    }

    /// The same ladder for something that is not a `Book` yet — a catalogue
    /// hit or a lookup candidate. There is no pin to try; that is what the
    /// match is for.
    static func match(title: String, author: String, isbn: String?, openLibraryId: String?,
                      in rows: [BMShelfRow]) -> BMShelfRow? {
        if let id = openLibraryId, !id.isEmpty,
           let hit = rows.first(where: { $0.openLibraryId == id }) { return hit }
        if let raw = isbn, let isbn = ISBN.canonical(raw),
           let hit = rows.first(where: { $0.isbn.flatMap(ISBN.canonical) == isbn }) { return hit }
        // a title alone is not the book: a name that says no author is not every row whose title agrees with it
        // ("Dune" with none is not Frank Herbert's), and a row that names nobody is not this book's either —
        // the jacket and the pin a match brings would be another book's
        let named = author.trimmingCharacters(in: .whitespaces)
        return rows.first { row in
            let rowAuthor = (row.author ?? "").trimmingCharacters(in: .whitespaces)
            guard named.isEmpty == rowAuthor.isEmpty, titlesAgree(title, row.title) else { return false }
            return authorsAgree(author, row.author)
        }
    }
}

/// The audio queue and BookMaster's Up next as one list: the audiobooks in the line and the shelf's rows on
/// Up next are one order, in both directions.
extension BMShelf {
    /// Whether a shelf row is one of the audiobooks the audio queue holds: BookMaster says it is an audiobook, or
    /// the book on this phone it is is an audiobook.
    private static func isAudiobook(_ row: BMShelfRow, _ book: Book?) -> Bool {
        row.isAudio || book?.isAudio == true
    }

    /// The audio queue BookMaster's Up next asks for on a pull: the shelf's rows on Up next, in their order, as the
    /// books here they are — the audiobooks only. A row for an ebook, or for a book not on this phone, does not
    /// enter the queue: it stays on the shelf's Up next line.
    static func queueOrder(rows: [BMShelfRow], books: [Book]) -> [UUID] {
        let onPhone = BMShelfView.books(for: rows, in: books)
        var out: [UUID] = []
        for row in BMToday.upNext(rows) {
            guard let book = onPhone[row.userBookId], book.isAudio, !out.contains(book.id) else { continue }
            out.append(book.id)
        }
        return out
    }

    /// The ids BookMaster's Up next is written for the line here, or nil when BookMaster already holds its
    /// audiobooks in that order. The ids are each queued book's shelf row, in the line's order, then the rows
    /// BookMaster still has on Up next that are not audiobooks: they stay on the shelf's Up next line and never
    /// enter the queue.
    static func upNextWrite(queue: [UUID], books: [Book], rows: [BMShelfRow]) -> [String]? {
        let onPhone = BMShelfView.books(for: rows, in: books)
        var pinOf: [UUID: String] = [:]
        for (pin, book) in onPhone where pinOf[book.id] == nil { pinOf[book.id] = pin }
        var queued: [String] = []
        for id in queue {
            guard let pin = pinOf[id], !queued.contains(pin) else { continue }
            queued.append(pin)
        }
        let upNext = BMToday.upNext(rows)
        let governed = upNext.filter { isAudiobook($0, onPhone[$0.userBookId]) }.map(\.userBookId)
        guard queued != governed else { return nil }
        var ids = queued
        for row in upNext where !governed.contains(row.userBookId) && !ids.contains(row.userBookId) {
            ids.append(row.userBookId)
        }
        return Array(ids.prefix(BMUpNext.most))
    }
}

/// The shelf as the Shelf screen shows it: what BookMaster has that this iPhone has no file for.
extension BMShelf {
    struct Group: Identifiable, Equatable {
        var title: String
        var rows: [BMShelfRow]
        var id: String { title }
    }

    static func label(forStatus status: String) -> String {
        switch status {
        case "reading": return "Reading"
        case "read": return "Read"
        case "want_to_read": return "Want to read"
        case "dnf", "abandoned": return "Abandoned"
        default: return status.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    /// The rows no book in `books` is — by the pin, then by title and author, as `match` does.
    static func missing(from rows: [BMShelfRow], on books: [Book]) -> [BMShelfRow] {
        rows.filter { row in !books.contains { match($0, in: [row]) != nil } }
    }

    /// Up next first (in its own order), then what is being read, wanted and finished, then anything else.
    static func groups(_ rows: [BMShelfRow]) -> [Group] {
        let queued = rows.filter { $0.upNext != nil }.sorted { ($0.upNext ?? 0) < ($1.upNext ?? 0) }
        let rest = rows.filter { $0.upNext == nil }
        let known: Set<String> = ["reading", "want_to_read", "read"]
        let all: [Group] = [
            Group(title: "Up next", rows: queued),
            Group(title: "Reading", rows: rest.filter { $0.status == "reading" }),
            Group(title: "Want to read", rows: rest.filter { $0.status == "want_to_read" }),
            Group(title: "Finished", rows: rest.filter { $0.status == "read" }),
            Group(title: "Other", rows: rest.filter { !known.contains($0.status) }),
        ]
        return all.filter { !$0.rows.isEmpty }
    }
}

extension BookMaster {
    /// Decorate the library with what the shelf knows. Vivarium Reader's own
    /// position stays the local truth — a remote percent is shown, never imposed.
    /// False when the shelf could not be fetched (offline, or a refusal) and the last copy stands.
    @discardableResult
    func pullShelf(into library: LibraryStore) async -> Bool {
        guard let user else { return false }
        #if DEBUG
        // a made-up link has nothing to pull: the fake shelf is the shelf
        if isFake { return true }
        #endif
        guard let (data, status) = try? await get("library", query: ["username": user.username]),
              (200..<300).contains(status),
              let reply = try? JSONDecoder().decode(BMShelfReply.self, from: data),
              self.user?.username == user.username   // unlinked, or another reader linked, while it was out
        else { return false }
        keepShelf(reply.books)
        var changes: [(UUID, (inout Book) -> Void)] = []
        for book in library.books {
            guard let row = BMShelf.match(book, in: reply.books) else {
                // gone from the shelf (removed on BookMaster): the badges, rating and Up next go with it
                if book.bmStatus != nil || book.bmRating != nil || book.bmRemotePercent != nil || book.bmUpNext != nil {
                    changes.append((book.id, { b in
                        b.bmStatus = nil
                        b.bmRating = nil
                        b.bmRemotePercent = nil
                        b.bmUpNext = nil
                    }))
                }
                continue
            }
            let shelf = (id: row.userBookId, status: row.status, rating: row.rating,
                         percent: row.percent, upNext: row.upNext != nil)
            changes.append((book.id, { b in
                // the matched row wins: a stale pin (deleted there, or left by
                // another reader) is replaced, a good one comes back unchanged
                b.bookmasterId = shelf.id
                b.bmStatus = shelf.status
                b.bmRating = shelf.rating
                b.bmRemotePercent = shelf.percent
                b.bmUpNext = shelf.upNext
                // the standing is one in both apps: Abandoned there is Set Aside here, Read is finished here, and
                // Want to Read or Reading clears a Set Aside mark
                SetAside.applyStanding(shelf.status, &b)
                // the blurb and the genres are the catalogue's in both apps: one BookMaster has comes over even
                // when this copy has its own (an edit made on BookMaster's page reaches Book Info on the next
                // pull), and a copy BookMaster has none for keeps its own
                if let blurb = row.description, !blurb.isEmpty {
                    let text = BookText.plain(fromHTML: blurb)
                    if !text.isEmpty { b.bookDescription = text }
                }
                if let genres = row.genres, !genres.isEmpty { b.genres = BMCatalogueEdit.cleaned(genres) }
                // the other catalogue facts fill gaps only — what this copy already
                // knows about itself is never rewritten from afar
                if b.isbn == nil { b.isbn = row.isbn }
                if b.openLibraryId == nil { b.openLibraryId = row.openLibraryId }
                if b.year == nil, let year = row.publishedYear { b.year = String(year) }
                // the series BookMaster has it filed in comes over too, so the Library's Series shelf and the
                // BookMaster tab are one series; BookMaster's number wins, and where it has none the library's
                // own goes up when the shelf is next pushed (`pushSeries`)
                if let series = row.seriesName?.trimmingCharacters(in: .whitespaces), !series.isEmpty {
                    if let place = row.seriesPosition {
                        b.series = series
                        b.seriesIndex = place
                    } else if b.series?.compare(series, options: [.caseInsensitive, .diacriticInsensitive])
                                != .orderedSame {
                        b.series = series
                        b.seriesIndex = nil
                    }
                }
            }))
        }
        library.applyShelf(changes)
        // the queue here and BookMaster's Up next are one list: the line takes the shelf's audiobooks in their order
        // (a book moved, taken off or cleared on BookMaster reorders or removes it here)
        AudioQueue.shared.apply(BMShelf.queueOrder(rows: reply.books, books: library.books))
        // the library's own series (its file's, or its own number in a series BookMaster has) go up to BookMaster
        // where it has none for the book — after the shelf pull's own changes, not in front of them
        Task { [weak self] in await self?.pushSeries(into: library) }
        // BookMaster's sittings, finishes and re-reads join the reading log under the same ids (`BookMasterHistory`)
        await pullHistory(into: library)
        // a bookmark removed on BookMaster goes here too; one whose book left the shelf stays as this phone's own
        await pullBookmarks(into: library)
        // BookMaster's goals, so a goal made or changed on the web is the year and month goal here
        await pullGoals()
        // and the covers, settled with the shelf's by the one rule (`syncCovers`) — in the background: the refresh
        // spinner should not wait on a string of image transfers
        syncCoversSoon(library)
        return true
    }

    /// The audio queue changed here (a book played next, queued, moved, taken off or cleared): BookMaster's Up
    /// next is written in the same order through its up-next route — the audiobooks in the line, then any row
    /// BookMaster still has on Up next that is not an audiobook. Nothing is sent while unlinked, nor when
    /// BookMaster already holds the line's audiobooks in that order.
    func syncQueue(_ items: [UUID], library: LibraryStore) async {
        guard let account = user?.username else { return }
        #if DEBUG
        if isFake { return }
        #endif
        guard let ids = BMShelf.upNextWrite(queue: items, books: library.books, rows: shelfRows) else { return }
        do {
            try await setUpNext(ids)
        } catch {
            // a line that could not be written waits for the next change — the shelf is not spoken over
            guard self.user?.username == account else { return }
            Log.event("bookmaster", "up next not written: \(error.localizedDescription)")
        }
    }

    /// File the library's own series into BookMaster: a shelf book BookMaster has in no series is gathered into the
    /// series its library names (the series made when BookMaster has none of that name), at its number when the
    /// library has one; a book BookMaster put in the series without a number is given the library's. What BookMaster
    /// had came over on the pull first, so a series both have agrees already.
    func pushSeries(into library: LibraryStore) async {
        guard let account = user?.username, syncEnabled else { return }
        #if DEBUG
        if isFake { return }
        #endif
        var wanted: [String: (series: String, author: String, position: Int?)] = [:]
        for book in library.books where book.textVersionOf == nil {
            guard let series = book.series?.trimmingCharacters(in: .whitespaces), !series.isEmpty else { continue }
            guard let row = BMShelf.match(book, in: shelfRows), wanted[row.bookId] == nil else { continue }
            let named = row.seriesName?.trimmingCharacters(in: .whitespaces) ?? ""
            let same = named.compare(series, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
            let place = Self.seriesPosition(book.seriesIndex)
            if named.isEmpty {
                wanted[row.bookId] = (series, book.author, place)
            } else if same, row.seriesPosition == nil, let place {
                wanted[row.bookId] = (series, book.author, place)
            }
        }
        for (bookID, want) in wanted {
            guard self.user?.username == account else { return }
            do {
                let id = try await fileBySeriesName(bookId: bookID, series: want.series, author: want.author,
                                                    position: want.position)
                noteSeries(want.series, seriesId: id, position: want.position, forBookID: bookID)
            } catch {
                // a series that could not be filed waits for the next pull; it is not a notice over the shelf
            }
        }
    }

    /// The library's series for a book changed in Edit Details: BookMaster's shelf row for it is refiled into the
    /// new series (the series made when BookMaster has none of that name) at its number, or taken out of the series
    /// it had when the series was cleared. A book BookMaster has no row for has nothing to file.
    func syncSeries(of id: UUID, library: LibraryStore) async {
        guard user != nil, syncEnabled else { return }
        #if DEBUG
        if isFake { return }
        #endif
        guard let book = library.books.first(where: { $0.id == id }),
              let row = BMShelf.match(book, in: shelfRows) else { return }
        let series = book.series?.trimmingCharacters(in: .whitespaces) ?? ""
        if !series.isEmpty {
            let place = Self.seriesPosition(book.seriesIndex)
            do {
                // it may have been in another series there: the book moves rather than joining a second one
                if let oldId = row.seriesId, let old = row.seriesName,
                   old.compare(series, options: [.caseInsensitive, .diacriticInsensitive]) != .orderedSame {
                    try? await file(bookId: row.bookId, inSeries: oldId, remove: true)
                }
                let newId = try await fileBySeriesName(bookId: row.bookId, series: series, author: book.author,
                                                       position: place)
                noteSeries(series, seriesId: newId, position: place, forBookID: row.bookId)
            } catch {
                notice = error.localizedDescription
            }
        } else if let old = row.seriesName?.trimmingCharacters(in: .whitespaces), !old.isEmpty {
            do {
                if let seriesId = row.seriesId {
                    try await file(bookId: row.bookId, inSeries: seriesId, remove: true)
                }
                noteSeries(nil, position: nil, forBookID: row.bookId)
            } catch {
                notice = error.localizedDescription
            }
        }
    }

    /// BookMaster has filed a catalogue book into a series (`name`, `seriesId`), or taken it out (`name` nil): the
    /// library's editions mapped to that book take the series too, so the Library's Series shelf and the BookMaster
    /// tab show one series. `position` is its place there, when BookMaster has one.
    func applySeries(_ name: String?, seriesId: String? = nil, position: Int?, toBookID bookID: String,
                     library: LibraryStore) {
        noteSeries(name, seriesId: seriesId, position: position, forBookID: bookID)
        let rows = shelfRows.filter { $0.bookId == bookID }
        let pins = Set(rows.map(\.userBookId))
        let ids = library.books.filter { book in
            if let pin = book.bookmasterId, pins.contains(pin) { return true }
            return rows.contains { BMShelf.match(book, in: [$0]) != nil }
        }.map(\.id)
        guard !ids.isEmpty else { return }
        let trimmed = name?.trimmingCharacters(in: .whitespaces)
        let series = trimmed?.isEmpty == false ? trimmed : nil
        let index = series == nil ? nil : position.map(Double.init)
        library.applyShelf(ids.map { id in (id, { b in
            b.series = series
            b.seriesIndex = index
        }) })
    }

    /// A series number as BookMaster files it: a whole number from 1, up to what the bridge takes.
    static func seriesPosition(_ index: Double?) -> Int? {
        guard let index, index.isFinite, index >= 1, index <= 1000 else { return nil }
        return Int(index.rounded())
    }

    /// A library book moved to another shelf — the way out of Reading now. "Want to read" means
    /// never started: the local place is forgotten with it (left standing, the next position push
    /// would flip the row back to "reading"). "Abandoned" sets it aside and keeps the place, "Read"
    /// finishes it here, and a standing out of Abandoned clears Set Aside (`SetAside.applyStanding`).
    /// The book's companion edition under the same entry moves with it. The book's BookMaster fields
    /// follow the row the bridge answers with; on a failure nothing local changes and the reason is
    /// shown.
    func moveToShelf(_ status: BMShelfStatus, bookID: UUID, library: LibraryStore) {
        guard let book = library.books.first(where: { $0.id == bookID }) else { return }
        var entries = [book]
        if let other = Companion.match(for: book, in: library.books), other.id != book.id { entries.append(other) }
        Task {
            do {
                let pin = book.bookmasterId ?? BMShelf.match(book, in: shelfRows)?.userBookId
                let reply = try await shelve(pin: pin, ref: book.bookMasterRef, status: status)
                let row = reply.userBook
                let standing = row?.status ?? status.rawValue
                for entry in entries {
                    library.updateBookMaster(entry.id) { b in
                        if let row {
                            b.bookmasterId = row.userBookId
                            b.bmStatus = row.status
                            b.bmRating = row.rating
                            b.bmRemotePercent = row.percent
                            b.bmUpNext = row.upNext != nil
                        } else {
                            b.bmStatus = standing
                        }
                        SetAside.applyStanding(standing, &b)
                    }
                }
                if status == .wantToRead {
                    dropQueuedProgress(bookKey: book.id.uuidString, ref: book.bookMasterRef)
                    library.restart(bookID)
                }
            } catch {
                notice = error.localizedDescription
            }
        }
    }

    /// One entry's standing changed on this phone — set aside is BookMaster's Abandoned, and picked up again (or read
    /// on, or started over) is Reading — so its shelf row is moved through the shelf write the BookMaster tab's own
    /// pages use. `books` are the editions under the entry (`LibraryStore.editions`); one write goes to the pinned
    /// row (or the row that matches by title and author), and `status` goes to all of them. The library's BookMaster
    /// fields follow the row's answer, and the Set Aside mark follows the standing the row now has
    /// (`SetAside.applyStanding`). A write that fails says why in `notice`; the next pull says what BookMaster holds.
    func pushStanding(_ status: BMShelfStatus, for books: [Book], library: LibraryStore) async {
        guard user != nil, let first = books.first else { return }
        let book = books.first { $0.bookmasterId != nil } ?? first
        let pin = book.bookmasterId ?? BMShelf.match(book, in: shelfRows)?.userBookId
        do {
            let reply = try await shelve(pin: pin, ref: book.bookMasterRef, status: status)
            let row = reply.userBook
            let standing = row?.status ?? status.rawValue
            for target in books {
                library.updateBookMaster(target.id) { b in
                    if let row {
                        b.bookmasterId = row.userBookId
                        b.bmStatus = row.status
                        b.bmRating = row.rating
                        b.bmRemotePercent = row.percent
                        b.bmUpNext = row.upNext != nil
                    } else {
                        if let pin { b.bookmasterId = pin }
                        b.bmStatus = standing
                    }
                    SetAside.applyStanding(standing, &b)
                }
            }
        } catch {
            notice = error.localizedDescription
        }
    }

    // A cover URL that gave nothing (a 404, not an image) is not asked again on every pull.
    private static let coverMissKey = "bm-cover-miss"
    private static let coverMissHours: Double = 6

    static func recentlyMissedCover(_ id: UUID) -> Bool {
        let misses = UserDefaults.standard.dictionary(forKey: coverMissKey) as? [String: Double] ?? [:]
        guard let at = misses[id.uuidString] else { return false }
        return Date().timeIntervalSince1970 - at < coverMissHours * 3600
    }

    static func noteCoverMiss(_ id: UUID) {
        var misses = UserDefaults.standard.dictionary(forKey: coverMissKey) as? [String: Double] ?? [:]
        let now = Date().timeIntervalSince1970
        misses = misses.filter { now - $0.value < coverMissHours * 3600 }   // old entries expire
        misses[id.uuidString] = now
        UserDefaults.standard.set(misses, forKey: coverMissKey)
    }
}
