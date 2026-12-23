import Foundation

/// A book's details edited in Vivarium Reader, carried on to BookMaster's catalogue row (`BMCatalogueEdit`): what counts as
/// a change, what the write is made of, and how two parked edits become one.
func runCatalogueEditChecks() {
    section("Edits carried on to BookMaster")
    func book(_ title: String, _ author: String, pages: Int? = nil, year: String? = nil, isbn: String? = nil) -> Book {
        var b = Book(id: UUID(), title: title, author: author, fileName: "x.epub", fileNames: ["x.epub"], addedAt: Date())
        b.pages = pages
        b.year = year
        b.isbn = isbn
        return b
    }
    let before = book("Dune", "Herbert, Frank", pages: 412, year: "1965", isbn: "9780441172719")

    check("nothing changed, nothing sent", BMCatalogueEdit.changes(from: before, to: before).isEmpty)
    var retitled = before
    retitled.title = "  Dune Messiah "
    let one = BMCatalogueEdit.changes(from: before, to: retitled)
    check("a new title is sent, trimmed, and only that", one.count == 1 && one["title"] as? String == "Dune Messiah", "\(one)")

    var reordered = before
    reordered.author = "Frank Herbert"
    check("the same author in another order is not a change", BMCatalogueEdit.changes(from: before, to: reordered).isEmpty)
    var reauthored = before
    reauthored.author = "Brian Herbert & Kevin J. Anderson"
    check("a new author goes in display order",
          BMCatalogueEdit.changes(from: before, to: reauthored)["author"] as? String == sendableAuthor("Brian Herbert & Kevin J. Anderson"),
          "\(BMCatalogueEdit.changes(from: before, to: reauthored))")
    var unauthored = before
    unauthored.author = "  "
    check("an author cannot be cleared there, so it is not sent", BMCatalogueEdit.changes(from: before, to: unauthored)["author"] == nil)
    var untitled = before
    untitled.title = " "
    check("nor a title", BMCatalogueEdit.changes(from: before, to: untitled)["title"] == nil)

    var facts = before
    facts.pages = 500
    facts.year = "1969"
    facts.isbn = "9780441013593"
    let f = BMCatalogueEdit.changes(from: before, to: facts)
    check("pages, year and ISBN go as the bridge names them",
          f["total_pages"] as? Int == 500 && f["published_year"] as? Int == 1969 && f["isbn"] as? String == "9780441013593", "\(f)")
    var cleared = before
    cleared.pages = nil
    cleared.year = nil
    cleared.isbn = nil
    let c = BMCatalogueEdit.changes(from: before, to: cleared)
    check("clearing them clears them there too", c["total_pages"] is NSNull && c["published_year"] is NSNull && c["isbn"] is NSNull, "\(c)")
    var fuzzy = before
    fuzzy.year = "c. 1965"
    check("a year that is not a number cannot be sent", BMCatalogueEdit.changes(from: before, to: fuzzy)["published_year"] == nil)

    // the blurb and the genres go over too — trimmed, capped and tidied — and are cleared only by clearing them
    var described = before
    described.bookDescription = "  A desert planet.  "
    let blurb = BMCatalogueEdit.changes(from: before, to: described)
    check("a blurb is sent trimmed, and only it", blurb.count == 1 && blurb["description"] as? String == "A desert planet.", "\(blurb)")
    var rewritten = described
    rewritten.bookDescription = "A desert planet, and a worm."
    check("a rewritten blurb goes over as it was written",
          BMCatalogueEdit.changes(from: described, to: rewritten)["description"] as? String == "A desert planet, and a worm.")
    var unblurbed = described
    unblurbed.bookDescription = nil
    check("a cleared blurb is cleared there too", BMCatalogueEdit.changes(from: described, to: unblurbed)["description"] is NSNull)
    var long = before
    long.bookDescription = String(repeating: "x", count: 6_000)
    let capped = BMCatalogueEdit.changes(from: before, to: long)["description"] as? String
    check("a blurb longer than BookMaster takes is capped, not refused", capped?.count == BMCatalogueEdit.maxBlurb, "\(capped?.count ?? -1)")

    var tagged = before
    tagged.genres = [" Science Fiction ", "Classics", "science fiction", ""]
    let genreChange = BMCatalogueEdit.changes(from: before, to: tagged)
    check("genres go as a trimmed list without repeats",
          genreChange.count == 1 && genreChange["genres"] as? [String] == ["Science Fiction", "Classics"], "\(genreChange)")
    var untagged = tagged
    untagged.genres = []
    let clearedGenres = BMCatalogueEdit.changes(from: tagged, to: untagged)
    check("clearing the genres clears them there too", clearedGenres["genres"] as? [String] == [], "\(clearedGenres)")
    check("the field typed in Edit Details reads commas and semicolons",
          BMCatalogueEdit.typed("Fantasy, Science Fiction; fantasy, ") == ["Fantasy", "Science Fiction"]
          && BMCatalogueEdit.typed("  ") == [])

    // the write: the change laid over the row as BookMaster has it
    let row: [String: Any] = [
        "id": "b1", "title": "Dune (BookMaster's own)", "author": "Frank Herbert", "total_pages": 412, "published_year": 1965,
        "isbn": "9780441172719", "genres": "[\"Science Fiction\",\"Classics\"]",
        "description": "BookMaster's own blurb.",
        "cover_url": "https://covers.openlibrary.org/b/id/1-L.jpg",
    ]
    let w = BMCatalogueEdit.merged(["total_pages": 500], onto: row)
    check("a field the reader did not touch keeps BookMaster's value", w?["title"] as? String == "Dune (BookMaster's own)"
          && w?["author"] as? String == "Frank Herbert" && w?["published_year"] as? Int == 1965 && w?["isbn"] as? String == "9780441172719", "\(String(describing: w))")
    check("the change is laid over it", w?["total_pages"] as? Int == 500 && w?["book_id"] as? String == "b1")
    check("its genres are sent back, or the write would clear them", w?["genres"] as? [String] == ["Science Fiction", "Classics"], "\(String(describing: w?["genres"]))")
    check("…and its blurb", w?["description"] as? String == "BookMaster's own blurb.", "\(String(describing: w?["description"]))")
    check("…and its cover link", w?["cover_url"] as? String == "https://covers.openlibrary.org/b/id/1-L.jpg")
    let blurbed = BMCatalogueEdit.merged(["description": "A new blurb.", "genres": ["Fantasy"]], onto: row)
    check("a blurb and genres the reader changed go over",
          blurbed?["description"] as? String == "A new blurb." && blurbed?["genres"] as? [String] == ["Fantasy"],
          "\(String(describing: blurbed))")
    let unblurbed2 = BMCatalogueEdit.merged(["description": NSNull()], onto: row)
    check("a cleared blurb is cleared in the write", unblurbed2?["description"] is NSNull
          && unblurbed2?["genres"] as? [String] == ["Science Fiction", "Classics"], "\(String(describing: unblurbed2))")
    let cleaned2 = BMCatalogueEdit.merged(["isbn": NSNull(), "published_year": NSNull()], onto: row)
    check("a cleared fact is cleared in the write", cleaned2?["isbn"] is NSNull && cleaned2?["published_year"] is NSNull)
    check("genres read as a list too", BMCatalogueEdit.genres(["A", " B ", 3, ""]) == ["A", "B"])
    check("a link of plain http is upgraded; one that is neither is not sent",
          BMCatalogueEdit.coverLink("http://books.google.com/x.jpg") as? String == "https://books.google.com/x.jpg"
          && BMCatalogueEdit.coverLink("/api/covers/b1") is NSNull && BMCatalogueEdit.coverLink(NSNull()) is NSNull)
    check("a row with no author cannot be written", BMCatalogueEdit.merged([:], onto: ["id": "b1", "title": "X"]) == nil)
    check("…nor one that names no book", BMCatalogueEdit.merged(["title": "X", "author": "Y"], onto: [:]) == nil)

    // two edits parked while offline are one
    func body(_ pin: String, _ set: [String: Any], user: String = "pengu") -> Data {
        try! JSONSerialization.data(withJSONObject: ["username": user, "user_book_id": pin, "set": set])
    }
    check("edits to one row are the same row", BMCatalogueEdit.sameRow(body("ub1", ["title": "A"]), body("ub1", ["total_pages": 3])))
    check("edits to another row, or another reader's, are not",
          !BMCatalogueEdit.sameRow(body("ub1", [:]), body("ub2", [:])) && !BMCatalogueEdit.sameRow(body("ub1", [:]), body("ub1", [:], user: "kristenkrae")))
    let merged = BMCatalogueEdit.merging(older: body("ub1", ["title": "A", "total_pages": 300]),
                                        newer: body("ub1", ["title": "B", "isbn": "9780441172719"]))
    let set = ((try? JSONSerialization.jsonObject(with: merged)) as? [String: Any])?["set"] as? [String: Any]
    check("parked edits become one, the later change winning field by field",
          set?["title"] as? String == "B" && set?["total_pages"] as? Int == 300 && set?["isbn"] as? String == "9780441172719", "\(String(describing: set))")

    // a BookMaster shelf row edited from its page: the same rules, read off the row, and the copy's own
    let shelfRow = BMShelfRow(userBookId: "ub1", bookId: "b1", title: "Dune", author: "Frank Herbert",
                              status: "reading", percent: 25, currentPage: 100, format: "audio",
                              audioMinutes: 720, totalPages: 400, isbn: "9780441172719", publishedYear: 1965,
                              description: "A desert planet.", genres: ["Science Fiction"])
    let fromRow = BMCatalogueEdit.details(shelfRow)
    check("a shelf row’s details read as the page has them",
          fromRow.title == "Dune" && fromRow.author == "Frank Herbert" && fromRow.pages == 400
              && fromRow.year == "1965" && fromRow.isbn == "9780441172719"
              && fromRow.description == "A desert planet." && fromRow.genres == ["Science Fiction"],
          "\(fromRow)")
    var editedRow = fromRow
    editedRow.title = "Dune Messiah"
    editedRow.pages = 500
    editedRow.isbn = nil
    editedRow.genres = ["Science Fiction", "Classics", "science fiction"]
    let rowChanges = BMCatalogueEdit.changes(from: fromRow, to: editedRow)
    check("a field left alone keeps its value; the changed ones go as Book Info sends them",
          rowChanges.count == 4 && rowChanges["title"] as? String == "Dune Messiah"
              && rowChanges["total_pages"] as? Int == 500 && rowChanges["isbn"] is NSNull
              && rowChanges["genres"] as? [String] == ["Science Fiction", "Classics"], "\(rowChanges)")
    var clearedRow = fromRow
    clearedRow.year = nil
    clearedRow.description = nil
    let clearedRowChanges = BMCatalogueEdit.changes(from: fromRow, to: clearedRow)
    check("a cleared year and blurb are cleared there too",
          clearedRowChanges.count == 2 && clearedRowChanges["published_year"] is NSNull
              && clearedRowChanges["description"] is NSNull, "\(clearedRowChanges)")
    var bare = shelfRow
    bare.genres = nil
    bare.description = nil
    bare.isbn = nil
    bare.publishedYear = nil
    bare.totalPages = nil
    let catalogue: BMCatalogue? = try? JSONDecoder().decode(BMCatalogue.self, from: Data(#"""
        {"id":"b1","title":"Dune","author":"Frank Herbert","description":"From the catalogue.","total_pages":412,
         "published_year":1965,"open_library_id":"OL1W","isbn":"9780441172719","genres":["Science Fiction"]}
        """#.utf8))
    let fromBare = catalogue.map { BMCatalogueEdit.details(bare, catalogue: $0) }
    check("a row without its own facts reads the catalogue behind it",
          fromBare?.pages == 412 && fromBare?.year == "1965" && fromBare?.isbn == "9780441172719"
              && fromBare?.description == "From the catalogue." && fromBare?.genres == ["Science Fiction"],
          "\(String(describing: fromBare))")

    // the copy's own facts — its format and an audiobook's length — through the shelf route
    let copy = BMCatalogueEdit.copy(shelfRow)
    check("a copy reads as an audiobook with its length", copy.format == "audio" && copy.audioMinutes == 720)
    let ebookRow = BMShelfRow(userBookId: "ub2", bookId: "b2", title: "Dune", author: "Frank Herbert",
                              status: "reading")
    let ebookCopy = BMCatalogueEdit.copy(ebookRow)
    check("a copy with no format reads as an ebook with no length",
          ebookCopy.format == "ebook" && ebookCopy.audioMinutes == nil)
    var longer = copy
    longer.audioMinutes = 600
    let lengthChange = BMCatalogueEdit.copyChanges(from: copy, to: longer)
    check("a new length is sent in minutes, and only it",
          lengthChange.count == 1 && lengthChange["audio_minutes"] as? Int == 600, "\(lengthChange)")
    var clearedLength = copy
    clearedLength.audioMinutes = nil
    let clearedAudio = BMCatalogueEdit.copyChanges(from: copy, to: clearedLength)
    check("a cleared length is sent as null, back to percent",
          clearedAudio.count == 1 && clearedAudio["audio_minutes"] is NSNull, "\(clearedAudio)")
    var ebookEdit = copy
    ebookEdit.format = "ebook"
    let toEbook = BMCatalogueEdit.copyChanges(from: copy, to: ebookEdit)
    check("moving to an ebook sends the format alone — the length is left as BookMaster has it",
          toEbook.count == 1 && toEbook["format"] as? String == "ebook", "\(toEbook)")
    check("nothing changed on the copy, nothing sent",
          BMCatalogueEdit.copyChanges(from: copy, to: copy).isEmpty)
    func readLength(_ text: String) -> String {
        guard let parsed = BMCatalogueEdit.audioLength(text) else { return "not a length" }
        return parsed.map(String.init) ?? "none"
    }
    check("a length is read as typed: a clock, hours and minutes, or whole minutes",
          readLength("10:05") == "605" && readLength("10h 5m") == "605" && readLength("605") == "605"
              && readLength("  ") == "none" && readLength("soon") == "not a length"
              && readLength("0") == "not a length" && readLength("6001") == "not a length",
          readLength("10:05"))

    // a book added by hand: the same tidying as any edit, and a blank title or author refused
    let handmade = BMCatalogueEdit.Details(
        title: "  Dune  ", author: "Herbert, Frank", pages: 412, year: "1965", isbn: "978-0-441-17271-9",
        description: "  A desert planet.  ", genres: ["Science Fiction", "Classics", "science fiction", ""])
    let made = BMCatalogueEdit.handmade(handmade)
    check("a book added by hand goes with its title and author trimmed, the author in display order",
          made?.title == "Dune" && made?.author == "Frank Herbert" && made?.userBookId == nil
              && made?.openLibraryId == nil, "\(String(describing: made))")
    check("…its pages, year, ISBN, blurb and genres tidy as every edit tidies them",
          made?.totalPages == 412 && made?.publishedYear == 1965 && made?.isbn == "9780441172719"
              && made?.bookDescription == "A desert planet."
              && made?.genres == ["Science Fiction", "Classics"], "\(String(describing: made))")
    var quiet = handmade
    quiet.title = "  "
    check("a blank title is refused", BMCatalogueEdit.handmade(quiet) == nil)
    quiet = handmade
    quiet.author = " "
    check("a blank author is refused", BMCatalogueEdit.handmade(quiet) == nil)
    var sparse = handmade
    sparse.pages = 0
    sparse.year = "c. 1965"
    sparse.isbn = "not an isbn"
    sparse.description = "   "
    sparse.genres = []
    let bareMade = BMCatalogueEdit.handmade(sparse)
    check("what cannot be read is left off, not sent as junk",
          bareMade?.totalPages == nil && bareMade?.publishedYear == nil && bareMade?.isbn == nil
              && bareMade?.bookDescription == nil && bareMade?.genres == nil,
          "\(String(describing: bareMade))")
}
