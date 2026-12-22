import Foundation

// Checks for BookMaster's Goodreads and StoryGraph import, parsed on the phone: the CSV reader, the columns
// and shelf names of both services, the rows the bridge receives, and the bridge's preview and import answers.

@MainActor
func runImportChecks() {
    section("Goodreads and StoryGraph import")

    // ---- the CSV reader
    check("CSV: plain rows", BMImport.parseCsv("a,b,c\n1,2,3") == [["a", "b", "c"], ["1", "2", "3"]])
    check("CSV: commas inside quoted fields",
          BMImport.parseCsv("title,author\n\"Hitchhiker's Guide, The\",Adams")
              == [["title", "author"], ["Hitchhiker's Guide, The", "Adams"]])
    check("CSV: doubled quotes are unescaped",
          BMImport.parseCsv("review\n\"She said \"\"hello\"\" twice\"")
              == [["review"], ["She said \"hello\" twice"]])
    check("CSV: newlines inside quoted fields",
          BMImport.parseCsv("review\n\"line one\nline two\"") == [["review"], ["line one\nline two"]])
    check("CSV: CRLF line endings", BMImport.parseCsv("a,b\r\n1,2") == [["a", "b"], ["1", "2"]])
    check("CSV: a UTF-8 BOM is stripped from the first header",
          BMImport.parseCsv("\u{FEFF}Book Id,Title")[0] == ["Book Id", "Title"])
    check("CSV: empty cells are kept", BMImport.parseCsv("a,b,c\n1,,3") == [["a", "b", "c"], ["1", "", "3"]])
    check("CSV: blank lines between records are ignored",
          BMImport.parseCsv("a\n1\n\n2") == [["a"], ["1"], ["2"]])
    check("CSV: nothing for an empty file", BMImport.parseCsv("").isEmpty)

    // ---- Goodreads
    let header = "Book Id,Title,Author,Author l-f,Additional Authors,ISBN,ISBN13,My Rating," +
        "Average Rating,Publisher,Binding,Number of Pages,Year Published," +
        "Original Publication Year,Date Read,Date Added,Bookshelves," +
        "Bookshelves with positions,Exclusive Shelf,My Review,Spoiler,Private Notes," +
        "Read Count,Owned Copies"
    let columns = header.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
    func row(_ cells: [String: String]) -> String {
        columns.map { cells[$0] ?? "" }.joined(separator: ",")
    }

    let finished = [header, row([
        "Book Id": "375802", "Title": "Ender’s Game", "Author": "Orson Scott Card",
        "ISBN13": "=\"9780812550702\"", "My Rating": "5", "Number of Pages": "324",
        "Original Publication Year": "1985", "Date Read": "2024/03/15", "Date Added": "2024/03/01",
        "Exclusive Shelf": "read",
    ])].joined(separator: "\n")
    let finishedParsed = BMImport.parse(finished)
    if let book = finishedParsed.books.first {
        check("Goodreads: a finished book is read with its rating, pages, year and dates",
              finishedParsed.service == .goodreads && finishedParsed.books.count == 1
                  && finishedParsed.skipped.isEmpty && book.goodreadsId == "375802"
                  && book.title == "Ender’s Game" && book.author == "Orson Scott Card"
                  && book.isbn == "9780812550702" && book.totalPages == 324 && book.publishedYear == 1985
                  && book.status == "read" && book.rating == 5
                  && book.finishDate == "2024-03-15" && book.startDate == "2024-03-01", "\(book)")
    } else { check("Goodreads: a finished book is read", false) }

    let spaced = [header, row([
        "Title": "The  Library at Mount Char", "Author": "Scott  Hawkins", "My Review": "Loved  it",
    ])].joined(separator: "\n")
    if let book = BMImport.parse(spaced).books.first {
        check("Goodreads: doubled spaces are squashed in a name, a title's own review left alone",
              book.title == "The Library at Mount Char" && book.author == "Scott Hawkins"
                  && book.review == "Loved  it", "\(book)")
    } else { check("Goodreads: the doubled-space row is read", false) }

    let shelves = [header,
                   row(["Title": "A", "Author": "X", "Exclusive Shelf": "read"]),
                   row(["Title": "B", "Author": "X", "Exclusive Shelf": "currently-reading"]),
                   row(["Title": "C", "Author": "X", "Exclusive Shelf": "to-read"]),
                   row(["Title": "D", "Author": "X", "Exclusive Shelf": "something-custom"]),
                   row(["Title": "E", "Author": "X", "Exclusive Shelf": "abandoned"])].joined(separator: "\n")
    check("Goodreads: each exclusive shelf maps to BookMaster's shelf, an unknown one to Want to read",
          BMImport.parse(shelves).books.map(\.status) == ["read", "reading", "want_to_read", "want_to_read", "abandoned"])

    let custom = [header, row(["Title": "A", "Author": "X", "Bookshelves": "\"constructor, tostring\"",
                               "Exclusive Shelf": "constructor"])].joined(separator: "\n")
    if let book = BMImport.parse(custom).books.first {
        check("Goodreads: a shelf named after something every object inherits is a custom one",
              book.status == "want_to_read" && book.genres == ["constructor", "tostring"], "\(book.genres)")
    } else { check("Goodreads: the custom shelf row is read", false) }

    let zero = [header, row(["Title": "A", "Author": "X", "My Rating": "0", "Exclusive Shelf": "read"])]
        .joined(separator: "\n")
    check("Goodreads: a 0 rating is unrated, not one star", BMImport.parse(zero).books.first?.rating == nil)

    let unfinished = [header, row(["Title": "A", "Author": "X", "Date Read": "2024/01/01",
                                   "Exclusive Shelf": "to-read"])].joined(separator: "\n")
    check("Goodreads: an unfinished book has no finish date", BMImport.parse(unfinished).books.first?.finishDate == nil)

    let tags = [header, row(["Title": "A", "Author": "X", "Bookshelves": "\"sci-fi, favourites, to-read\"",
                             "Exclusive Shelf": "read"])].joined(separator: "\n")
    check("Goodreads: custom shelves are genres, the status shelves and Up next left out",
          BMImport.parse(tags).books.first?.genres == ["sci-fi", "favourites"])

    let brief = [header,
                 row(["Title": "", "Author": "X", "Exclusive Shelf": "read"]),
                 row(["Title": "Good", "Author": "X", "Exclusive Shelf": "read"])].joined(separator: "\n")
    let briefParsed = BMImport.parse(brief)
    check("Goodreads: a row missing its title or author is skipped, with the row named",
          briefParsed.books.map(\.title) == ["Good"] && briefParsed.skipped == [BMImport.Skipped(row: 2, reason: "Missing title or author")])
    check("Goodreads: a file that is not an export names both services",
          BMImport.parse("name,email\nAda,ada@example.com").service == nil
              && BMImport.parse("name,email\nAda,ada@example.com").skipped.first?.reason
                  == "Not a Goodreads or StoryGraph export — missing Title/Author columns")
    check("Goodreads: columns are found by name, not by position",
          BMImport.parse("Author,Title,Exclusive Shelf\nLe Guin,The Dispossessed,read").books.first.map {
              $0.title == "The Dispossessed" && $0.author == "Le Guin" && $0.status == "read"
          } ?? false)

    let reads = [header,
                 row(["Title": "A", "Author": "X", "Exclusive Shelf": "read", "Read Count": "3"]),
                 row(["Title": "B", "Author": "X", "Exclusive Shelf": "read", "Read Count": "0"]),
                 row(["Title": "C", "Author": "X", "Exclusive Shelf": "to-read"]),
                 row(["Title": "D", "Author": "X", "Exclusive Shelf": "currently-reading"])].joined(separator: "\n")
    check("Goodreads: Read Count carries through, a finished book is at least once, unfinished books stay 0",
          BMImport.parse(reads).books.map(\.readCount) == [3, 1, 0, 0])

    let sample = [
        "Title, Author, ISBN, My Rating, Average Rating, Publisher, Binding, Year Published, Original Publication Year, Date Read, Date Added,Shelves, Bookshelves, My Review",
        "memoirs of a geisha, arthur golden,99498189,4,4, vintage, paperback,2005,2005, , 2007-02-14,to-read, fiction,",
        "Blink: The Power of Thinking Without Thinking, Malcolm Gladwell,316172324,3,4.17, Little Brown and Company, Hardcover,2005,2005, , 2007-02-14,, nonfiction marketing,This will override my last review.",
        "Power of One, Bryce Courtenay, 034541005X,5,5, Ballantine Books, Paperback,1996,1996, , 2007-02-14,currently-reading, fiction,",
        "Dune (Dune Chronicles Book 1), Frank Herbert,441172717,5,4.55, Ace, Paperback,1990,1977, , 2007-02-14,currently-reading, fiction scifi,",
    ].joined(separator: "\r\n")
    let sampleParsed = BMImport.parse(sample)
    check("Goodreads: the sample file on its import page reads every book — Shelves for its shelf, Bookshelves for its genres",
          sampleParsed.skipped.isEmpty
              && sampleParsed.books.map(\.title) == ["memoirs of a geisha", "Blink: The Power of Thinking Without Thinking",
                                                      "Power of One", "Dune (Dune Chronicles Book 1)"]
              && sampleParsed.books.map(\.status) == ["want_to_read", "want_to_read", "reading", "reading"]
              && sampleParsed.books.map(\.genres) == [["fiction"], ["nonfiction", "marketing"], ["fiction"], ["fiction", "scifi"]]
              && sampleParsed.books[2].isbn == "034541005X" && sampleParsed.books[2].rating == 5
              && sampleParsed.books[2].publishedYear == 1996 && sampleParsed.books[2].startDate == "2007-02-14"
              && sampleParsed.books[1].review == "This will override my last review.")
    let sampleDone = [
        sample.split(separator: "\r\n")[0],
        "Dune, Frank Herbert,441172717,5,4.55, Ace, Paperback,1990,1977, 2026-03-10, 2024-01-01,read, scifi,",
    ].joined(separator: "\r\n")
    if let book = BMImport.parse(sampleDone).books.first {
        check("Goodreads: a finished book on the read shelf takes its Date Read and counts once",
              book.status == "read" && book.finishDate == "2026-03-10" && book.readCount == 1)
    } else { check("Goodreads: the finished sample row is read", false) }

    func cover(_ cells: [String: String]) -> String? {
        BMImport.parse([header, row(["Title": "A", "Author": "X"].merging(cells) { a, _ in a })].joined(separator: "\n"))
            .books.first?.coverURL
    }
    check("Goodreads: a cover is guessed from the ISBN, ISBN13 first and ISBN-10 next, hyphens accepted",
          cover(["ISBN13": "=\"9780812550702\""]) == "https://covers.openlibrary.org/b/isbn/9780812550702-L.jpg?default=false"
              && cover(["ISBN": "=\"043902348X\""]) == "https://covers.openlibrary.org/b/isbn/043902348X-L.jpg?default=false"
              && cover(["ISBN13": "978-0-8125-5070-2"]) == "https://covers.openlibrary.org/b/isbn/9780812550702-L.jpg?default=false")
    check("Goodreads: no cover for no ISBN, an empty guard or something that is not an ISBN at all",
          cover(["Exclusive Shelf": "to-read"]) == nil && cover(["ISBN13": "=\"\"", "ISBN": "=\"\""]) == nil
              && cover(["ISBN13": "=\"not-an-isbn\""]) == nil && cover(["ISBN13": "=\"12345\""]) == nil)

    // ---- StoryGraph
    let sgHeader = "Title,Authors,Contributors,ISBN/UID,Format,Read Status,Date Added,Last Date Read," +
        "Dates Read,Read Count,Moods,Pace,Character- or Plot-Driven?,Strong Character Development?," +
        "Loveable Characters?,Diverse Characters?,Flawed Characters?,Star Rating,Review," +
        "Content Warnings,Content Warning Description,Tags,Owned?"
    let sgColumns = sgHeader.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
    func sgRow(_ cells: [String: String]) -> String {
        sgColumns.map { cells[$0] ?? "" }.joined(separator: ",")
    }

    let mistborn = [sgHeader, sgRow([
        "Title": "Mistborn", "Authors": "Brandon Sanderson", "ISBN/UID": "9780765311788",
        "Read Status": "read", "Date Added": "2023/04/01", "Last Date Read": "2023/05/20",
        "Dates Read": "2023/05/02-2023/05/20", "Read Count": "1", "Star Rating": "4.5",
        "Tags": "\"fantasy, favourites\"",
    ])].joined(separator: "\n")
    let mistbornParsed = BMImport.parse(mistborn)
    if let book = mistbornParsed.books.first {
        check("StoryGraph: a finished book reads its dates from the Dates Read ranges",
              mistbornParsed.service == .storyGraph && mistbornParsed.skipped.isEmpty
                  && book.goodreadsId == nil && book.title == "Mistborn" && book.author == "Brandon Sanderson"
                  && book.isbn == "9780765311788" && book.status == "read" && book.rating == 5
                  && book.startDate == "2023-05-02" && book.finishDate == "2023-05-20" && book.readCount == 1
                  && book.genres == ["fantasy", "favourites"], "\(book)")
    } else { check("StoryGraph: the finished book is read", false) }

    let reread = [sgHeader, sgRow([
        "Title": "Dune", "Authors": "Frank Herbert", "Read Status": "read",
        "Dates Read": "\"2020/01/02-2020/01/30, 2024/03/01-2024/03/09\"", "Read Count": "2",
    ])].joined(separator: "\n")
    if let book = BMImport.parse(reread).books.first {
        check("StoryGraph: a re-read starts at its first range and ends at its last",
              book.startDate == "2020-01-02" && book.finishDate == "2024-03-09" && book.readCount == 2)
    } else { check("StoryGraph: the re-read is read", false) }

    let many = [sgHeader, sgRow(["Title": "Good Omens", "Authors": "\"Terry Pratchett, Neil Gaiman\"",
                                 "Read Status": "read"])].joined(separator: "\n")
    check("StoryGraph: a book is filed under its first author",
          BMImport.parse(many).books.first?.author == "Terry Pratchett")

    let statuses = [sgHeader,
                    sgRow(["Title": "A", "Authors": "X", "Read Status": "read"]),
                    sgRow(["Title": "B", "Authors": "X", "Read Status": "currently-reading"]),
                    sgRow(["Title": "C", "Authors": "X", "Read Status": "paused"]),
                    sgRow(["Title": "D", "Authors": "X", "Read Status": "to-read"]),
                    sgRow(["Title": "E", "Authors": "X", "Read Status": "did-not-finish"]),
                    sgRow(["Title": "F", "Authors": "X", "Read Status": "toString"])].joined(separator: "\n")
    check("StoryGraph: statuses map with paused still being read, an unknown one to Want to read",
          BMImport.parse(statuses).books.map(\.status)
              == ["read", "reading", "reading", "want_to_read", "abandoned", "want_to_read"])

    let ids = [sgHeader,
               sgRow(["Title": "A", "Authors": "X", "ISBN/UID": "0-7653-1178-X", "Read Status": "read"]),
               sgRow(["Title": "B", "Authors": "X", "ISBN/UID": "b6f0c1d2-9a7e-4a55-8b3c-0a1b2c3d4e5f",
                      "Read Status": "read"])].joined(separator: "\n")
    let idBooks = BMImport.parse(ids).books
    check("StoryGraph: an ISBN is kept, StoryGraph's own ids are not, and only an ISBN gives a cover",
          idBooks.first?.isbn == "076531178X" && idBooks.first?.coverURL != nil
              && idBooks.last?.isbn == nil && idBooks.last?.coverURL == nil)

    let ratings = [sgHeader,
                   sgRow(["Title": "A", "Authors": "X", "Read Status": "to-read", "Star Rating": "4"]),
                   sgRow(["Title": "B", "Authors": "X", "Read Status": "read", "Star Rating": "0"]),
                   sgRow(["Title": "C", "Authors": "X", "Read Status": "read", "Star Rating": "4.5"]),
                   sgRow(["Title": "D", "Authors": "X", "Read Status": "read", "Star Rating": "2.25"])]
        .joined(separator: "\n")
    check("StoryGraph: a book not finished has no rating, 0 is unrated, half stars round to whole",
          BMImport.parse(ratings).books.map(\.rating) == [nil, nil, 5, 2])

    let sgUnfinished = [sgHeader, sgRow(["Title": "A", "Authors": "X", "Read Status": "to-read",
                                         "Last Date Read": "2024/01/01"])].joined(separator: "\n")
    check("StoryGraph: a book not finished has no finish date",
          BMImport.parse(sgUnfinished).books.first?.finishDate == nil)

    let sgBrief = [sgHeader,
                   sgRow(["Title": "", "Authors": "X", "Read Status": "read"]),
                   sgRow(["Title": "Good", "Authors": "X", "Read Status": "read"])].joined(separator: "\n")
    let sgBriefParsed = BMImport.parse(sgBrief)
    check("StoryGraph: a row missing its title or author is skipped, with the row named",
          sgBriefParsed.books.map(\.title) == ["Good"]
              && sgBriefParsed.skipped == [BMImport.Skipped(row: 2, reason: "Missing title or author")])

    // ---- which file it is, and why one cannot be read
    check("a Goodreads export still reads through the library's parser",
          BMImport.parse([header, row(["Book Id": "1", "Title": "A", "Author": "X", "Exclusive Shelf": "read"])]
              .joined(separator: "\n")).books.first?.goodreadsId == "1")
    check("a file that is neither names both services",
          BMImport.parse("name,email\nAda,ada@example.com").skipped.first?.reason
              == "Not a Goodreads or StoryGraph export — missing Title/Author columns")
    check("an empty file has nothing in it", BMImport.parse("").books.isEmpty)

    check("a file is read as text: UTF-8, with or without its BOM",
          BMImport.parseCsv(BMImport.text(from: Data("\u{FEFF}Title,Author".utf8)) ?? "") == [["Title", "Author"]]
              && BMImport.text(from: Data("Title,Author".utf8)) == "Title,Author")
    check("…UTF-16, and nothing for a binary file with NULs",
          BMImport.text(from: Data([0xFF, 0xFE, 0x41, 0x00])) == "A"
              && BMImport.text(from: Data([0x00, 0x01, 0x00, 0x02, 0x00])) == nil)

    check("why an export cannot be imported: empty, not an export, no usable rows, too large",
          BMImport.problem(BMImport.parse("")) == "That file is empty."
              && BMImport.problem(BMImport.parse("name,email\nAda,ada@example.com"))
                  == "Not a Goodreads or StoryGraph export — missing Title/Author columns"
              && BMImport.problem(BMImport.parse("Title,Author\n")) == "No importable rows found in that file."
              && BMImport.problem(BMImport.parse("Title,Author\n,X\n")) != nil
              && BMImport.problem(finishedParsed) == nil)

    // ---- what the bridge is sent, and what it answers
    if let book = finishedParsed.books.first {
        let json = book.json
        check("a parsed row goes to the bridge in its column names, with nothing empty",
              json["title"] as? String == "Ender’s Game" && json["author"] as? String == "Orson Scott Card"
                  && json["goodreads_id"] as? String == "375802" && json["isbn"] as? String == "9780812550702"
                  && json["status"] as? String == "read" && json["rating"] as? Int == 5
                  && json["total_pages"] as? Int == 324 && json["published_year"] as? Int == 1985
                  && json["start_date"] as? String == "2024-03-01" && json["finish_date"] as? String == "2024-03-15"
                  && json["review"] == nil && json["genres"] as? [String] == [])
    }
    let longReview = "x" + String(repeating: "y", count: BMImport.maxReview + 50)
    let longParsed = BMImport.parse([header, row(["Title": "A", "Author": "X", "My Review": longReview])]
        .joined(separator: "\n"))
    check("a review longer than BookMaster keeps is cut there, as its web import cuts it",
          longParsed.books.first?.review?.utf16.count == BMImport.maxReview)

    let previewJSON = Data("""
    {"preview":true,"total":4,"alreadyHave":1,"willAdd":3,"byStatus":{"read":2,"reading":1,"want_to_read":1},
     "sample":[{"title":"Dune","author":"Frank Herbert","status":"read","rating":5},\
    {"title":"Emma","author":"Jane Austen","status":"want_to_read"}]}
    """.utf8)
    if let preview = try? JSONDecoder().decode(BMImportPreview.self, from: previewJSON) {
        check("the bridge's preview is read: its counts, its shelves in BookMaster's order, and its samples",
              preview.total == 4 && preview.alreadyHave == 1 && preview.willAdd == 3
                  && preview.shelves.map { $0.status.rawValue } == ["want_to_read", "reading", "read"]
                  && preview.shelves.map { $0.count } == [1, 1, 2]
                  && preview.sample.count == 2 && preview.sample[0].rating == 5 && preview.sample[1].rating == nil)
    } else { check("the bridge's preview decodes", false) }

    let replyJSON = Data("""
    {"imported":3,"duplicates":1,"alreadyHave":1,"total":4,\
    "newAchievements":[{"id":"a1","name":"First book","icon":"📚"}]}
    """.utf8)
    if let reply = try? JSONDecoder().decode(BMImportReply.self, from: replyJSON) {
        check("the bridge's import reply is read, with its badges named",
              reply.imported == 3 && reply.duplicates == 1 && reply.badgeCount == 1
                  && reply.newAchievements.first?.name == "First book" && reply.achievementIDs.isEmpty)
    } else { check("the bridge's import reply decodes", false) }
    let idsJSON = Data(#"{"imported":3,"duplicates":1,"alreadyHave":1,"total":4,"newAchievements":["a1","a2"]}"#.utf8)
    if let reply = try? JSONDecoder().decode(BMImportReply.self, from: idsJSON) {
        check("…and ids from a bridge that names none are kept to look up in the badge wall",
              reply.newAchievements.isEmpty && reply.achievementIDs == ["a1", "a2"] && reply.badgeCount == 2)
    } else { check("the id-only import reply decodes", false) }
}
