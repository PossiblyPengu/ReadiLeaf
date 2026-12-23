import Foundation

/// How the other reader's shelf is browsed (`BMTheirShelfView` in `BMNative.swift`): the shelves and orders its
/// controls offer, the query the bridge is asked with, and the counts its chips show.
func runTheirShelfChecks() {
    section("Their shelf: how it is asked for")

    check("the shelves are the web's tabs, All at their head",
          BMTheirShelfView.filters.map(\.title) == ["All", "Reading", "Want to Read", "Finished", "Abandoned"]
              && BMTheirShelfView.filters.map(\.status) == [nil, "reading", "want_to_read", "read", "abandoned"])
    check("the orders are the web's own, seven of them",
          BMTheirShelfView.Order.allCases.map(\.rawValue)
              == ["updated", "added", "finished", "title", "author", "rating", "progress"]
              && BMTheirShelfView.Order.allCases.map(\.title)
              == ["Recently updated", "Recently added", "Recently finished", "Title A–Z", "Author A–Z",
                  "Highest rated", "Furthest along"])

    let first = BMTheirShelfView.query(filter: .all, order: .updated, search: "  ", page: 1)
    check("the first page of the whole shelf asks only for its order, 24 at a time",
          first == ["sort": "updated", "limit": "24"], "\(first)")
    let reading = BMTheirShelfView.query(filter: .reading, order: .title, search: " yarros fourth ", page: 2)
    check("a shelf, a search and a page are all asked for",
          reading == ["status": "reading", "sort": "title", "q": "yarros fourth", "limit": "24", "offset": "24"],
          "\(reading)")
    let wanted = BMTheirShelfView.query(filter: .wantToRead, order: .rating, search: "", page: 1)
    check("want to read is asked by the bridge's own name, with no search and no offset",
          wanted == ["status": "want_to_read", "sort": "rating", "limit": "24"], "\(wanted)")
    let abandoned = BMTheirShelfView.query(filter: .abandoned, order: .finished, search: "x", page: 3)
    check("the third page starts at 48",
          abandoned["offset"] == "48" && abandoned["status"] == "abandoned" && abandoned["q"] == "x")

    let counts = BMTheirShelfCounts(counts: ["reading": 2, "read": 5, "want_to_read": 1, "abandoned": 0], total: 8)
    let answer: BMTheirShelf? = try? JSONDecoder().decode(BMTheirShelf.self, from: Data(#"""
    {"partner":{"name":"Sam","level":6},"year":2026,"booksThisYear":17,"pagesThisYear":5100,
     "stats":{"currentStreak":3,"longestStreak":12,"booksFinished":40},
     "counts":{"counts":{"want_to_read":1,"reading":1,"read":2,"abandoned":0},"total":4},
     "hasMore":true,"offset":24,"limit":24,
     "books":[{"id":"p1","book_id":"cb1","title":"Dune","author":"Frank Herbert","status":"reading","percent":41}]}
    """#.utf8))
    check("the answer decodes its counts, its page and whether more follows",
          answer?.counts?.total == 4 && answer?.counts?.counts["read"] == 2 && answer?.hasMore == true
              && answer?.offset == 24 && answer?.limit == 24 && answer?.level == 6
              && answer?.books.first?.title == "Dune", String(describing: answer))
    check("a chip's count is its shelf's, or all of them, and nil from an older bridge",
          BMTheirShelfView.count(.all, counts: counts) == 8
              && BMTheirShelfView.count(.reading, counts: counts) == 2
              && BMTheirShelfView.count(.abandoned, counts: counts) == 0
              && BMTheirShelfView.count(.read, counts: nil) == nil)
    let old: BMTheirShelf? = try? JSONDecoder().decode(
        BMTheirShelf.self, from: Data(#"{"partner":{"name":"Sam"},"books":[]}"#.utf8))
    check("an older bridge's answer still decodes, with no counts and no more",
          old != nil && old?.counts == nil && old?.hasMore == false && old?.limit == 200)
}
