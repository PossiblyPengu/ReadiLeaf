import Foundation

// Checks for the BookMaster shelf the app shows: which rows are not on this iPhone, how they group, and
// that a cached row still reads. No servers needed.

private func row(_ id: String, _ title: String, _ author: String?, _ status: String, upNext: Int? = nil,
                 format: String? = nil, isbn: String? = nil, ol: String? = nil, cover: String? = nil) -> BMShelfRow {
    BMShelfRow(userBookId: id, bookId: "b" + id, title: title, author: author, status: status, rating: nil,
               upNext: upNext, percent: nil, format: format, totalPages: nil, openLibraryId: ol, isbn: isbn,
               publishedYear: nil, description: nil, coverUrl: cover, finishDate: nil, updatedAt: nil)
}

@MainActor
func runShelfChecks() {
    section("The BookMaster shelf inside the app")
    var dune = Book(id: UUID(), title: "Dune", author: "Frank Herbert", fileName: "d.epub", fileNames: ["d.epub"], addedAt: Date())
    var pinned = Book(id: UUID(), title: "A file called something else", author: "", fileName: "p.epub", fileNames: ["p.epub"], addedAt: Date())
    pinned.bookmasterId = "ub-pin"
    dune.bookmasterId = nil
    var renamed = dune
    renamed.title = "An edited title"
    renamed.author = "An edited author"
    renamed.openLibraryId = "OL123M"
    check("Open Library identity matches despite edited metadata", BMShelf.match(renamed, in: [row("ol", "Dune", "Frank Herbert", "read", ol: "OL123M")])?.userBookId == "ol")
    renamed.openLibraryId = nil
    renamed.isbn = "ISBN 0-441-17271-7"
    check("ISBN-10 matches the equivalent ISBN-13", BMShelf.match(renamed, in: [row("isbn", "Dune", "Frank Herbert", "read", isbn: "978-0-441-17271-9")])?.userBookId == "isbn")
    renamed.isbn = "9780441172710"
    check("invalid ISBN does not claim another shelf row", BMShelf.match(renamed, in: [row("isbn", "Dune", "Frank Herbert", "read", isbn: "9780441172719")]) == nil)
    // a title alone is not the book: the jacket and the pin a match brings would be another book's
    check("a name with no author does not claim a row's book by its title",
          BMShelf.match(title: "Dune", author: "", isbn: nil, openLibraryId: nil,
                        in: [row("ub-dune", "Dune", "Frank Herbert", "reading")]) == nil)
    check("…nor does a row with no author claim a name that has one",
          BMShelf.match(title: "Dune", author: "Frank Herbert", isbn: nil, openLibraryId: nil,
                        in: [row("ub-anon", "Dune", nil, "reading")]) == nil)
    check("a title and an agreeing author still find the book",
          BMShelf.match(title: "Dune", author: "F. Herbert", isbn: nil, openLibraryId: nil,
                        in: [row("ub-dune", "Dune (Dune Chronicles, #1)", "Frank Herbert", "reading")])?.userBookId == "ub-dune")
    check("ISBN canonicalization preserves X checksums", ISBN.canonical("080442957X") == "9780804429573")
    let rows = [
        row("ub-dune", "Dune (Dune Chronicles, #1)", "Frank Herbert", "reading"),
        row("ub-pin", "Hyperion", "Dan Simmons", "reading"),
        row("ub-emma", "Emma", "Jane Austen", "want_to_read", upNext: 2),
        row("ub-persuasion", "Persuasion", "Jane Austen", "want_to_read", upNext: 1),
        row("ub-mock", "Mockingjay", "Suzanne Collins", "read"),
        row("ub-odd", "Walden", "Thoreau", "dnf"),
    ]
    let missing = BMShelf.missing(from: rows, on: [dune, pinned])
    check("a shelf row is on this iPhone when a book matches it by title and author, or is pinned to it",
          Set(missing.map(\.userBookId)) == ["ub-emma", "ub-persuasion", "ub-mock", "ub-odd"], "\(missing.map(\.userBookId))")
    check("with no books on the iPhone every row is missing, and with every book there none", BMShelf.missing(from: rows, on: []).count == rows.count
          && BMShelf.missing(from: [], on: [dune]).isEmpty)

    let groups = BMShelf.groups(missing)
    check("groups run Up next, Reading, Want to read, Finished, Other — and empty ones are left out",
          groups.map(\.title) == ["Up next", "Finished", "Other"], "\(groups.map(\.title))")
    check("Up next keeps BookMaster's own order", groups.first?.rows.map(\.userBookId) == ["ub-persuasion", "ub-emma"])
    check("a row that is up next is not also listed under its status",
          !groups.contains { $0.title == "Want to Read" })
    check("every row is in exactly one group", groups.flatMap(\.rows).count == missing.count)
    check("statuses read as people say them", BMShelf.label(forStatus: "want_to_read") == "Want to Read"
          && BMShelf.label(forStatus: "abandoned") == "Abandoned" && BMShelf.label(forStatus: "dnf") == "Abandoned"
          && BMShelf.label(forStatus: "on_hold") == "On Hold")

    check("a jacket comes from the ISBN, else the Open Library id, else none — big first, medium behind",
          row("a", "T", nil, "read", isbn: "9780441172719").coverURL?.absoluteString.contains("/isbn/9780441172719-L.jpg") == true
          && row("a", "T", nil, "read", isbn: "9780441172719").coverURLs[1].absoluteString.contains("/isbn/9780441172719-M.jpg")
          && row("b", "T", nil, "read", ol: "OL123M").coverURL?.absoluteString.contains("/olid/OL123M-L.jpg") == true
          && row("c", "T", nil, "read").coverURL == nil)
    check("an ISBN with hyphens or spaces still finds a jacket, and a junk one does not",
          row("a", "T", nil, "read", isbn: "978-0-441-17271-9").coverURL?.absoluteString.contains("/isbn/9780441172719-L") == true
          && row("b", "T", nil, "read", isbn: "n/a").coverURL == nil)
    check("a stored cover leads the guesses",
          row("a", "T", nil, "read", isbn: "9780441172719", cover: "https://x.example/c.jpg").coverURLs.first?.absoluteString == "https://x.example/c.jpg")

    // the shelf is cached as JSON: a row cached by an earlier build (without the newer fields) still reads
    let old = Data(#"[{"userBookId":"u","bookId":"b","title":"Old","status":"reading"}]"#.utf8)
    let decoded = try? JSONDecoder().decode([BMShelfRow].self, from: old)
    check("a cached row without the newer fields still reads", decoded?.first?.title == "Old" && decoded?.first?.format == nil)
    let round = (try? JSONEncoder().encode(rows)).flatMap { try? JSONDecoder().decode([BMShelfRow].self, from: $0) }
    check("the shelf round-trips through its cache", round == rows)

    section("Selecting shelf rows in bulk")
    let shelf = [
        row("s1", "Dune", "Frank Herbert", "reading"),
        row("s2", "Emma", "Jane Austen", "want_to_read"),
        row("s3", "Mockingjay", "Suzanne Collins", "read"),
    ]
    check("Select All shown ticks every row in view, and turns into Clear once every one is ticked",
          BMShelfSelect.pins(shelf) == ["s1", "s2", "s3"]
          && BMShelfSelect.allShown(["s1", "s2", "s3"], of: shelf)
          && BMShelfSelect.all(["s1", "s2", "s3"], of: shelf).isEmpty)
    check("from nothing Select All shown takes every row in view; with one unticked it takes them all again",
          BMShelfSelect.all([], of: shelf) == ["s1", "s2", "s3"]
          && !BMShelfSelect.allShown(["s1"], of: shelf)
          && BMShelfSelect.all(["s1"], of: shelf) == ["s1", "s2", "s3"])
    check("an empty shelf is never all shown, and Select All shown on it ticks nothing",
          !BMShelfSelect.allShown([], of: []) && BMShelfSelect.all([], of: []).isEmpty)
    check("one row ticked or unticked leaves the others as they are",
          BMShelfSelect.toggle("s2", in: ["s1"]) == ["s1", "s2"]
          && BMShelfSelect.toggle("s1", in: ["s1", "s2"]) == ["s2"])
    check("a batch acts on the ticked rows it shows, in the shelf's order, and never on a tick out of sight",
          BMShelfSelect.picked(["s3", "ghost"], from: shelf).map(\.userBookId) == ["s3"]
          && BMShelfSelect.picked(["s3", "s1"], from: shelf).map(\.userBookId) == ["s1", "s3"]
          && BMShelfSelect.picked(["ghost"], from: shelf).isEmpty)
    check("the shelves a batch can move to leave out a shelf every ticked row is already on",
          BMShelfSelect.shelves(for: BMShelfSelect.picked(["s1"], from: shelf))
            == [.wantToRead, .read, .abandoned]
          && BMShelfSelect.shelves(for: BMShelfSelect.picked(["s1", "s2"], from: shelf))
            == BMShelfStatus.allCases
          && BMShelfSelect.shelves(for: [row("s4", "Walden", "Thoreau", "abandoned")])
            == [.wantToRead, .reading, .read])
    let scope = BMShelfSelect.Scope(filter: .all, order: .recent, query: "")
    check("a change of search, filter or order is another scope, which clears the ticks",
          scope == BMShelfSelect.Scope(filter: .all, order: .recent, query: "")
          && scope != BMShelfSelect.Scope(filter: .reading, order: .recent, query: "")
          && scope != BMShelfSelect.Scope(filter: .all, order: .title, query: "")
          && scope != BMShelfSelect.Scope(filter: .all, order: .recent, query: "dune"))

    section("Filling in the covers the shelf lacks")
    let covers = [
        row("c1", "Dune", "Frank Herbert", "reading"),
        row("c2", "Emma", "Jane Austen", "read", cover: "https://bookmaster.pages.dev/api/covers/c2.jpg"),
        row("c3", "Walden", "Henry David Thoreau", "want_to_read"),
    ]
    check("a row is bare when BookMaster holds no cover for it, and one with a cover is left alone",
          BMCoverFill.bare(covers).map(\.userBookId) == ["c1", "c3"])
    check("a blank cover address is no jacket either",
          BMCoverFill.bare([row("c4", "Piranesi", "Susanna Clarke", "reading", cover: "  ")]).map(\.userBookId) == ["c4"])
    check("Fill In Missing Covers is offered only while linked and some row has no jacket",
          BMCoverFill.offered(covers, linked: true)
          && !BMCoverFill.offered(covers, linked: false)
          && !BMCoverFill.offered([covers[1]], linked: true)
          && !BMCoverFill.offered([], linked: true))
    let pushRef = BMCoverFill.ref(covers[0])
    check("a cover push names the row's own book: its pin, title and author",
          pushRef.userBookId == "c1" && pushRef.title == "Dune" && pushRef.author == "Frank Herbert")
    let anonymous = BMCoverFill.ref(row("c5", "Dune", nil, "reading", isbn: "9780441172719", ol: "OL123M"))
    check("…an anonymous row still names its pin, with no author, its ISBN and work id",
          anonymous.userBookId == "c5" && anonymous.author == "" && anonymous.isbn == "9780441172719"
          && anonymous.openLibraryId == "OL123M")
    check("the page says how many covers were filled",
          BMCoverFill.said(filled: 3, total: 3) == "Filled 3 covers."
          && BMCoverFill.said(filled: 1, total: 1) == "Filled 1 cover."
          && BMCoverFill.said(filled: 2, total: 5) == "Filled 2 of 5 covers.")
    check("and, when none were, that no cover turned up",
          BMCoverFill.said(filled: 0, total: 1) == "No cover turned up for that book."
          && BMCoverFill.said(filled: 0, total: 4) == "No covers turned up for those books.")
    check("a run that stopped says why, keeping what went through before it counted",
          BMCoverFill.said(filled: 0, total: 3, stopped: "Couldn’t reach BookMaster. Check the connection and try again.")
            == "Couldn’t reach BookMaster. Check the connection and try again."
          && BMCoverFill.said(filled: 2, total: 5, stopped: "Couldn’t send the cover for “Dune”.")
            == "Filled 2 of 5 covers: Couldn’t send the cover for “Dune”."
          && BMCoverFill.said(filled: 1, total: 3, stopped: "Couldn’t send the cover for “Walden”.")
            == "Filled 1 of 3 covers: Couldn’t send the cover for “Walden”.")

    section("The series a book's page shows")
    var filed = row("s1", "Dune", "Frank Herbert", "reading")
    filed.seriesId = "ser-1"
    filed.seriesName = "Dune Chronicles"
    filed.seriesPosition = 1
    check("a row BookMaster filed in a series names the series, its place and the id its page opens by",
          BMBookSeries.filing(filed) == BMBookSeries.Filing(name: "Dune Chronicles", place: "No. 1", id: "ser-1"))
    check("a book in no series shows no row", BMBookSeries.filing(row("s2", "Emma", "Jane Austen", "read")) == nil)
    var unnamed = row("s3", "Walden", "Henry David Thoreau", "read")
    unnamed.seriesId = "ser-2"
    unnamed.seriesName = "   "
    check("a row whose series has no name is a book in no series", BMBookSeries.filing(unnamed) == nil)
    var named = row("s4", "Piranesi", "Susanna Clarke", "reading")
    named.seriesName = "  The Folio  "
    named.seriesPosition = 2.5
    let unlinked = BMBookSeries.filing(named)
    check("a row with a name but no series id is said without the id a link opens by",
          unlinked?.name == "The Folio" && unlinked?.place == "No. 2.5" && unlinked?.id == nil)
    var blankId = filed
    blankId.seriesId = "  "
    check("…and a blank series id is no id", BMBookSeries.filing(blankId)?.id == nil)
    var noPlace = filed
    noPlace.seriesPosition = nil
    check("a filed row with no place still names its series and opens its page",
          BMBookSeries.filing(noPlace)?.name == "Dune Chronicles" && BMBookSeries.filing(noPlace)?.place == nil
          && BMBookSeries.filing(noPlace)?.id == "ser-1")
    check("the place is worded as the Series page words it, a half number kept as it is",
          BMBookSeries.place(2) == "No. 2" && BMBookSeries.place(2.5) == "No. 2.5"
          && BMBookSeries.place(12) == "No. 12")
    check("a place that cannot be one says nothing",
          BMBookSeries.place(nil) == nil && BMBookSeries.place(0) == nil && BMBookSeries.place(-1) == nil
          && BMBookSeries.place(Double.nan) == nil && BMBookSeries.place(Double.infinity) == nil)
}
