import Foundation

/// BookMaster's bookmarks joined to the ones this phone keeps (`BookmarkSync`): a bookmark removed on BookMaster
/// leaves Vivarium Reader, a book that left BookMaster's shelf keeps its own, and one still there is left where it is.
func bookmarkSyncChecks() {
    section("BookMaster bookmarks")

    func book(_ title: String, pin: String?, _ bookmarks: [Bookmark]) -> Book {
        var book = Book(id: UUID(), title: title, author: "An Author", fileName: "x.epub",
                        fileNames: ["x.epub"], addedAt: Date())
        book.bookmasterId = pin
        book.bookmarks = bookmarks
        return book
    }
    func remote(_ json: String) -> [BMBookmark] {
        (try? JSONDecoder().decode([BMBookmark].self, from: Data(json.utf8))) ?? []
    }
    func bookmark(_ title: String, remote: String?) -> Bookmark {
        Bookmark(title: title, locatorJSON: "{}", progression: 0.2, note: "Local note", color: "blue",
                 remoteBookmarkId: remote)
    }

    let kept = bookmark("Kept place", remote: "rm1")
    let gone = bookmark("Removed place", remote: "rm2")
    let local = bookmark("Never sent", remote: nil)
    let shelfBook = book("On the shelf", pin: "p1", [kept, gone, local])
    let left = bookmark("Book left the shelf", remote: "rm3")
    let aside = book("Left BookMaster", pin: "p2", [left])
    let other = book("Still there", pin: "p3", [bookmark("Still kept", remote: "rm4")])

    // BookMaster lists rm1 (with a title, note and place of its own) and rm4, and not rm2 or rm3
    let remoteList = remote("""
    [{"id":"rm1","user_book_id":"p1","title":"Remote title","progression":0.9,"note":"Remote note","color":"green",
      "created_at":"2026-12-01 20:00:00"},
     {"id":"rm4","user_book_id":"p3","title":"Still kept","progression":0.4,
      "created_at":"2026-12-01 20:00:00"}]
    """)
    let changes = BookmarkSync.pruned([shelfBook, aside, other], remote: remoteList,
                                      shelfPins: ["p1", "p3"])
    check("a bookmark removed on BookMaster leaves a book still on its shelf",
          changes[shelfBook.id]?.map(\.title) == ["Kept place", "Never sent"],
          "\(String(describing: changes[shelfBook.id]?.map(\.title)))")
    check("…while one with no remote id yet stays as it is", changes[shelfBook.id]?.last?.remoteBookmarkId == nil)
    check("a bookmark still on BookMaster keeps its place, title, note and colour here, not BookMaster's",
          changes[shelfBook.id]?.first?.progression == 0.2
              && changes[shelfBook.id]?.first?.title == "Kept place"
              && changes[shelfBook.id]?.first?.note == "Local note"
              && changes[shelfBook.id]?.first?.color == "blue",
          "\(String(describing: changes[shelfBook.id]?.first))")
    check("a book that left BookMaster's shelf keeps its bookmark as this phone's own",
          changes[aside.id]?.count == 1 && changes[aside.id]?.first?.title == "Book left the shelf"
              && changes[aside.id]?.first?.remoteBookmarkId == nil,
          "\(String(describing: changes[aside.id]))")
    check("a book whose bookmarks are all still on the shelf does not change",
          changes[other.id] == nil)
    check("a pull where nothing was removed changes nothing",
          BookmarkSync.pruned([other], remote: remoteList, shelfPins: ["p3"]).isEmpty)
}
