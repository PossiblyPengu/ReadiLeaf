import Foundation

/// Goodreads and StoryGraph CSV import, parsed on the phone. The recipe is BookMaster's own
/// (`functions/_lib/csv.ts`): RFC 4180 fields, the columns looked up by header name, and each service's shelf
/// names mapped to BookMaster's shelf. The file itself never leaves the phone — only the parsed rows do.
/// Pure Foundation, so it is checked on Linux.
enum BMImport {
    /// The most books an export may hold — BookMaster's own cap (`MAX_IMPORT_ROWS`).
    static let maxRows = 5_000
    /// The size a file may be — BookMaster's web import's own cap (`MAX_IMPORT_BYTES`).
    static let maxBytes = 5 * 1024 * 1024
    /// The longest review BookMaster keeps (`LIMITS.review`); a longer one is cut there, as the web import cuts it.
    static let maxReview = 10_000

    /// Which service's export a file is.
    enum Service: String, Equatable {
        case goodreads
        case storyGraph = "storygraph"
    }

    /// One book parsed from an export — what BookMaster's own parser gives, in the bridge's terms.
    struct Row: Equatable {
        var goodreadsId: String?
        var title: String
        var author: String
        var isbn: String?
        var coverURL: String?
        var totalPages: Int?
        var publishedYear: Int?
        var status: String
        var rating: Int?
        var review: String?
        var startDate: String?
        var finishDate: String?
        var genres: [String]
        var readCount: Int

        /// The row as the bridge's import takes it: BookMaster's column names, nothing that is empty.
        var json: [String: Any] {
            var out: [String: Any] = [
                "title": title,
                "author": author,
                "status": status,
                "genres": genres,
                "read_count": readCount,
            ]
            if let goodreadsId { out["goodreads_id"] = goodreadsId }
            if let isbn { out["isbn"] = isbn }
            if let coverURL { out["cover_url"] = coverURL }
            if let totalPages { out["total_pages"] = totalPages }
            if let publishedYear { out["published_year"] = publishedYear }
            if let rating { out["rating"] = rating }
            if let review { out["review"] = review }
            if let startDate { out["start_date"] = startDate }
            if let finishDate { out["finish_date"] = finishDate }
            return out
        }
    }

    /// A row that could not be used, with why — said to the reader, never imported.
    struct Skipped: Equatable {
        var row: Int
        var reason: String
    }

    struct Parsed: Equatable {
        var service: Service?
        var books: [Row]
        var skipped: [Skipped]
    }

    /// Why an export cannot be imported as it stands — nil when it holds at least one book within BookMaster's cap.
    static func problem(_ parsed: Parsed) -> String? {
        if parsed.books.count > maxRows {
            return "Export too large (\(maxRows) books maximum)"
        }
        if !parsed.books.isEmpty { return nil }
        if let first = parsed.skipped.first {
            return first.row == 1 ? first.reason : "No importable rows found in that file (\(first.reason))."
        }
        return parsed.service == nil ? "That file is empty." : "No importable rows found in that file."
    }

    /// The file's text: UTF-8 (Goodreads writes a BOM, which the parser strips), UTF-16 (an Excel export),
    /// or Latin-1 when there are no NUL bytes to say it is another encoding. Nil for a file that is not text.
    static func text(from data: Data) -> String? {
        let hasBOM = data.count >= 2
            && ((data[data.startIndex] == 0xFF && data[data.startIndex + 1] == 0xFE)
                || (data[data.startIndex] == 0xFE && data[data.startIndex + 1] == 0xFF))
        if hasBOM, let utf16 = String(data: data, encoding: .utf16) { return utf16 }
        if data.contains(0) {
            // NULs are UTF-16's ASCII letters, or a file that is not text at all
            guard data.count % 2 == 0 else { return nil }
            return String(data: data, encoding: .utf16)
        }
        if let utf8 = String(data: data, encoding: .utf8) { return utf8 }
        return String(data: data, encoding: .isoLatin1)
    }

    // MARK: - Reading the file

    /// Split RFC 4180 text into rows of raw cells. A quote opens a quoted field only at the start of one;
    /// elsewhere it is literal text, which keeps Goodreads' `="0439023483"` intact.
    static func parseCsv(_ input: String) -> [[String]] {
        var text = Array(input.utf16)
        if text.first == 0xFEFF { text.removeFirst() }
        var rows: [[String]] = []
        var row: [String] = []
        var cell: [UInt16] = []
        var inQuotes = false
        var i = 0
        while i < text.count {
            let ch = text[i]
            if inQuotes {
                if ch == 0x22 {
                    if i + 1 < text.count, text[i + 1] == 0x22 {
                        cell.append(0x22)
                        i += 1
                    } else {
                        inQuotes = false
                    }
                } else {
                    cell.append(ch)
                }
                i += 1
                continue
            }
            if ch == 0x22, cell.isEmpty {
                inQuotes = true
            } else if ch == 0x2C {
                row.append(String(decoding: cell, as: UTF16.self))
                cell.removeAll(keepingCapacity: true)
            } else if ch == 0x0A || ch == 0x0D {
                if ch == 0x0D, i + 1 < text.count, text[i + 1] == 0x0A { i += 1 }
                row.append(String(decoding: cell, as: UTF16.self))
                cell.removeAll(keepingCapacity: true)
                if row.count > 1 || row[0] != "" { rows.append(row) }
                row.removeAll(keepingCapacity: true)
            } else {
                cell.append(ch)
            }
            i += 1
        }
        if !cell.isEmpty || !row.isEmpty {
            row.append(String(decoding: cell, as: UTF16.self))
            if row.count > 1 || row.first != "" { rows.append(row) }
        }
        return rows
    }

    /// Read a Goodreads or a StoryGraph export, whichever this is — told apart by their headers:
    /// StoryGraph's carry `Read Status` and `Authors`, Goodreads' carry `Author` and `Exclusive Shelf`
    /// (or, in the sample file on its import page, `Shelves`).
    static func parse(_ input: String) -> Parsed {
        let rows = parseCsv(input)
        guard let first = rows.first else { return Parsed(service: nil, books: [], skipped: []) }
        let header = first.map { clean($0).lowercased() }
        func col(_ name: String) -> Int { header.firstIndex(of: name.lowercased()) ?? -1 }
        if col("read status") != -1, col("authors") != -1, col("title") != -1 {
            let report = storyGraph(rows: rows, col: col)
            return Parsed(service: .storyGraph, books: report.books, skipped: report.skipped)
        }
        let report = goodreads(rows: rows, col: col)
        if report.books.isEmpty, report.skipped.first?.row == 1 {
            return Parsed(service: nil, books: [], skipped: [
                Skipped(row: 1, reason: "Not a Goodreads or StoryGraph export — missing Title/Author columns"),
            ])
        }
        return Parsed(service: .goodreads, books: report.books, skipped: report.skipped)
    }

    // MARK: - Goodreads

    private static let goodreadsShelves: [String: String] = [
        "read": "read",
        "currently-reading": "reading",
        "to-read": "want_to_read",
        "abandoned": "abandoned",
        "did-not-finish": "abandoned",
        "dnf": "abandoned",
    ]

    private static func goodreads(rows: [[String]],
                                  col: (String) -> Int) -> (books: [Row], skipped: [Skipped]) {
        let idx = (
            id: col("Book Id"), title: col("Title"), author: col("Author"),
            isbn13: col("ISBN13"), isbn: col("ISBN"),
            rating: col("My Rating"), pages: col("Number of Pages"),
            year: col("Original Publication Year"), yearPublished: col("Year Published"),
            dateRead: col("Date Read"), dateAdded: col("Date Added"),
            shelf: col("Exclusive Shelf") != -1 ? col("Exclusive Shelf") : col("Shelves"),
            shelves: col("Bookshelves"), review: col("My Review"), readCount: col("Read Count")
        )
        if idx.title == -1 || idx.author == -1 {
            return ([], [Skipped(row: 1, reason: "Not a Goodreads export — missing Title/Author columns")])
        }
        var books: [Row] = []
        var skipped: [Skipped] = []
        let at = { (row: [String], i: Int) in cell(row, i) }
        for r in 1..<rows.count {
            let row = rows[r]
            let title = squashed(at(row, idx.title))
            let author = squashed(at(row, idx.author))
            if title.isEmpty || author.isEmpty {
                skipped.append(Skipped(row: r + 1, reason: "Missing title or author"))
                continue
            }
            let shelf = at(row, idx.shelf).lowercased()
            let status = goodreadsShelves[shelf] ?? "want_to_read"
            let stars = toInt(at(row, idx.rating)).flatMap { (1...5).contains($0) ? $0 : nil }
            let parsedCount = toInt(at(row, idx.readCount)) ?? 0
            let readCount = status == "read" ? max(1, parsedCount) : parsedCount
            let finishDate = toDate(at(row, idx.dateRead))
            let addedDate = toDate(at(row, idx.dateAdded))
            // Up next is a list, not a genre — BookMaster's own Goodreads file keeps it as a shelf of that name.
            // Goodreads' export separates shelves with commas, its sample file with spaces; a shelf name has neither.
            let shelves = at(row, idx.shelves).split(whereSeparator: { $0 == "," || $0.isWhitespace }).map(String.init)
                .filter { !$0.isEmpty && goodreadsShelves[$0] == nil && $0 != "up-next" }
            let isbn = nonEmpty(at(row, idx.isbn13)) ?? nonEmpty(at(row, idx.isbn))
            let review = at(row, idx.review)
                .replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: [.regularExpression, .caseInsensitive])
            books.append(Row(
                goodreadsId: nonEmpty(at(row, idx.id)),
                title: title,
                author: author,
                isbn: isbn,
                coverURL: coverFromIsbn(isbn),
                totalPages: toInt(at(row, idx.pages)),
                publishedYear: toInt(at(row, idx.year)) ?? toInt(at(row, idx.yearPublished)),
                status: status,
                rating: stars,
                review: nonEmpty(capped(review, max: maxReview)),
                startDate: status == "read" || status == "reading" ? addedDate : nil,
                finishDate: status == "read" ? finishDate : nil,
                genres: Array(shelves.prefix(5)),
                readCount: readCount
            ))
        }
        return (books, skipped)
    }

    // MARK: - StoryGraph

    private static let storyGraphStatus: [String: String] = [
        "read": "read",
        "currently-reading": "reading",
        // StoryGraph's "paused" is a book still being read, only set down.
        "paused": "reading",
        "to-read": "want_to_read",
        "did-not-finish": "abandoned",
    ]

    private static func storyGraph(rows: [[String]],
                                   col: (String) -> Int) -> (books: [Row], skipped: [Skipped]) {
        let idx = (
            title: col("Title"), authors: col("Authors"), isbn: col("ISBN/UID"),
            status: col("Read Status"), added: col("Date Added"), lastRead: col("Last Date Read"),
            datesRead: col("Dates Read"), readCount: col("Read Count"), rating: col("Star Rating"),
            review: col("Review"), tags: col("Tags")
        )
        var books: [Row] = []
        var skipped: [Skipped] = []
        let at = { (row: [String], i: Int) in cell(row, i) }
        for r in 1..<rows.count {
            let row = rows[r]
            let title = squashed(at(row, idx.title))
            // "Authors" lists everyone on the cover; the first is the one a shelf files under.
            let authors = at(row, idx.authors).split(separator: ",", maxSplits: 1, omittingEmptySubsequences: false)
                .first.map(String.init) ?? ""
            let author = squashed(authors.trimmingCharacters(in: .whitespacesAndNewlines))
            if title.isEmpty || author.isEmpty {
                skipped.append(Skipped(row: r + 1, reason: "Missing title or author"))
                continue
            }
            let status = storyGraphStatus[at(row, idx.status).lowercased()] ?? "want_to_read"
            let dates = datesIn(raw(row, idx.datesRead))
            let finish = toDate(raw(row, idx.lastRead)) ?? dates.last
            // The first day of the first reading; failing that, when it was shelved.
            let start = dates.first ?? toDate(raw(row, idx.added))
            let parsedCount = toInt(raw(row, idx.readCount)) ?? 0
            let readCount = status == "read" ? max(1, parsedCount) : parsedCount
            let isbn = asIsbn(at(row, idx.isbn))
            let tags = at(row, idx.tags).split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            books.append(Row(
                goodreadsId: nil,
                title: title,
                author: author,
                isbn: isbn,
                coverURL: coverFromIsbn(isbn),
                totalPages: nil,
                publishedYear: nil,
                status: status,
                rating: status == "read" ? wholeStars(raw(row, idx.rating)) : nil,
                review: nonEmpty(capped(at(row, idx.review), max: maxReview)),
                startDate: status == "read" || status == "reading" ? start : nil,
                finishDate: status == "read" ? finish : nil,
                genres: Array(tags.prefix(5)),
                readCount: readCount
            ))
        }
        return (books, skipped)
    }

    // MARK: - Cells

    private static func cell(_ row: [String], _ index: Int) -> String {
        guard index >= 0, row.indices.contains(index) else { return "" }
        return clean(row[index])
    }

    private static func raw(_ row: [String], _ index: Int) -> String {
        guard index >= 0, row.indices.contains(index) else { return "" }
        return row[index]
    }

    /// Unwrap Goodreads' `="..."` spreadsheet guard and normalise blanks.
    static func clean(_ value: String?) -> String {
        guard let value, !value.isEmpty else { return "" }
        var trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("=") {
            trimmed.removeFirst()
            if trimmed.count >= 2, trimmed.hasPrefix("\""), trimmed.hasSuffix("\"") {
                trimmed = String(trimmed.dropFirst().dropLast())
            }
        }
        return trimmed.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func nonEmpty(_ text: String) -> String? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    /// A run of literal spaces is never intentional in a name or a title, unlike in a review's line breaks.
    static func squashed(_ text: String) -> String {
        guard text.contains("  ") else { return text }
        var out = ""
        var space = false
        for ch in text {
            if ch == " " {
                if !space { out.append(ch) }
                space = true
            } else {
                out.append(ch)
                space = false
            }
        }
        return out
    }

    /// A whole number, after the commas Goodreads writes in page counts are taken out; nil unless positive.
    static func toInt(_ value: String?) -> Int? {
        let c = clean(value).replacingOccurrences(of: ",", with: "")
        guard let match = c.range(of: #"^[+-]?[0-9]+"#, options: .regularExpression),
              let n = Int(c[match]), n > 0 else { return nil }
        return n
    }

    /// Goodreads dates are `YYYY/MM/DD` (or `YYYY-MM-DD`); normalised to ISO `YYYY-MM-DD`.
    static func toDate(_ value: String?) -> String? {
        let c = clean(value)
        let parts = c.split(omittingEmptySubsequences: false, whereSeparator: { $0 == "/" || $0 == "-" })
            .map(String.init)
        guard parts.count == 3 else { return nil }
        let y = parts[0], mo = parts[1], d = parts[2]
        guard y.count == 4, (1...2).contains(mo.count), (1...2).contains(d.count),
              asciiDigits(y), asciiDigits(mo), asciiDigits(d),
              let year = Int(y), let month = Int(mo), let day = Int(d) else { return nil }
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    /// Every date in a "Dates Read" cell: `2023/05/20-2023/06/01, 2024/01/02-2024/01/09`.
    static func datesIn(_ value: String?) -> [String] {
        let c = clean(value)
        guard !c.isEmpty else { return [] }
        let ns = c as NSString
        var out: [String] = []
        for match in dateRegex.matches(in: c, range: NSRange(location: 0, length: ns.length)) {
            if let d = toDate(ns.substring(with: match.range)) { out.append(d) }
        }
        return out
    }

    private static let dateRegex = try! NSRegularExpression(pattern: #"[0-9]{4}[/-][0-9]{1,2}[/-][0-9]{1,2}"#)

    private static func asciiDigits(_ text: String) -> Bool {
        !text.isEmpty && text.utf16.allSatisfy { $0 >= 0x30 && $0 <= 0x39 }
    }

    /// Only a real ISBN is kept: StoryGraph's `ISBN/UID` column falls back to its own ids.
    static func asIsbn(_ value: String) -> String? {
        let v = String(value.filter { !$0.isWhitespace && $0 != "-" })
        let units = Array(v.utf16)
        guard units.count == 10 || units.count == 13 else { return nil }
        if units.count == 13 {
            return units.allSatisfy { $0 >= 0x30 && $0 <= 0x39 } ? v : nil
        }
        let head = units.dropLast()
        guard head.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }), "0123456789xX".utf16.contains(units[9]) else { return nil }
        return v.uppercased()
    }

    /// The Open Library cover guessed from an ISBN, as BookMaster's own parser guesses it; nil unless an ISBN.
    static func coverFromIsbn(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        let digits = String(raw.filter { !$0.isWhitespace && $0 != "-" })
        let units = Array(digits.utf16)
        let valid = (units.count == 13 && units.allSatisfy { $0 >= 0x30 && $0 <= 0x39 })
            || (units.count == 10 && units.dropLast().allSatisfy { $0 >= 0x30 && $0 <= 0x39 }
                && "0123456789xX".utf16.contains(units[9]))
        return valid ? "https://covers.openlibrary.org/b/isbn/\(digits)-L.jpg?default=false" : nil
    }

    /// StoryGraph has half and quarter stars; the library keeps whole ones. Nearest wins.
    static func wholeStars(_ value: String?) -> Int? {
        guard let n = leadingDouble(clean(value)), n.isFinite, n > 0 else { return nil }
        return min(5, max(1, Int(n.rounded())))
    }

    private static func leadingDouble(_ text: String) -> Double? {
        var out = ""
        var dot = false
        var digit = false
        for (i, ch) in text.enumerated() {
            if ch == "+" || ch == "-" {
                if i == 0 { out.append(ch); continue }
                break
            }
            if let v = ch.asciiValue, v >= 0x30, v <= 0x39 {
                out.append(ch)
                digit = true
                continue
            }
            if ch == ".", !dot { out.append(ch); dot = true; continue }
            break
        }
        return digit ? Double(out) : nil
    }

    /// `text` cut to at most `max` UTF-16 units without splitting a character — BookMaster's own cut.
    static func capped(_ text: String, max: Int) -> String {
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
}
