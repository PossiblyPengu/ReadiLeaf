import SwiftUI

/// BookMaster's shelf, drawn here as a page of the almanac: the copy the app keeps (`BookMaster.shelfRows`), filtered,
/// searched and ordered as BookMaster's library page is (`BMShelfView`). Every entry opens its own page (`BMBookScreen`);
/// its hold menu reads it here when this iPhone has it, moves it to another shelf, puts it on Up next, or takes it off.
/// Select mode ticks rows — Select All shown or one at a time — and moves them all to a shelf or deletes them (with
/// their sessions) in one go on BookMaster, then the shelf refreshes once it has answered; leaving Select, or a change
/// of search, filter or order, clears the ticks (`BMShelfSelect`). The page's ⋯ menu fills in the jackets the shelf
/// lacks — looked up in the catalogues and pushed one row at a time (`BMCoverFill`, `BookMaster.fillMissingCovers`) —
/// and says how many landed, or why the run stopped.
struct BMShelfPage: View {
    @EnvironmentObject private var library: LibraryStore
    @State private var filter: BMShelfView.Filter = .all
    @State private var order: BMShelfView.Order = .recent
    @State private var query = ""
    /// The library book behind each row, worked out when the shelf or the library changes (`BMShelfMatchKey`), not on
    /// every redraw: matching each row against every book was a thousand-book shelf squared at each keystroke.
    @State private var onPhone: [String: Book] = [:]
    @State private var removing: String?
    /// Select mode: the rows ticked (their shelf pins), a batch being written to BookMaster, and Delete being asked.
    @State private var selecting = false
    @State private var selected: Set<String> = []
    @State private var busy = false
    @State private var confirmingDelete = false
    /// Fill In Missing Covers: the run filling the jackets the shelf lacks (`BookMaster.fillMissingCovers`).
    @State private var filling = false
    @Namespace private var chips
    private let bookMaster = BookMaster.shared

    var body: some View {
        let rows = bookMaster.shelfRows
        let shown = BMShelfView.rows(rows, filter: filter, query: query, order: order)
        BMPageScroll(chapter: .shelf, title: "Shelf", deck: "Every book you keep, from want to read to set aside.",
                     folio: rows.isEmpty ? nil : "\(rows.count) books",
                     refresh: { _ = await bookMaster.pullShelf(into: library) }) {
            controls(BMShelfView.counts(rows))
            if selecting, !shown.isEmpty {
                selectAll(shown)
            }
            if rows.isEmpty {
                PTEmpty {
                    Label("Nothing on the Shelf", systemImage: "books.vertical")
                } description: {
                    Text("Books you add here, in BookMaster or with Find a Book show up on your shelf.")
                }
                .padding(.top, 30)
            } else if shown.isEmpty {
                PTEmpty.search(text: query)
                    .padding(.top, 30)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(shown) { row in
                        rowView(row)
                    }
                }
                .ptAnimation(.snappy(duration: 0.2), value: selected)
                .sensoryFeedback(.selection, trigger: selected)
            }
        }
        .searchable(text: $query, prompt: "Title or author")
        .toolbar {
            if selecting {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { leaveSelection() }
                        .fontWeight(.semibold)
                        .disabled(busy)
                }
            } else {
                if !rows.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { selecting = true } label: {
                            Image(systemName: "checkmark.circle")
                        }
                        .accessibilityLabel("Select books")
                        .disabled(filling)
                    }
                }
                // the page's ⋯ menu: the jackets the shelf lacks filled in — while BookMaster is linked and
                // some row has none
                if BMCoverFill.offered(rows, linked: bookMaster.isLinked) {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button { fillCovers() } label: {
                                Label(filling ? "Filling Covers…" : "Fill In Missing Covers",
                                      systemImage: "photo.badge.plus")
                            }
                            .disabled(filling)
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        .accessibilityLabel("More")
                    }
                }
            }
        }
        // a change of search, filter or order clears the ticks, so a batch never acts on rows out of sight
        .onChange(of: BMShelfSelect.Scope(filter: filter, order: order, query: query)) { _, _ in
            selected = []
        }
        // the select bar takes the bottom edge while it is up — the dock steps aside for it
        .ptDockHidden(selecting && !selected.isEmpty)
        .safeAreaInset(edge: .bottom) {
            if selecting, !selected.isEmpty {
                selectionBar(shown)
            }
        }
        .task(id: BMShelfMatchKey(rows: rows, books: library.books)) {
            onPhone = BMShelfView.books(for: rows, in: library.books)
        }
    }

    /// The shelves as chips, each with its count, and the order.
    private func controls(_ counts: [BMShelfView.Filter: Int]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Menu {
                    Picker("Order", selection: $order) {
                        ForEach(BMShelfView.Order.allCases) { Text($0.title).tag($0) }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.footnote.weight(.semibold))
                        .ptChip(false)
                }
                .accessibilityLabel("Order")
                .accessibilityValue(order.title)
                ForEach(BMShelfView.Filter.allCases) { f in
                    let count = counts[f] ?? 0
                    if f == .all || count > 0 {
                        Button {
                            filter = f
                        } label: {
                            Text("\(f.title) \(count)")
                                .font(.footnote.weight(.semibold))
                                .ptChip(filter == f, in: chips)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(filter == f ? .isSelected : [])
                    }
                }
            }
            .padding(.vertical, 2)
        }
        .ptAnimation(.spring(duration: 0.35), value: filter)
    }

    /// Select All shown: ticks every row in view, or lets them all go once every one is ticked.
    private func selectAll(_ shown: [BMShelfRow]) -> some View {
        Button {
            selected = BMShelfSelect.all(selected, of: shown)
        } label: {
            Text(BMShelfSelect.allShown(selected, of: shown) ? "Clear selection" : "Select all \(shown.count) shown")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.ptAccent)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .padding(.vertical, 2)
    }

    /// The batch bar while rows are ticked: how many, a clear X, the shelves they can move to, and Delete — which asks
    /// once before taking them off the shelf with their sessions.
    private func selectionBar(_ shown: [BMShelfRow]) -> some View {
        let rows = BMShelfSelect.picked(selected, from: shown)
        let count = selected.count
        return HStack(spacing: 12) {
            Text("\(count) selected")
                .font(.subheadline.weight(.semibold))
                .accessibilityLabel(count == 1 ? "1 book selected" : "\(count) books selected")
            Button {
                selected = []
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Clear selection")
            Spacer(minLength: 8)
            Menu {
                ForEach(BMShelfSelect.shelves(for: rows), id: \.self) { status in
                    Button(status.label) { run(status, from: shown) }
                }
            } label: {
                Label("Status", systemImage: "checkmark.circle")
                    .font(.footnote.weight(.semibold))
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
            }
            .disabled(busy)
            .accessibilityLabel("Change status")
            Button {
                confirmingDelete = true
            } label: {
                Label("Delete", systemImage: "trash")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.ptDanger)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(busy)
            .accessibilityLabel(count == 1 ? "Delete 1 book" : "Delete \(count) books")
            .confirmationDialog(count == 1 ? "Delete 1 book and its sessions?" : "Delete \(count) books and their sessions?",
                                isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button(count == 1 ? "Delete Book" : "Delete \(count) Books", role: .destructive) {
                    run(remove: true, from: shown)
                }
            } message: {
                Text("They come off your BookMaster shelf; the books stay in your library on this iPhone.")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .ptGlassCapsule()
        .padding(.horizontal, 8)
        .padding(.bottom, 6)
        .hidesChatButton()
    }

    /// Moves the ticked rows on screen to another shelf, or deletes them (with their sessions), in one batch on
    /// BookMaster — the shelf refreshes once the batch is answered (`bulkShelf`), then the ticks let go.
    private func run(_ status: BMShelfStatus? = nil, remove: Bool = false, from shown: [BMShelfRow]) {
        let rows = BMShelfSelect.picked(selected, from: shown)
        guard !rows.isEmpty, !busy else { return }
        busy = true
        Task { @MainActor in
            defer { busy = false }
            let done = await bookMaster.bulkShelf(rows, to: status, remove: remove, library: library)
            if done > 0 { leaveSelection() }
        }
    }

    /// Out of Select: the ticks let go and the rows open their pages again.
    private func leaveSelection() {
        selected = []
        selecting = false
    }

    /// Fill In Missing Covers: the jackets the shelf lacks are looked up in the catalogues and pushed one row at a
    /// time on BookMaster, the rows and the books on this iPhone taking them as they land — and the page says how
    /// many were filled, or why the run stopped (`notice`).
    private func fillCovers() {
        guard !filling else { return }
        filling = true
        Task { @MainActor in
            defer { filling = false }
            await bookMaster.fillMissingCovers(library: library)
        }
    }

    /// One row of the shelf: its page when not selecting, and a tick box when selecting — the row's hold menu stays
    /// on the row either way.
    @ViewBuilder
    private func rowView(_ row: BMShelfRow) -> some View {
        let book = onPhone[row.userBookId]
        if selecting {
            let ticked = selected.contains(row.userBookId)
            Button {
                selected = BMShelfSelect.toggle(row.userBookId, in: selected)
            } label: {
                BMRowCard(row: row, onPhone: book != nil, selected: ticked)
            }
            .buttonStyle(PressableStyle())
            .accessibilityElement(children: .combine)
            .accessibilityLabel(row.title)
            .accessibilityAddTraits(ticked ? .isSelected : [])
            .accessibilityHint(ticked ? "Double tap to deselect" : "Double tap to select")
            .disabled(busy)
            .contextMenu { BMRowMenu(row: row, book: book) { removing = row.userBookId } }
            .modifier(BMRemoveDialog(row: row, book: book, removing: $removing))
        } else {
            NavigationLink(value: BMDestination.book(.pin(row.userBookId))) {
                BMRowCard(row: row, onPhone: book != nil)
            }
            .buttonStyle(PressableStyle())
            .contextMenu { BMRowMenu(row: row, book: book) { removing = row.userBookId } }
            .modifier(BMRemoveDialog(row: row, book: book, removing: $removing))
        }
    }
}

/// Together — the other reader, drawn as a page of the almanac: what they are reading and their year, how the two of you
/// compare this year and this month (books in the year facing each other, the month's race and the year's measures, each
/// name opening its shelf), the suggestions waiting on you (each answered here, Add to Want to Read putting it on your
/// shelf), the ones you sent, their shelf, and the latest from the suite.
struct BMTogetherPage: View {
    @EnvironmentObject private var library: LibraryStore
    @Environment(AppRouter.self) private var router
    @State private var together: BMTogether?
    @State private var theirs: BMTheirShelf?
    @State private var failure: String?
    @State private var answering: Set<String> = []
    private let bookMaster = BookMaster.shared
    private let inbox = BMInboxStore.shared

    var body: some View {
        BMPageScroll(chapter: .together, title: "Together",
                     deck: "The other reader, how you compare, and what they suggest.", refresh: load) {
            if let together {
                partner(together.partner)
                suggestions(together.nudges)
                sent(together.sent)
                if let partner = together.partner, let compare = together.compare, let them = compare.them {
                    comparison(compare, them: them, themName: partner.name)
                }
                if let theirs, theirs.hasPartner { theirShelf(theirs) }
                latest
            } else if let failure {
                BMFailure(message: failure) { Task { await load() } }
            } else {
                BMLoading()
            }
        }
        .task { await load() }
    }

    private func load() async {
        do {
            let fresh = try await bookMaster.fetchTogether()
            together = fresh
            failure = nil
            if fresh.partner != nil { theirs = try? await bookMaster.fetchTheirShelf() }
        } catch {
            if together == nil { failure = error.localizedDescription }
        }
    }

    /// The other reader: who, whether they are here now, and what they are reading.
    @ViewBuilder
    private func partner(_ partner: BMPartner?) -> some View {
        BMSection(title: partner?.name ?? "No reading partner yet", folio: partner?.online == true ? "Online" : nil) {
            if let partner {
                if let reading = partner.reading {
                    let percent = BMPercent.label(BMPercent.through(currentPage: nil, totalPages: nil,
                                                                  percent: reading.percent, audio: reading.format == "audio"))
                    Text("\(reading.format == "audio" ? "Listening to" : "Reading") \(reading.title)\(percent.map { " · \($0)" } ?? "")")
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let theirs {
                    Text("\(theirs.booksThisYear) books · \(BMNumber.grouped(theirs.pagesThisYear)) pages this year")
                        .font(.footnote)
                        .foregroundStyle(Color.ptMuted)
                }
            } else {
                Text("When someone joins you on BookMaster, their reading and suggestions show up here.")
                    .font(.subheadline)
                    .foregroundStyle(Color.ptMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private func suggestions(_ nudges: [BMNudge]) -> some View {
        if !nudges.isEmpty {
            BMSection(title: "Suggested for you", folio: "\(nudges.count)") {
                ForEach(nudges) { nudge in
                    suggestion(nudge)
                }
            }
        }
    }

    /// A suggestion and its two answers.
    private func suggestion(_ nudge: BMNudge) -> some View {
        let busy = answering.contains(nudge.id)
        let urls = (nudge.coverUrl.flatMap { URL(string: $0) }.map { [$0] } ?? [])
            + CoverLinks.isbn(nudge.isbn) + CoverLinks.openLibraryWork(nudge.openLibraryId)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                BMCover(urls: urls, title: nudge.title, author: nudge.author, width: 50)
                VStack(alignment: .leading, spacing: 4) {
                    Text(nudge.title).font(.ptSerif(.headline)).lineLimit(2).multilineTextAlignment(.leading)
                    if let author = nudge.author { Text(author).font(.caption).foregroundStyle(Color.ptMuted) }
                    Text("From \(nudge.fromName)").font(.caption).foregroundStyle(Color.ptMuted)
                    if let note = nudge.note, !note.isEmpty {
                        Text("“\(note)”")
                            .font(.callout.italic())
                            .padding(.top, 2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                Button { answer(nudge, accept: true) } label: {
                    Label("Add to Want to Read", systemImage: "plus").frame(maxWidth: .infinity)
                }
                .ptButtonStyle(prominent: true)
                Button { answer(nudge, accept: false) } label: {
                    Text("Not for Me").frame(maxWidth: .infinity)
                }
                .ptButtonStyle()
            }
            .disabled(busy)
            .opacity(busy ? 0.6 : 1)
            BMRule()
        }
        .padding(.top, 10)
    }

    /// Accepting shelves the book on Want to read (BookMaster does it) and pulls the shelf so it is there at once;
    /// either way the suggestion is gone, and its notification is read.
    private func answer(_ nudge: BMNudge, accept: Bool) {
        answering.insert(nudge.id)
        bookMaster.attempt {
            defer { answering.remove(nudge.id) }
            try await bookMaster.answerSuggestion(nudge.id, accept: accept)
            together?.nudges.removeAll { $0.id == nudge.id }
            inbox.markRead(ids: ["nudge:\(nudge.id)"])
            if accept {
                _ = await bookMaster.pullShelf(into: library)
                bookMaster.notice = "“\(nudge.title)” is on your Want to Read shelf."
            }
        }
    }

    @ViewBuilder
    private func sent(_ sent: [BMSentNudge]) -> some View {
        if !sent.isEmpty {
            BMSection(title: "You suggested", folio: "\(sent.count)") {
                ForEach(sent) { nudge in
                    VStack(spacing: 0) {
                        HStack(spacing: 10) {
                            Image(systemName: "paperplane").foregroundStyle(Color.ptAccent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(nudge.title).font(.ptSerif(.headline)).lineLimit(2)
                                Text("Waiting on \(nudge.toName)").font(.caption).foregroundStyle(Color.ptMuted)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 10)
                        BMRule()
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    /// Their shelf: what they are reading, then what they finished most recently — each opens its page.
    @ViewBuilder
    private func theirShelf(_ shelf: BMTheirShelf) -> some View {
        let reading = shelf.books.filter { $0.status == "reading" }
        let finished = shelf.books.filter { $0.status == "read" }
            .sorted { ($0.finishDate ?? "") > ($1.finishDate ?? "") }
        if !reading.isEmpty { strip("\(shelf.name ?? "Their") reading", reading) }
        if !finished.isEmpty { strip("\(shelf.name ?? "Their") finished", Array(finished.prefix(12))) }
    }

    private func strip(_ title: String, _ books: [BMTheirBook]) -> some View {
        BMSection(title: title, folio: "\(books.count)") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(books) { book in
                        NavigationLink(value: BMDestination.book(.book(book.bookId))) {
                            VStack(alignment: .leading, spacing: 6) {
                                BMCover(urls: book.coverURLs, title: book.title, author: book.author, width: 84)
                                Text(book.title)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                if let rating = book.rating, book.status == "read" {
                                    BMStars(rating: rating, size: 9)
                                }
                            }
                            .frame(width: 84, alignment: .leading)
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel(book.title)
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    /// The latest from the suite — the same list as the bell, the first few here.
    @ViewBuilder
    private var latest: some View {
        let items = Array(inbox.items.prefix(4))
        if !items.isEmpty {
            BMSection(title: "Latest", action: {
                NavigationLink(value: BMDestination.inbox) { Text("See All").font(.footnote.weight(.semibold)) }
            }) {
                ForEach(items) { item in
                    Button { router.open(item) } label: {
                        VStack(spacing: 0) {
                            HStack(alignment: .top, spacing: 10) {
                                BMDot(tone: BMSuite.dotTone(forApp: item.app), size: 8)
                                    .opacity(item.read ? 0 : 1)
                                    .padding(.top, 5)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title).font(.subheadline.weight(item.read ? .regular : .semibold))
                                    Text(item.body).font(.footnote).foregroundStyle(Color.ptMuted).lineLimit(2)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 10)
                            BMRule()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    /// The two of you compared: who is ahead in books this year, this month's race, and the figures the year comes
    /// down to — the same rules BookMaster's Together page draws (`MonthRace`, `Comparison` there), counted from
    /// `/vivarium/together`'s `compare`.
    @ViewBuilder
    private func comparison(_ compare: BMCompare, them: BMCompareMember, themName: String) -> some View {
        duo(you: compare.you, them: them, themName: themName, year: compare.year)
        monthRace(you: compare.you, them: them, themName: themName, month: compare.month)
        figures(you: compare.you, them: them, themName: themName, year: compare.year)
    }

    /// The two of you at a glance: books this year facing each other, whoever is ahead in the accent colour, and
    /// each name opening their shelf.
    private func duo(you: BMCompareMember, them: BMCompareMember, themName: String, year: Int) -> some View {
        BMSection(title: "Books in \(year)") {
            HStack(alignment: .bottom, spacing: 12) {
                duoSide("You", books: you.booksThisYear, ahead: you.booksThisYear > them.booksThisYear,
                        to: .chapter(.shelf))
                Text("vs")
                    .font(.ptSerif(.title3))
                    .foregroundStyle(Color.ptMuted)
                    .padding(.bottom, 4)
                    .accessibilityHidden(true)
                duoSide(themName, books: them.booksThisYear, ahead: them.booksThisYear > you.booksThisYear,
                        to: .partnerShelf)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 10)
            .padding(.bottom, 6)
        }
    }

    private func duoSide(_ name: String, books: Int, ahead: Bool, to destination: BMDestination) -> some View {
        NavigationLink(value: destination) {
            VStack(spacing: 4) {
                Text(BMNumber.grouped(books))
                    .font(.ptFigure(.largeTitle))
                    .foregroundStyle(ahead ? Color.ptAccent : Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(name)
                    .font(.subheadline.weight(ahead ? .semibold : .regular))
                    .foregroundStyle(ahead ? Color.ptAccent : Color.ptMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name), \(books) books this year")
        .accessibilityHint(name == "You" ? "Opens your shelf" : "Opens \(name)’s shelf")
    }

    /// This month's friendly race: pages and books, with who is ahead and how long is left — the month starts
    /// over on the first, so there is always a fresh one to win.
    private func monthRace(you: BMCompareMember, them: BMCompareMember, themName: String,
                           month: String) -> some View {
        let race = BMChallenge.month(you: you, them: them, themName: themName, month: month)
        let title = BMChallenge.monthTitle(month).map { "\($0) challenge" } ?? "This month"
        return BMSection(title: title) {
            Text(race.headline)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(race.leader == .tie ? Color.ptMuted : Color.ptAccent)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 4)
                .padding(.top, 8)
            ForEach(race.rows) { row in
                raceBars(row, themName: themName)
            }
        }
    }

    private func raceBars(_ row: BMCompareRow, themName: String) -> some View {
        let top = max(row.you, row.them, 1)
        return VStack(alignment: .leading, spacing: 6) {
            Text(row.label)
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.8)
                .textCase(.uppercase)
                .foregroundStyle(Color.ptMuted)
            raceBar(value: row.you, top: top, ahead: row.leader == .you, name: "You")
            raceBar(value: row.them, top: top, ahead: row.leader == .them, name: themName)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.label): You \(BMNumber.grouped(row.you)), \(themName) \(BMNumber.grouped(row.them))")
    }

    private func raceBar(value: Int, top: Int, ahead: Bool, name: String) -> some View {
        HStack(spacing: 10) {
            Text(name)
                .font(.caption)
                .foregroundStyle(Color.ptMuted)
                .lineLimit(1)
                .frame(width: 60, alignment: .leading)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.ptRaised)
                    Capsule()
                        .fill(ahead ? Color.ptAccent : Color.ptMuted.opacity(0.6))
                        .frame(width: value > 0 ? max(4, proxy.size.width * CGFloat(value) / CGFloat(top)) : 0)
                }
            }
            .frame(height: 6)
            Text(BMNumber.grouped(value))
                .font(.ptFolio(.caption))
                .foregroundStyle(Color.primary)
                .frame(minWidth: 36, alignment: .trailing)
        }
    }

    /// The two of you side by side, as a table rather than numbers floating in a wide card: a row per measure,
    /// whoever leads it in the accent colour, the two names opening each shelf.
    private func figures(you: BMCompareMember, them: BMCompareMember, themName: String, year: Int) -> some View {
        let rows = BMChallenge.rows(you: you, them: them)
        return BMSection(title: "\(year) so far") {
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("Measure")
                        .font(.caption)
                        .foregroundStyle(Color.ptMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    shelfLink("You", to: .chapter(.shelf), ahead: true)
                    shelfLink(themName, to: .partnerShelf, ahead: false)
                }
                .padding(.vertical, 8)
                BMRule()
                ForEach(rows) { row in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(row.label)
                            .font(.subheadline)
                            .foregroundStyle(Color.ptMuted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        figureValue(row.you, suffix: row.suffix, ahead: row.leader == .you)
                        figureValue(row.them, suffix: row.suffix, ahead: row.leader == .them)
                    }
                    .padding(.vertical, 9)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(row.label): You \(BMNumber.grouped(row.you))\(row.suffix), "
                        + "\(themName) \(BMNumber.grouped(row.them))\(row.suffix)")
                    BMRule()
                }
            }
        }
    }

    /// A column's name in the comparison's head, opening that reader's shelf.
    private func shelfLink(_ name: String, to destination: BMDestination, ahead: Bool) -> some View {
        NavigationLink(value: destination) {
            Text(name)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(ahead ? Color.ptAccent : Color.ptMuted)
                .frame(width: 72, alignment: .trailing)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityHint(name == "You" ? "Opens your shelf" : "Opens \(name)’s shelf")
    }

    private func figureValue(_ value: Int, suffix: String, ahead: Bool) -> some View {
        Text("\(BMNumber.grouped(value))\(suffix)")
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .foregroundStyle(ahead ? Color.ptAccent : Color.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(width: 72, alignment: .trailing)
    }
}

/// The other reader's shelf, as the page their name opens on Together (`BMDestination.partnerShelf`): their card —
/// who, where they are across the suite (a tap opens that app), their year and figures — then their whole shelf,
/// searched, filtered by shelf and ordered as the web's Together page orders it (`BMTheirShelfView`), each book
/// opening its page with their status and rating. A shelf with no books says so.
struct BMTheirShelfPage: View {
    @Environment(AppRouter.self) private var router
    @State private var shelf: BMTheirShelf?
    @State private var books: [BMTheirBook] = []
    @State private var hasMore = false
    @State private var page = 1
    @State private var partner: BMPartner?
    @State private var failure: String?
    @State private var filter: BMTheirShelfView.Filter = .all
    @State private var order: BMTheirShelfView.Order = .updated
    @State private var query = ""
    @State private var search = ""
    @State private var loaded = false
    @State private var loadingMore = false
    @Namespace private var chips
    private let bookMaster = BookMaster.shared

    /// What the shelf on screen was asked for: a change to any of it starts again from the first page.
    private struct Ask: Hashable {
        var filter: BMTheirShelfView.Filter
        var order: BMTheirShelfView.Order
        var search: String
    }

    var body: some View {
        BMPageScroll(above: "Together", title: title, deck: deck, folio: folio, refresh: { await load() }) {
            if let shelf {
                card(shelf)
                controls(shelf)
                if !loaded {
                    BMLoading()
                } else if let failure {
                    BMFailure(message: failure) { Task { await load() } }
                } else if books.isEmpty {
                    empty
                } else {
                    list
                }
            } else if let failure {
                BMFailure(message: failure) { Task { await load() } }
            } else {
                BMLoading()
            }
        }
        .searchable(text: $query, prompt: "Search \(shelf?.name ?? "their") shelf…")
        .task(id: query) { await settle() }
        .task(id: Ask(filter: filter, order: order, search: search)) { await load() }
        .task {
            guard partner == nil else { return }
            partner = try? await bookMaster.fetchTogether().partner
        }
    }

    private var title: String {
        shelf?.name.map { "\($0)’s shelf" } ?? "Their shelf"
    }

    private var deck: String? {
        guard let shelf else { return nil }
        return "\(BMNumber.grouped(shelf.booksThisYear)) books · "
            + "\(BMNumber.grouped(shelf.pagesThisYear)) pages this year."
    }

    private var folio: String? {
        guard loaded, let shelf else { return nil }
        let count = BMTheirShelfView.count(filter, counts: shelf.counts) ?? books.count
        guard count > 0 else { return nil }
        return count == 1 ? "1 book" : "\(count) books"
    }

    /// Their card: who, where they are across the suite (a tap opens that app), their year and figures.
    private func card(_ shelf: BMTheirShelf) -> some View {
        let stats = shelf.stats
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(shelf.name ?? "The other reader")
                        .font(.ptSerif(.title2))
                        .accessibilityAddTraits(.isHeader)
                    Text("Level \(shelf.level ?? 1)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.ptAccent)
                    if let partner, let where_ = BMPresence.whereabouts(partner.apps) {
                        presenceLine(where_)
                    }
                }
                Spacer(minLength: 8)
                if let year = shelf.year {
                    Text("\(BMNumber.grouped(shelf.booksThisYear)) book\(shelf.booksThisYear == 1 ? "" : "s") in \(year)")
                        .font(.footnote)
                        .foregroundStyle(Color.ptMuted)
                        .multilineTextAlignment(.trailing)
                }
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 4) {
                BMFigure(title: "Books read", value: BMNumber.grouped(stats.booksFinished),
                         symbol: "checkmark.seal.fill")
                BMFigure(title: "Pages read", value: BMNumber.grouped(stats.totalPages), symbol: "doc.text.fill")
                BMFigure(title: "Streak", value: stats.currentStreak == 1 ? "1 day" : "\(stats.currentStreak) days",
                         symbol: "flame.fill")
                BMFigure(title: "Best streak",
                         value: stats.longestStreak == 1 ? "1 day" : "\(stats.longestStreak) days",
                         symbol: "trophy.fill")
            }
            BMRule()
        }
        .padding(.bottom, 4)
    }

    /// Where they are across the suite: one line, an icon and the words every app uses; a tap opens that app
    /// at the screen they are on — Quest Log and Kindred in the in-app browser, BookMaster and this app here.
    private func presenceLine(_ where_: BMWhereabouts) -> some View {
        let text = BMPresence.text(where_)
        return Button { open(BMPresence.link(where_)) } label: {
            HStack(spacing: 5) {
                Image(systemName: where_.app.symbol)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(where_.online ? Color.ptAccent : Color.ptMuted)
                Text(text)
                    .font(.caption)
                    .foregroundStyle(Color.ptMuted)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .padding(.top, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(text)
        .accessibilityHint("Opens \(where_.app.name)")
    }

    private func open(_ link: BMPresenceLink) {
        switch link {
        case let .chapter(page):
            router.showBookMaster(page)
        case .chat:
            router.showChat = true
        case let .web(app, url):
            router.browser = BMWebLaunch(app: app, url: url)
        case let .tab(tab):
            switch tab {
            case .library: router.tab = .library
            case .reading: router.tab = .reading
            case .bookmaster: router.tab = .bookmaster
            }
        case .settings:
            router.showSettings = true
        }
    }

    /// How the shelf is ordered and filtered: the order's menu, and the shelves as chips with their counts — a
    /// shelf with nothing on it stays out of the way, unless it is the one showing.
    private func controls(_ shelf: BMTheirShelf) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Menu {
                    Picker("Order", selection: $order) {
                        ForEach(BMTheirShelfView.Order.allCases) { Text($0.title).tag($0) }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.footnote.weight(.semibold))
                        .ptChip(false)
                }
                .accessibilityLabel("Order")
                .accessibilityValue(order.title)
                ForEach(BMTheirShelfView.filters) { f in
                    let count = BMTheirShelfView.count(f, counts: shelf.counts)
                    if f == .all || count == nil || (count ?? 0) > 0 || filter == f {
                        Button { filter = f } label: {
                            Text(chipTitle(f, count: count))
                                .font(.footnote.weight(.semibold))
                                .ptChip(filter == f, in: chips)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(filter == f ? .isSelected : [])
                    }
                }
            }
            .padding(.vertical, 2)
        }
        .ptAnimation(.spring(duration: 0.35), value: filter)
    }

    private func chipTitle(_ f: BMTheirShelfView.Filter, count: Int?) -> String {
        guard let count else { return f.title }
        return "\(f.title) \(count)"
    }

    /// Their shelf as it is filtered and ordered: each book its jacket, title, author, their standing on it and
    /// their stars, opening its page; more of it behind a button while there is more.
    private var list: some View {
        LazyVStack(spacing: 0) {
            ForEach(books) { book in
                row(book)
            }
            if hasMore {
                Button { Task { await more() } } label: {
                    HStack(spacing: 6) {
                        if loadingMore { ProgressView().controlSize(.small) }
                        Text(loadingMore ? "Loading…" : "Show more").font(.footnote.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }
                .buttonStyle(.plain)
                .disabled(loadingMore)
                .foregroundStyle(Color.ptAccent)
                .accessibilityLabel("Show more of \(shelf?.name ?? "their") shelf")
            }
        }
    }

    private func row(_ book: BMTheirBook) -> some View {
        NavigationLink(value: BMDestination.book(.book(book.bookId))) {
            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 12) {
                    BMCover(urls: book.coverURLs, title: book.title, author: book.author, width: 44)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(book.title)
                            .font(.ptSerif(.headline))
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        if let author = book.author, !author.isEmpty {
                            Text(author)
                                .font(.caption)
                                .foregroundStyle(Color.ptMuted)
                                .lineLimit(1)
                        }
                        HStack(spacing: 8) {
                            BMStatusBadge(status: book.status)
                            if let rating = book.rating {
                                BMStars(rating: rating, size: 10)
                            } else if book.status == "reading", let percent = BMPercent.label(book.percent) {
                                Text(percent).font(.ptFolio(.caption2)).foregroundStyle(Color.ptMuted)
                            } else if book.status == "read", let finished = BMNumber.day(book.finishDate) {
                                Text(finished).font(.ptFolio(.caption2)).foregroundStyle(Color.ptMuted)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.forward")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.ptMuted.opacity(0.7))
                        .accessibilityHidden(true)
                }
                .padding(.vertical, 12)
                BMRule()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(book.title)
    }

    @ViewBuilder
    private var empty: some View {
        if search.isEmpty {
            PTEmpty {
                Label("Nothing on Their Shelf", systemImage: "books.vertical")
            } description: {
                Text("When \(shelf?.name ?? "the other reader") adds books, they show up here.")
            }
            .padding(.top, 30)
        } else {
            PTEmpty.search(text: search)
                .padding(.top, 30)
        }
    }

    /// The search a moment after the typing stops: a keystroke cancels the wait before it, and a cleared field
    /// asks again at once.
    private func settle() async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            if !search.isEmpty { search = "" }
            return
        }
        try? await Task.sleep(nanoseconds: 300_000_000)
        guard !Task.isCancelled, trimmed != search else { return }
        search = trimmed
    }

    /// The first page of the shelf as it is asked for; an answer to shelf that has since been asked for again
    /// is dropped.
    private func load() async {
        let ask = Ask(filter: filter, order: order, search: search)
        do {
            let fresh = try await bookMaster.fetchTheirShelf(
                query: BMTheirShelfView.query(filter: filter, order: order, search: search, page: 1))
            guard !Task.isCancelled, ask == Ask(filter: filter, order: order, search: search) else { return }
            shelf = fresh
            books = fresh.books
            hasMore = fresh.hasMore
            page = 1
            failure = nil
            loaded = true
        } catch {
            guard !Task.isCancelled else { return }
            failure = error.localizedDescription
            loaded = true
        }
    }

    /// The next page of the shelf the list is showing, put on at its end: an answer to a shelf that has since
    /// been asked for again is dropped.
    private func more() async {
        guard hasMore, !loadingMore else { return }
        loadingMore = true
        defer { loadingMore = false }
        let ask = Ask(filter: filter, order: order, search: search)
        let next = page + 1
        do {
            let fresh = try await bookMaster.fetchTheirShelf(
                query: BMTheirShelfView.query(filter: filter, order: order, search: search, page: next))
            guard ask == Ask(filter: filter, order: order, search: search), page + 1 == next else { return }
            books += fresh.books
            hasMore = fresh.hasMore
            page = next
            if let counts = fresh.counts { shelf?.counts = counts }
        } catch {
            bookMaster.notice = error.localizedDescription
        }
    }
}

/// The reading figures the Reading tab shows — one history with BookMaster's (`ReadingLog`, `ReadingHistorySync`), so
/// what this page says agrees with BookMaster's Progress and Wrapped.
struct BMPhoneStatsPage: View {
    @ObservedObject private var log = ReadingLog.shared

    private var stats: ReadingStats { log.stats }

    var body: some View {
        BMPageScroll(above: "Progress", title: "On This iPhone",
                     deck: "The reading record, shared with BookMaster — sittings from here and there in one history.", refresh: {}) {
            // the day against its goal, the streak and the week — the card the Reading tab shows, with the goals it
            // sets and the fuller sheet behind it
            ReadingGoalCard()
            figures
            chart
            books
        }
    }

    /// The week, all time and the best run.
    private var figures: some View {
        HStack(alignment: .top, spacing: 12) {
            BMFigure(title: "This week", value: ReadingStats.duration(minutes: stats.minutesLast7Days))
            BMFigure(title: "All time", value: ReadingStats.duration(minutes: stats.minutesTotal))
            BMFigure(title: "Best", value: stats.longestStreak == 1 ? "1 day" : "\(stats.longestStreak) days")
        }
    }

    /// The fortnight, oldest first, today last — or a word where there is nothing to chart yet.
    @ViewBuilder
    private var chart: some View {
        let days = stats.daily
        let most = days.map(\.minutes).max() ?? 0
        // the figure the fortnight holds, and the days it was read on: the header counts the days the chart
        // draws, not every sitting ever, and says the time it charts, not the last seven days of it
        let total = days.reduce(0) { $0 + $1.minutes }
        let read = days.filter { $0.minutes >= ReadingStats.streakMinutes }.count
        if total <= 0 || days.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Nothing Charted Yet").font(.ptSerif(.headline))
                Text("Read a little, and the last 14 days fill in here.")
                    .font(.footnote)
                    .foregroundStyle(Color.ptMuted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 12)
        } else {
            BMSection(title: "Last 14 days", folio: read == 1 ? "1 day" : "\(read) days") {
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(days) { day in
                        VStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(day.minutes > 0 ? Color.ptAccent : Color.ptRaised)
                                .frame(height: most > 0 ? max(4, 84 * day.minutes / most) : 4)
                            Text(day.date.formatted(.dateTime.day()))
                                .font(.system(size: 9))
                                .foregroundStyle(Color.ptMuted)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .bottom)
                .padding(.top, 10)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Last 14 days: \(ReadingStats.duration(minutes: total))")
            }
        }
    }

    /// The books the time went into, most first.
    @ViewBuilder
    private var books: some View {
        if !stats.perBook.isEmpty {
            BMSection(title: "Your books", folio: "\(stats.perBook.count)") {
                ForEach(stats.perBook.prefix(8)) { total in
                    VStack(spacing: 0) {
                        HStack(spacing: 10) {
                            Image(systemName: total.audio ? "headphones" : "book")
                                .font(.caption)
                                .foregroundStyle(Color.ptMuted)
                            Text(total.title).font(.ptSerif(.subheadline)).lineLimit(1)
                            Spacer(minLength: 8)
                            Text(ReadingStats.duration(minutes: total.minutes))
                                .font(.ptFolio(.caption))
                                .foregroundStyle(Color.ptMuted)
                        }
                        .padding(.vertical, 10)
                        BMRule()
                    }
                }
            }
        }
    }
}
