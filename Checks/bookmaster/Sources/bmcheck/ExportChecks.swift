import Foundation

// Checks for the Goodreads export on the phone: the page Goodreads takes it on, the bridge's layout word, the
// filename BookMaster's web saves it under, and the made-up export reading back through the app's own parser.

@MainActor
func runExportChecks() {
    section("Goodreads export")

    check("the Goodreads export asks the bridge for its own layout",
          BMGoodreadsExport.format == "goodreads")
    check("Goodreads' Import and Export page is where the file is taken",
          BMGoodreadsExport.page.absoluteString == "https://www.goodreads.com/review/import")

    let iso = ISO8601DateFormatter()
    let noon = iso.date(from: "2026-12-09T12:00:00Z")!
    check("the file is named as BookMaster's web names it, the day in UTC",
          BMGoodreadsExport.fileName(now: noon) == "bookmaster-goodreads-2026-12-09.csv",
          BMGoodreadsExport.fileName(now: noon))
    let late = iso.date(from: "2026-12-09T23:30:00-08:00")!
    check("…the UTC day, even where the phone's own day is still the one before",
          BMGoodreadsExport.fileName(now: late) == "bookmaster-goodreads-2026-12-10.csv",
          BMGoodreadsExport.fileName(now: late))
    let first = iso.date(from: "2026-01-01T00:00:00Z")!
    check("…every day is the four-digit year, two-digit month and day",
          BMGoodreadsExport.fileName(now: first) == "bookmaster-goodreads-2026-01-01.csv")

    let fake = BMImport.parse(BMFake.goodreadsExport)
    check("the made-up Goodreads export reads back through the app's own parser",
          fake.service == .goodreads && fake.skipped.isEmpty && fake.books.count == 1
              && fake.books.first?.title == "Moby-Dick" && fake.books.first?.author == "Herman Melville"
              && fake.books.first?.status == "read" && fake.books.first?.rating == 5
              && fake.books.first?.finishDate == "2026-03-10" && fake.books.first?.readCount == 1,
          "\(fake)")
    check("the made-up link answers the Goodreads export, and the CSV and JSON exports as they were",
          BMFake.answer("export", query: ["format": "goodreads"], shelf: [], together: nil) == BMFake.goodreadsExport
              && BMFake.answer("export", query: ["format": "csv"], shelf: [], together: nil)
                  == "Title,Author\nMoby-Dick,Herman Melville\n"
              && BMFake.answer("export", query: [:], shelf: [], together: nil) == #"{"library":[]}"#)
}
