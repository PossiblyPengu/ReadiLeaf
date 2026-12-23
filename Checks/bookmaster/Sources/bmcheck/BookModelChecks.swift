import Foundation

/// The book model both apps use — `contracts/books.json`, the same file in both repos: the shelves' values and their
/// names (`BMShelfStatus`, `BMShelf.label(forStatus:)`), the copy's formats, and the fields of a shelf row as the
/// bridge serves it (`BMShelfRow`), held to the same model BookMaster's tests/book-model.test.ts holds the website to.
func runBookModelChecks() {
    section("The book model: one, as BookMaster has it")

    let path = harness + "/../../contracts/books.json"
    guard let data = FileManager.default.contents(atPath: path),
          let contract = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    else {
        check("contracts/books.json is there to read", false, path)
        return
    }
    let statuses = contract["statuses"] as? [[String: String]] ?? []
    let formats = contract["formats"] as? [[String: String]] ?? []
    let fields = contract["shelfRow"] as? [String] ?? []

    check("the shelves are the same, in the same order",
          BMShelfStatus.allCases.map(\.rawValue) == statuses.map { $0["value"] ?? "" }
          && BMShelfStatus.allCases.map(\.label) == statuses.map { $0["label"] ?? "" })
    check("every shelf the app can show is named",
          statuses.count == BMShelfStatus.allCases.count && statuses.count == 4)
    for status in statuses {
        let value = status["value"] ?? ""
        check("\(value) is called \(status["label"] ?? "?") by its status",
              BMShelf.label(forStatus: value) == status["label"])
    }
    check("the copy's formats are the same",
          formats.map { $0["value"] ?? "" } == ["print", "ebook", "audio"]
          && formats.map { $0["label"] ?? "" } == ["Print", "E-book", "Audiobook"])

    let sample = contract["sample"] as? [String: Any] ?? [:]
    let rowData = try? JSONSerialization.data(withJSONObject: sample)
    let row = rowData.flatMap { try? JSONDecoder().decode(BMShelfRow.self, from: $0) }
    check("a shelf row decodes from the bridge's shape", row != nil)
    if let row {
        let own = Set(Mirror(reflecting: row).children.compactMap(\.label))
        check("its fields are the contract's, no more and no fewer", own == Set(fields),
              "extra \(own.subtracting(fields).sorted()), missing \(Set(fields).subtracting(own).sorted())")
        check("its values land as they came",
              row.userBookId == "u1" && row.bookId == "b1" && row.title == "Dune"
              && row.author == "Frank Herbert" && row.status == "reading" && row.rating == 5
              && row.currentPage == 120 && row.percent == 25 && row.format == "ebook"
              && row.totalPages == 480 && row.publishedYear == 1965 && row.isbn == "9780441172719"
              && row.openLibraryId == "OL45804W" && row.description == "A desert world."
              && row.genres == ["Science Fiction"] && row.coverSource == "pick"
              && row.coverSquare == false && row.seriesId == "s1" && row.seriesName == "Dune"
              && row.seriesPosition == 1)
    }
}
