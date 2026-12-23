import SwiftUI

/// A book's page — BookMaster's `/library/<id>`, drawn as a page of the almanac: the catalogue's facts, where it stands
/// on the shelf (moved, rated, put on Up next here), the series BookMaster files it in under its status (opening that
/// series' page), the way into it when this iPhone has it, where the other reader has it, the sittings and quotes
/// logged against it (each can be taken back), and the shared thread, with notes further on than this reader has got
/// sealed until asked. A book that is not on the shelf (one on the other reader's, a series member) goes on a shelf
/// from here.
struct BMBookScreen: View {
    let key: BMBookKey
    @EnvironmentObject private var library: LibraryStore
    @Environment(AppRouter.self) private var router
    @State private var page: BMBookPage?
    @State private var failure: String?
    @State private var reveal = false
    @State private var draft = ""
    @State private var posting = false
    @State private var suggesting = false
    @State private var confirmRemove = false
    @State private var offShelf = false
    @State private var removingEntry: String?
    @State private var logging = false
    @State private var lastLog: BMReadingLog.Receipt?
    @State private var undoing = false
    @State private var editing = false
    private let bookMaster = BookMaster.shared

    var body: some View {
        BMPageScroll(above: "Shelf", title: page?.title ?? "Book", deck: page?.author, refresh: load) {
            if let page {
                content(page)
            } else if let failure {
                BMFailure(message: failure) { Task { await load() } }
            } else {
                BMLoading()
            }
        }
        .navigationTitle(page?.title ?? "Book")
        .task { await load() }
        .sheet(isPresented: $suggesting) {
            if let page { BMSuggestSheet(ref: bookRef(page)) }
        }
        .sheet(isPresented: $logging) {
            if let page, let row = shelfRow(page) {
                BMReadingLogSheet(row: row, ref: bookRef(page), format: format(of: row)) { receipt in
                    logged(receipt, pin: row.userBookId)
                }
            }
        }
        .sheet(isPresented: $editing) {
            if let page, let row = shelfRow(page) {
                BMBookEditSheet(row: row, catalogue: page.catalogue, ref: bookRef(page)) { result in
                    edited(result, pin: row.userBookId)
                }
            }
        }
    }

    private func load() async {
        do {
            page = try await bookMaster.fetchBook(key, reveal: reveal)
            failure = nil
        } catch {
            if page == nil { failure = error.localizedDescription }
        }
    }

    /// The reader's own row, as the kept shelf has it now (so a change made here shows at once), else as the page came.
    private func shelfRow(_ page: BMBookPage) -> BMShelfRow? {
        guard !offShelf, let stored = page.book else { return nil }
        return bookMaster.shelfRows.first { $0.userBookId == stored.userBookId } ?? stored
    }

    private func bookRef(_ page: BMBookPage) -> BMBookRef {
        let row = shelfRow(page)
        let catalogue = page.catalogue
        return BMBookRef(title: page.title, author: page.author ?? "", isbn: row?.isbn ?? catalogue?.isbn,
                         openLibraryId: row?.openLibraryId ?? catalogue?.openLibraryId, userBookId: row?.userBookId,
                         publishedYear: catalogue?.publishedYear, totalPages: catalogue?.totalPages)
    }

    @ViewBuilder
    private func content(_ page: BMBookPage) -> some View {
        let row = shelfRow(page)
        let book = row.flatMap { r in BMShelfView.books(for: [r], in: library.books)[r.userBookId] }
        header(page, row: row)
        actions(page, row: row, book: book)
        if let row { logSection(page, row: row) }
        if let theirs = page.theirs { theirsCard(theirs) }
        if let blurb = page.catalogue?.description ?? row?.description, !blurb.isEmpty {
            BMSection(title: "About") {
                Text(blurb)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        if let genres = page.catalogue?.genres, !genres.isEmpty {
            BMChips(words: Array(genres.prefix(8)))
        }
        sittings(page.sittings)
        kept(page.kept)
        bookmarks(page.bookmarks)
        thread(page)
    }

    /// The book on the page: its jacket, where the other reader has it, and the facts the catalogue keeps beside it.
    private func header(_ page: BMBookPage, row: BMShelfRow?) -> some View {
        let catalogue = page.catalogue
        var guesses: [URL] = catalogue?.coverUrl.flatMap { URL(string: $0) }.map { [$0] } ?? []
        guesses += CoverLinks.isbn(catalogue?.isbn)
        guesses += CoverLinks.openLibraryWork(catalogue?.openLibraryId)
        let urls = row?.coverURLs ?? guesses
        var factList: [String] = []
        if let year = catalogue?.publishedYear { factList.append(String(year)) }
        if let pages = catalogue?.totalPages ?? row?.totalPages { factList.append("\(BMNumber.grouped(pages)) pages") }
        let facts = factList.joined(separator: " · ")
        return HStack(alignment: .top, spacing: 16) {
            BMCover(urls: urls, title: page.title, author: page.author, width: 108)
            VStack(alignment: .leading, spacing: 6) {
                if let author = page.author, !author.isEmpty {
                    Text(author).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ptMuted)
                }
                if !facts.isEmpty {
                    Text(facts).font(.ptFolio(.caption)).foregroundStyle(Color.ptMuted)
                }
                if let row {
                    BMStatusBadge(status: row.status).padding(.top, 2)
                    if row.status == "reading",
                       let percent = BMPercent.through(currentPage: nil, totalPages: nil, percent: row.percent, audio: row.isAudio) {
                        PTVineBar(fraction: percent / 100).padding(.top, 4)
                        Text(BMPercent.label(percent) ?? "Just started")
                            .font(.ptFolio(.caption))
                            .foregroundStyle(Color.ptMuted)
                    }
                }
            }
            Spacer(minLength: 0)
            if let row {
                Menu {
                    if let link = BMLinkURL.book(row.userBookId) {
                        ShareLink(item: link) { Label("Share", systemImage: "square.and.arrow.up") }
                        Button { UIPasteboard.general.string = link.absoluteString } label: {
                            Label("Copy Link", systemImage: "link")
                        }
                        Divider()
                    }
                    Button { editing = true } label: { Label("Edit Details…", systemImage: "pencil") }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.footnote.weight(.bold))
                        .ptChip(false)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .accessibilityLabel("More for “\(row.title)”")
            }
        }
    }

    /// What can be done with it: read it here, its shelf, stars, Up next, suggesting it — or putting it on a shelf.
    @ViewBuilder
    private func actions(_ page: BMBookPage, row: BMShelfRow?, book: Book?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if let book {
                Button { router.open(book, library: library) } label: {
                    Label(book.isAudio ? "Listen on iPhone" : "Read on iPhone", systemImage: book.isAudio ? "headphones" : "book.fill")
                        .frame(maxWidth: .infinity)
                }
                .ptButtonStyle(prominent: true)
            }
            if let row {
                shelfControls(row, book: book)
            } else {
                addMenu(page)
            }
            Button { suggesting = true } label: {
                Label("Suggest to the Other Reader", systemImage: "paperplane").frame(maxWidth: .infinity)
            }
            .ptButtonStyle()
        }
    }

    private func shelfControls(_ row: BMShelfRow, book: Book?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // wrapped, not scrolled: a sideways row was cut through a word at the card's edge ("Abando…")
            BMFlow(spacing: 8) {
                ForEach(BMShelfStatus.allCases, id: \.rawValue) { status in
                    let on = status == .abandoned ? SetAside.isAbandoned(row.status) : row.status == status.rawValue
                    Button {
                        bookMaster.setStatus(status, pin: row.userBookId, book: book, library: library)
                    } label: {
                        Text(status.label).font(.footnote.weight(.semibold)).ptChip(on)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            // the series BookMaster files it in, under its status: its page opens by the series' id when it has one
            seriesRow(row)
            HStack {
                BMStars(rating: row.rating, size: 22) { stars in
                    bookMaster.rate(stars, pin: row.userBookId, book: book, library: library)
                }
                Spacer()
                if row.status != "reading" {
                    Button {
                        bookMaster.toggleUpNext(pin: row.userBookId, book: book, library: library)
                    } label: {
                        Label(row.upNext == nil ? "Up Next" : "Up Next \(row.upNext ?? 0)",
                              systemImage: row.upNext == nil ? "text.badge.plus" : "text.badge.checkmark")
                            .font(.footnote.weight(.semibold))
                    }
                    .ptButtonStyle()
                }
            }
            Button(role: .destructive) { confirmRemove = true } label: {
                Label("Remove from Shelf…", systemImage: "trash").font(.footnote)
            }
            .confirmationDialog("Remove “\(row.title)” from your BookMaster shelf?", isPresented: $confirmRemove,
                                titleVisibility: .visible) {
                Button("Remove from Shelf", role: .destructive) {
                    bookMaster.unshelve(pin: row.userBookId, book: book, library: library)
                    offShelf = true
                }
            }
        }
    }

    /// The series BookMaster files the book in, under its status: its name and where the book stands in it, opening
    /// that series' page — its books in order, as the Series page lists them. A book in no series shows no row, and
    /// a row that names a series BookMaster gave no id for is drawn without the chevron and opens nothing.
    @ViewBuilder
    private func seriesRow(_ row: BMShelfRow) -> some View {
        if let filing = BMBookSeries.filing(row) {
            let entry = VStack(spacing: 0) {
                HStack(spacing: 12) {
                    PTIconTile(systemImage: "square.stack.fill", size: 34)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(filing.name)
                            .font(.ptSerif(.subheadline))
                            .multilineTextAlignment(.leading)
                        if let place = filing.place {
                            Text(place).font(.ptFolio(.caption)).foregroundStyle(Color.ptMuted)
                        }
                    }
                    Spacer(minLength: 0)
                    if filing.id != nil {
                        Image(systemName: "chevron.forward")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.ptMuted.opacity(0.7))
                            .accessibilityHidden(true)
                    }
                }
                .padding(.vertical, 10)
                BMRule()
            }
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
            if let id = filing.id {
                NavigationLink(value: BMDestination.series(id)) { entry }
                    .buttonStyle(PressableStyle())
                    .accessibilityHint("Opens the series")
            } else {
                entry
            }
        }
    }

    private func addMenu(_ page: BMBookPage) -> some View {
        Menu {
            ForEach(BMShelfStatus.allCases, id: \.rawValue) { status in
                Button(status.label) { add(page, as: status) }
            }
        } label: {
            Label("Add to Your Shelf", systemImage: "plus").frame(maxWidth: .infinity)
        }
        .menuStyle(.button)
        .ptButtonStyle(prominent: true)
    }

    private func add(_ page: BMBookPage, as status: BMShelfStatus) {
        var made = bookRef(page)
        made.userBookId = nil
        made.bookDescription = page.catalogue?.description
        var extra: [String: Any] = [:]
        if let cover = page.catalogue?.coverUrl { extra["cover_url"] = cover }
        bookMaster.attempt {
            let answer = try await bookMaster.shelve(ref: made, status: status, extra: extra)
            offShelf = false
            if let row = answer.userBook { self.page?.book = row }
            bookMaster.notice = "“\(page.title)” is on your \(status.label) shelf."
        }
    }

    /// The copy's format as a bridge push names it: audio or ebook.
    private func format(of row: BMShelfRow) -> String { row.isAudio ? "audio" : "ebook" }

    /// An edit saved on the page: the catalogue facts, the copy and the cover go into the cached shelf and the page
    /// at once — and the new cover into the book's copy on this phone, where the shelf holds it.
    private func edited(_ result: BMBookEditResult, pin: String) {
        guard var shown = page else { return }
        if let base = result.row ?? shelfRow(shown) ?? shown.book {
            var row = base
            apply(result.changes, to: &row)
            if let cover = result.cover {
                row.coverUrl = cover.url
                row.coverSource = cover.url == nil ? nil : cover.source
                row.coverAt = cover.url == nil ? nil : cover.at
                row.coverSquare = cover.url == nil ? nil : cover.square
            }
            bookMaster.noteRow(pin) { $0 = row }
            shown.book = row
            if let jpeg = result.jpeg, let book = BMShelfView.books(for: [row], in: library.books)[pin] {
                library.setCover(jpeg, on: book.id, source: .pick, at: result.cover?.at ?? CoverRule.now())
            }
        }
        if var catalogue = shown.catalogue, !result.changes.isEmpty {
            apply(result.changes, to: &catalogue)
            shown.catalogue = catalogue
        }
        page = shown
    }

    /// The catalogue facts a save changed, laid over a shelf row — the keys the bridge's `edit-book` takes.
    private func apply(_ changes: [String: Any], to row: inout BMShelfRow) {
        if let value = changes["title"] as? String { row.title = value }
        if let value = changes["author"] as? String { row.author = value }
        if changes.keys.contains("total_pages") { row.totalPages = changes["total_pages"] as? Int }
        if changes.keys.contains("published_year") { row.publishedYear = changes["published_year"] as? Int }
        if changes.keys.contains("isbn") { row.isbn = changes["isbn"] as? String }
        if changes.keys.contains("description") { row.description = changes["description"] as? String }
        if let value = changes["genres"] as? [String] { row.genres = value }
    }

    /// The same facts over the catalogue entry the header and the facts above the page are drawn from.
    private func apply(_ changes: [String: Any], to catalogue: inout BMCatalogue) {
        if let value = changes["title"] as? String { catalogue.title = value }
        if let value = changes["author"] as? String { catalogue.author = value }
        if changes.keys.contains("total_pages") { catalogue.totalPages = changes["total_pages"] as? Int }
        if changes.keys.contains("published_year") { catalogue.publishedYear = changes["published_year"] as? Int }
        if changes.keys.contains("isbn") { catalogue.isbn = changes["isbn"] as? String }
        if changes.keys.contains("description") { catalogue.description = changes["description"] as? String }
        if let value = changes["genres"] as? [String] { catalogue.genres = value }
    }

    /// Where the reader logs reading on this book, where BookMaster keeps it: the Log Reading button — the page
    /// (or percent, or minute of a timed audiobook) with BookMaster's quick chips and Finish, how long you read
    /// and a reading timer — and "Read It Again" for a finished book. What the last log did stays under them,
    /// with any badge it earned and Undo when the sitting can be taken back.
    @ViewBuilder
    private func logSection(_ shown: BMBookPage, row: BMShelfRow) -> some View {
        let log = BMReadingLog(row)
        let at = BMPercent.through(currentPage: row.currentPage, totalPages: row.totalPages,
                                   percent: row.percent, audio: row.isAudio)
        BMSection(title: "Log Reading", folio: BMPercent.label(at)) {
            VStack(alignment: .leading, spacing: 10) {
                Button { logging = true } label: {
                    Label("Log Reading", systemImage: "square.and.pencil").frame(maxWidth: .infinity)
                }
                .ptButtonStyle(prominent: lastLog == nil)
                if log.canReread {
                    Button { reread(log, row: row, page: shown) } label: {
                        Label("Read It Again", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity)
                    }
                    .ptButtonStyle()
                    .disabled(undoing)
                }
                if let lastLog { receipt(lastLog, row: row, page: shown) }
            }
        }
    }

    /// A log saved on the sheet: the shelf row and the page take where the book stands now, the sitting it
    /// wrote is put at the head of the sittings, and what it did stays on the page with its way back.
    private func logged(_ receipt: BMReadingLog.Receipt, pin: String) {
        lastLog = receipt
        remember(percent: receipt.percent, currentPage: receipt.currentPage,
                 listenedMinutes: receipt.listenedMinutes, status: receipt.status, pin: pin)
        if var shown = page, let sitting = receipt.sitting,
           !shown.sittings.contains(where: { $0.id == sitting.id }) {
            shown.sittings.insert(sitting, at: 0)
            page = shown
        }
    }

    /// The row as BookMaster holds it now, into the cached shelf and the page alike — so the header, the shelf
    /// and Today read the new standing at once.
    private func remember(percent: Double, currentPage: Int, listenedMinutes: Int?, status: String, pin: String) {
        bookMaster.noteRow(pin) { row in
            row.percent = percent
            row.currentPage = currentPage
            row.listenedMinutes = listenedMinutes
            row.status = status
        }
        guard var shown = page, var row = shown.book else { return }
        row.percent = percent
        row.currentPage = currentPage
        row.listenedMinutes = listenedMinutes
        row.status = status
        shown.book = row
        page = shown
    }

    /// The last log, as the section shows it: what it was, any badge it earned, and Undo when it can be taken
    /// back.
    @ViewBuilder
    private func receipt(_ done: BMReadingLog.Receipt, row: BMShelfRow, page shown: BMBookPage) -> some View {
        BMRule()
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(done.label)
                .font(.ptSerif(.subheadline))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let undo = done.undo {
                Button("Undo") { undoLog(undo, row: row, page: shown) }
                    .font(.footnote.weight(.semibold))
                    .disabled(undoing)
            }
        }
        if !done.badges.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(done.badges.count == 1 ? "New badge" : "New badges")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.ptMuted)
                ForEach(Array(done.badges.enumerated()), id: \.offset) { _, badge in
                    HStack(spacing: 8) {
                        Text(badge.icon ?? "🏆")
                        Text(badge.name ?? "Badge earned")
                            .font(.subheadline.weight(.semibold))
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    /// Starts a re-read for a finished book: back to page one and Reading, the read count kept — a `progress`
    /// write with status `reading` — and the row takes the new standing at once.
    private func reread(_ log: BMReadingLog, row: BMShelfRow, page shown: BMBookPage) {
        undoing = true
        let ref = bookRef(shown)
        let name = format(of: row)
        let pin = row.userBookId
        bookMaster.attempt {
            defer { self.undoing = false }
            if case let .progress(percent: percent, status: status, listenedMinutes: minutes) = log.reread {
                _ = try await bookMaster.logProgress(ref: ref, percent: percent, format: name,
                                                     status: status, listenedMinutes: minutes)
            }
            let kept = log.rereadKept
            self.remember(percent: kept.percent, currentPage: kept.currentPage,
                          listenedMinutes: kept.listenedMinutes, status: "reading", pin: pin)
            self.lastLog = nil
        }
    }

    /// Takes back what the last log did, when it can be: the sitting goes through the bridge's remove route,
    /// and the bookmark goes back where it was through its progress route.
    private func undoLog(_ undo: BMReadingLog.Undo, row: BMShelfRow, page shown: BMBookPage) {
        undoing = true
        let ref = bookRef(shown)
        let name = format(of: row)
        let pin = row.userBookId
        bookMaster.attempt {
            defer { self.undoing = false }
            if let id = undo.sessionId {
                try await bookMaster.removeEntry(kind: "session", id: id)
                if var current = self.page {
                    current.sittings.removeAll { $0.id == id }
                    self.page = current
                }
            }
            if case let .progress(percent: percent, status: status, listenedMinutes: minutes) = undo.step {
                _ = try await bookMaster.logProgress(ref: ref, percent: percent, format: name,
                                                     status: status, listenedMinutes: minutes)
            }
            self.remember(percent: undo.before.percent, currentPage: undo.before.currentPage,
                          listenedMinutes: undo.before.listenedMinutes, status: undo.status, pin: pin)
            self.lastLog = nil
        }
    }

    private func theirsCard(_ theirs: BMTheirs) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                PTIconTile(systemImage: "person.2.fill", size: 34)
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(theirs.name) · \(BMShelf.label(forStatus: theirs.status))")
                        .font(.ptSerif(.subheadline))
                    if theirs.status == "read", let rating = theirs.rating {
                        BMStars(rating: rating, size: 11)
                    } else if let percent = BMPercent.label(BMPercent.through(currentPage: nil, totalPages: nil,
                                                                            percent: theirs.percent, audio: false)) {
                        Text(percent).font(.ptFolio(.caption)).foregroundStyle(Color.ptMuted)
                    }
                    if let day = BMNumber.day(theirs.finishDate) {
                        Text("Finished \(day)").font(.caption).foregroundStyle(Color.ptMuted)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 10)
            BMRule()
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func sittings(_ sittings: [BMSitting]) -> some View {
        if !sittings.isEmpty {
            BMSection(title: "Sittings", folio: "\(sittings.count)") {
                ForEach(sittings.prefix(20)) { sitting in
                    VStack(spacing: 0) {
                        HStack {
                            Text(BMNumber.day(sitting.date) ?? sitting.date).font(.ptSerif(.subheadline))
                            Spacer()
                            Text(sitting.summary).font(.ptFolio(.caption)).foregroundStyle(Color.ptMuted)
                        }
                        .padding(.vertical, 10)
                        BMRule()
                    }
                    .contextMenu { removeButton("Remove Sitting", kind: "session", id: sitting.id) }
                    .modifier(BMEntryDialog(id: "session:\(sitting.id)", title: "Remove this sitting?",
                                            removing: $removingEntry) { remove(kind: "session", id: sitting.id) })
                }
            }
        }
    }

    @ViewBuilder
    private func kept(_ kept: [BMKept]) -> some View {
        if !kept.isEmpty {
            BMSection(title: "Quotes & notes", folio: "\(kept.count)") {
                ForEach(kept) { entry in
                    BMKeptCard(entry: entry)
                        .contextMenu {
                            Button { UIPasteboard.general.string = entry.content } label: { Label("Copy", systemImage: "doc.on.doc") }
                            removeButton(entry.isNote ? "Remove Note" : "Remove Quote", kind: "quote", id: entry.id)
                        }
                        .modifier(BMEntryDialog(id: "quote:\(entry.id)", title: entry.isNote ? "Remove this note?" : "Remove this quote?",
                                                removing: $removingEntry) { remove(kind: "quote", id: entry.id) })
                }
            }
        }
    }

    private func removeButton(_ title: String, kind: String, id: String) -> some View {
        Button(role: .destructive) { removingEntry = "\(kind):\(id)" } label: { Label(title, systemImage: "trash") }
    }

    private func remove(kind: String, id: String) {
        removingEntry = nil
        bookMaster.attempt {
            try await bookMaster.removeEntry(kind: kind, id: id)
            switch kind {
            case "session": page?.sittings.removeAll { $0.id == id }
            case "quote": page?.kept.removeAll { $0.id == id }
            case "bookmark": page?.bookmarks.removeAll { $0.id == id }
            default: page?.comments.removeAll { $0.id == id }
            }
        }
    }

    @ViewBuilder
    private func bookmarks(_ bookmarks: [BMBookmark]) -> some View {
        if !bookmarks.isEmpty {
            BMSection(title: "Bookmarks", folio: "\(bookmarks.count)") {
                ForEach(bookmarks) { bookmark in
                    BMBookmarkCard(bookmark: bookmark)
                        .contextMenu { removeButton("Remove Bookmark", kind: "bookmark", id: bookmark.id) }
                        .modifier(BMEntryDialog(id: "bookmark:\(bookmark.id)", title: "Remove this bookmark?",
                                                removing: $removingEntry) {
                            remove(kind: "bookmark", id: bookmark.id)
                        })
                }
            }
        }
    }

    private func thread(_ page: BMBookPage) -> some View {
        let sealed = page.comments.filter { $0.content == nil }.count
        return BMSection(title: "Thread", folio: page.comments.isEmpty ? nil : "\(page.comments.count)") {
            ForEach(page.comments.filter { $0.content != nil }) { comment in
                let mine = comment.userId == page.you
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(mine ? "You" : comment.displayName)
                            .font(.system(size: 10, weight: .semibold))
                            .tracking(0.8)
                            .textCase(.uppercase)
                            .foregroundStyle(mine ? Color.ptAccent : Color.ptMuted)
                        Spacer()
                        if let at = BMPercent.label(comment.atPercent) {
                            Text("at \(at)").font(.ptFolio(.caption2)).foregroundStyle(Color.ptMuted)
                        }
                    }
                    Text(comment.content ?? "").font(.callout).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 10)
                .overlay(alignment: .bottom) { BMRule() }
                .contextMenu {
                    if mine { removeButton("Remove Note", kind: "comment", id: comment.id) }
                }
                .modifier(BMEntryDialog(id: "comment:\(comment.id)", title: "Remove your note?",
                                        removing: $removingEntry) { remove(kind: "comment", id: comment.id) })
            }
            if sealed > 0 {
                Button {
                    reveal = true
                    Task { await load() }
                } label: {
                    Label(sealed == 1 ? "1 note further on — show it" : "\(sealed) notes further on — show them",
                          systemImage: "eye")
                        .font(.footnote.weight(.semibold))
                }
                .ptButtonStyle()
                .padding(.top, 10)
            }
            HStack(alignment: .bottom, spacing: 8) {
                TextField("Leave a note for the other reader", text: $draft, axis: .vertical)
                    .lineLimit(1...5)
                    .padding(10)
                    .ptCard(cornerRadius: 14, trim: false)
                Button { post(page) } label: {
                    Image(systemName: "arrow.up").font(.headline).frame(width: 36, height: 36)
                }
                .ptButtonStyle(prominent: true)
                .disabled(posting || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("Send")
            }
            .padding(.top, 10)
        }
    }

    private func post(_ page: BMBookPage) {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        posting = true
        let about = bookRef(page)
        bookMaster.attempt {
            defer { posting = false }
            try await bookMaster.postComment(ref: about, content: text)
            draft = ""
            await load()
        }
    }
}

/// A quote or a note, as the book page and the quotes page show it — set on the page, ruled under.
struct BMKeptCard: View {    let entry: BMKept
    var showsBook = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(entry.isNote ? entry.content : "“\(entry.content)”")
                .font(entry.isNote ? .callout : .ptSerif(.callout, weight: .regular))
                .fixedSize(horizontal: false, vertical: true)
            let place = [showsBook ? entry.title : nil, entry.page.map { "p. \($0)" }, BMNumber.day(entry.createdAt)]
                .compactMap { $0 }.joined(separator: " · ")
            if !place.isEmpty {
                Text(place).font(.caption).foregroundStyle(Color.ptMuted)
            }
            BMRule()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 10)
    }
}

/// A bookmark, as the book page shows it — its colour down the edge, its place, its note and when it was marked.
struct BMBookmarkCard: View {
    let bookmark: BMBookmark

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Capsule()
                .fill(HighlightColor(saved: bookmark.color).color)
                .frame(width: 3)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    if bookmark.isAudio {
                        Image(systemName: "headphones")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.ptMuted)
                            .accessibilityLabel("Audiobook")
                    }
                    Text(bookmark.title)
                        .font(.ptSerif(.subheadline))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let note = bookmark.note, !note.isEmpty {
                    Text(note)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                }
                let detail = [bookmark.momentLabel, BMNumber.day(bookmark.createdAt)]
                    .compactMap { $0 }.joined(separator: " · ")
                if !detail.isEmpty {
                    Text(detail).font(.caption).foregroundStyle(Color.ptMuted)
                }
                BMRule()
            }
        }
        .padding(.top, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Asks before one of the reader's own entries (a sitting, a quote, a bookmark, a note) is taken back. On the
/// entry's own view.
struct BMEntryDialog: ViewModifier {
    let id: String
    let title: String
    @Binding var removing: String?
    let action: () -> Void

    func body(content: Content) -> some View {
        content.confirmationDialog(
            title,
            isPresented: Binding(get: { removing == id }, set: { if !$0 { removing = nil } }),
            titleVisibility: .visible
        ) {
            Button("Remove", role: .destructive, action: action)
        }
    }
}

/// "Read this next": the book offered to the other reader, with a note.
struct BMSuggestSheet: View {
    let ref: BMBookRef
    @Environment(\.dismiss) private var dismiss
    @State private var note = ""
    @State private var sending = false
    private let bookMaster = BookMaster.shared

    var body: some View {
        NavigationStack {
            PTForm {
                Section {
                    LabeledContent("Book", value: ref.title)
                    TextField("A note (optional)", text: $note, axis: .vertical)
                        .lineLimit(2...6)
                } footer: {
                    Text("It shows on their Together page, in BookMaster and the other apps.")
                }
            }
            .navigationTitle("Suggest")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Send") { send() }.disabled(sending)
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func send() {
        sending = true
        Task {
            do {
                let to = try await bookMaster.suggest(ref: ref, note: note.trimmingCharacters(in: .whitespacesAndNewlines))
                bookMaster.notice = "Suggested “\(ref.title)”\(to.map { " to \($0)" } ?? "")."
                dismiss()
            } catch {
                bookMaster.notice = error.localizedDescription
                sending = false
            }
        }
    }
}
