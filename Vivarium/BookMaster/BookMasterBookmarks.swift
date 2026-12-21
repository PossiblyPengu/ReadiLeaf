import Foundation

/// BookMaster's bookmarks, brought home: a bookmark removed on BookMaster leaves Vivarium Reader too (`BookmarkSync`).
/// Runs with the shelf pull (`pullShelf`), after the queue flushed, so a bookmark pushed while offline has landed.
extension BookMaster {
    func pullBookmarks(into library: LibraryStore) async {
        guard let user else { return }
        #if DEBUG
        if isFake { return }
        #endif
        await flush()
        struct Reply: Decodable {
            var bookmarks: [BMBookmark]
        }
        guard let reply = try? await read("bookmarks", as: Reply.self),
              self.user?.username == user.username else { return }
        let changes = BookmarkSync.pruned(library.books, remote: reply.bookmarks,
                                          shelfPins: Set(shelfRows.map(\.userBookId)))
        guard !changes.isEmpty else { return }
        library.applyShelf(changes.map { id, bookmarks in (id, { $0.bookmarks = bookmarks }) })
    }
}
