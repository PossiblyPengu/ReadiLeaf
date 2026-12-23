import UIKit

/// Covers between this phone and BookMaster, by the one rule both keep (`CoverRule`; shared/covers.ts there).
///
/// After every shelf pull, and as soon as the reader picks a jacket, each book on the shelf is weighed: the phone's
/// cover goes up where it beats BookMaster's (the reader's pick, the art in the book's own file over a lookup's), and
/// BookMaster's comes down where it beats the phone's (a pick made there, any cover for a book with none). Between
/// two of a kind each side keeps its own, so a cover moves once and then settles.
extension BookMaster {
    /// What was last sent up for each book, per reader — so a cover BookMaster did not take is not sent again at
    /// every sync (a BookMaster from before the rule does not say what it kept).
    private var coverSentKey: String { "bm-cover-sent-" + (user?.username ?? "") }
    /// The send-once list this replaced.
    private static let oldSentKey = "bm-covers-sent"

    private static var coverRun: Task<Void, Never>?
    private static var coverRunAgain = false

    /// A jacket the reader has just chosen for a book: weighed with BookMaster's now, not at the next pull.
    func coverChosen(_ id: UUID, library: LibraryStore) {
        syncCoversSoon(library)
    }

    /// Settle the covers in the background. One run at a time; a call during a run starts another after it.
    func syncCoversSoon(_ library: LibraryStore) {
        guard Self.coverRun == nil else {
            Self.coverRunAgain = true
            return
        }
        Self.coverRun = Task {
            await syncCovers(library)
            Self.coverRun = nil
            if Self.coverRunAgain {
                Self.coverRunAgain = false
                syncCoversSoon(library)
            }
        }
    }

    /// Weigh every shelved book's cover against its row's, and move what the rule says to move. `only` narrows it
    /// to some books (ones just added). Works from the shelf as last pulled; each step is skipped if its book's
    /// cover changed while earlier steps ran.
    func syncCovers(_ library: LibraryStore, only ids: Set<UUID>? = nil) async {
        guard isLinked else { return }
        #if DEBUG
        if isFake { return }
        #endif
        UserDefaults.standard.removeObject(forKey: Self.oldSentKey)
        var sent = sentCovers()
        let books = ids.map { ids in library.books.filter { ids.contains($0.id) } } ?? library.books
        let steps = BMCoverPlan.steps(books: books, rows: shelfRows, local: { library.coverState(for: $0) },
                                      sent: sent, missed: Self.recentlyMissedCover)
        for step in steps {
            guard !Task.isCancelled, isLinked else { return }
            guard let book = library.books.first(where: { $0.id == step.book }),
                  library.coverState(for: book) == step.local else { continue }
            switch step.kind {
            case .push:
                guard syncEnabled, AppPrefs.sendCovers, let jpeg = library.coverUpload(for: book) else { continue }
                guard let reply = await pushCover(ref: book.bookMasterRef, jpeg: jpeg, state: step.local) else { continue }
                sent[book.id.uuidString] = step.local
                keepSentCovers(sent)
                if let cover = reply.cover { noteRowCover(step.pin, cover) }
                Log.event("bookmaster", reply.applied == false
                    ? "cover of “\(book.title)” sent; BookMaster kept its own"
                    : "cover of “\(book.title)” sent")
            case .pull:
                guard let source = step.remote.source else { continue }
                if await take(step.urls, for: book, as: source, at: step.remote.at ?? 0, over: step.local, library: library) {
                    Log.event("bookmaster", "cover of “\(book.title)” taken from BookMaster")
                }
            case .guess:
                // a lookup's jacket where neither side had one; it goes up at the next sync, so BookMaster has it too
                _ = await take(step.urls, for: book, as: .found, at: CoverRule.now(), over: step.local, library: library)
            }
        }
    }

    /// Download a cover and put it on the book, if the book still wears what the step was decided on. A download
    /// that comes to nothing is not asked again for a while (`noteCoverMiss`).
    private func take(_ urls: [URL], for book: Book, as source: CoverSource, at: Double, over expected: CoverState,
                      library: LibraryStore) async -> Bool {
        guard let image = await CoverFetch.firstImage(in: urls),
              let jpeg = image.jpegData(compressionQuality: 0.85) else {
            Self.noteCoverMiss(book.id)
            return false
        }
        return library.setCover(jpeg, on: book.id, source: source, at: at, ifStill: expected)
    }

    private func sentCovers() -> [String: CoverState] {
        guard let data = UserDefaults.standard.data(forKey: coverSentKey) else { return [:] }
        return (try? JSONDecoder().decode([String: CoverState].self, from: data)) ?? [:]
    }

    private func keepSentCovers(_ sent: [String: CoverState]) {
        if let data = try? JSONEncoder().encode(sent) { UserDefaults.standard.set(data, forKey: coverSentKey) }
    }

    /// The message a fill run says when the phone is offline: nothing is filled, and the page says why.
    private static let offlineNotice = "Couldn’t reach BookMaster. Check the connection and try again."

    /// Fill in the jackets the shelf has none for: every row BookMaster keeps no cover for is looked up in the
    /// catalogues (`MetadataLookup.sureMatch`, the agreement that only the book itself fills a gap) and the jacket
    /// it finds is pushed through the cover route (`pushCover`) one row at a time. The row takes the jacket
    /// BookMaster answers with (`noteRowCover`), and this iPhone's copy of the book too (`noteBookCover`) at the
    /// moment BookMaster keeps it. A row that already has a cover is left alone, a book no catalogue places is
    /// skipped quietly, a push that cannot be sent stops the run, and nothing is filled while the phone is offline.
    /// Returns how many covers were filled and says how it went in `notice` (`BMCoverFill.said`).
    @discardableResult
    func fillMissingCovers(library: LibraryStore) async -> Int {
        guard isLinked else { return 0 }
        let rows = BMCoverFill.bare(shelfRows)
        guard !rows.isEmpty else { return 0 }
        guard await Self.online() else {
            notice = BMCoverFill.said(filled: 0, total: rows.count, stopped: Self.offlineNotice)
            return 0
        }
        var filled = 0
        var stopped: String?
        for row in rows {
            guard !Task.isCancelled, isLinked else { break }
            // the shelf may have moved on while earlier rows were looked up: a row gone, or one that has a cover
            // now (a pull, the other device, the reader), is left alone
            guard let current = shelfRows.first(where: { $0.userBookId == row.userBookId }),
                  !BMCoverFill.bare([current]).isEmpty else { continue }
            guard let jpeg = await jacket(for: current) else { continue }
            let at = CoverRule.now()
            let state = CoverState(source: .found, at: at, square: false)
            guard let reply = await pushCover(ref: BMCoverFill.ref(current), jpeg: jpeg, state: state) else {
                stopped = "Couldn’t send the cover for “\(current.title)”."
                break
            }
            // the row takes the cover BookMaster says it wears now, whether or not this one landed
            if let cover = reply.cover { noteRowCover(current.userBookId, cover) }
            guard reply.applied != false else { continue }
            filled += 1
            noteBookCover(jpeg, row: current, at: reply.cover?.at ?? at, library: library)
        }
        notice = BMCoverFill.said(filled: filled, total: rows.count, stopped: stopped)
        return filled
    }

    /// The jacket a shelf row's catalogue match answers with — `MetadataLookup.sureMatch`, asking the physical
    /// edition for an audiobook (its square art is looked past) — as a JPEG to push, or nil when no catalogue
    /// places the book or none has a jacket-shaped image.
    private func jacket(for row: BMShelfRow) async -> Data? {
        var probe = Book(id: UUID(), title: row.title, author: row.author ?? "", fileName: "shelf",
                         fileNames: [], addedAt: Date())
        probe.isbn = row.isbn
        guard let match = await MetadataLookup.sureMatch(for: probe, physical: row.isAudio),
              !match.coverURLs.isEmpty,
              let image = await MetadataLookup.jacketImage(from: match.coverURLs),
              let jpeg = image.jpegData(compressionQuality: 0.85) else { return nil }
        return jpeg
    }

    /// The jacket a cover push landed, onto this iPhone's copy of the book where the shelf holds it — the kind it is
    /// and the moment BookMaster kept it, so the two apps show one jacket — and only where the rule says a lookup's
    /// jacket wins (`CoverRule.beats`): the reader's pick, or the art of the book's own file, stays.
    private func noteBookCover(_ jpeg: Data, row: BMShelfRow, at: Double, library: LibraryStore) {
        guard let book = BMShelfView.books(for: [row], in: library.books)[row.userBookId] else { return }
        let held = library.coverState(for: book)
        let offer = CoverState(source: .found, at: at, square: false)
        guard CoverRule.beats(offer, held) else { return }
        library.setCover(jpeg, on: book.id, source: .found, at: at, ifStill: held)
    }

    /// Whether the phone can reach BookMaster now: a quick ask of the host the covers go to, made before a fill run
    /// so a phone offline does not send a run of lookups for nothing. Any answer is on the network; only an error
    /// is not.
    private static func online() async -> Bool {
        guard let root = URL(string: "/", relativeTo: BookMaster.bridge)?.absoluteURL else { return false }
        var request = URLRequest(url: root)
        request.httpMethod = "HEAD"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 10
        do {
            _ = try await URLSession.shared.data(for: request)
            return true
        } catch {
            return false
        }
    }
}
