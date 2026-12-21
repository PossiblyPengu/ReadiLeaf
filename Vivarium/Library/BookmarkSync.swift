import Foundation

/// BookMaster's bookmarks joined to the ones this phone keeps (`Book.bookmarks`). Pure, so `Checks` runs it.
///
/// A bookmark made here goes up under its own id as BookMaster's row id (`client_id`), so an edit or a removal
/// names the same row even when the phone was offline when it was made. A pull only says which rows are still
/// there: one whose BookMaster row is gone was removed on BookMaster and goes here too when the book is still on
/// its shelf; a book that has left BookMaster's shelf keeps its bookmarks as this phone's own (their remote ids
/// cleared), as reading history keeps its sittings; and a bookmark with no remote id yet, or one still on
/// BookMaster, stays as it is — its place, title, note and colour are this phone's own, never moved by a pull.
enum BookmarkSync {
    /// The bookmarks each book keeps after a pull, by book id — only the books whose bookmarks changed.
    /// `shelfPins` is the shelf rows BookMaster still holds (`BookMaster.shelfRows`).
    static func pruned(_ books: [Book], remote: [BMBookmark], shelfPins: Set<String>) -> [UUID: [Bookmark]] {
        let known = Set(remote.map(\.id))
        var changes: [UUID: [Bookmark]] = [:]
        for book in books {
            guard book.bookmarks.contains(where: { $0.remoteBookmarkId != nil }) else { continue }
            let onShelf = book.bookmasterId.map { shelfPins.contains($0) } ?? false
            var out: [Bookmark] = []
            var changed = false
            for bm in book.bookmarks {
                guard let rid = bm.remoteBookmarkId else {
                    out.append(bm)
                    continue
                }
                if known.contains(rid) {
                    out.append(bm)
                } else if onShelf {
                    // removed on BookMaster while the book is still on its shelf: removed here too
                    changed = true
                } else {
                    // the book has left BookMaster's shelf: the bookmark stays here as this phone's own
                    var own = bm
                    own.remoteBookmarkId = nil
                    out.append(own)
                    changed = true
                }
            }
            if changed { changes[book.id] = out }
        }
        return changes
    }
}
