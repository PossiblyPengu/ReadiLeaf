import SwiftUI

/// Find a Book — BookMaster's search and discovery, drawn as a page of the almanac: the catalogues (Hardcover first,
/// then Open Library and Apple Books, through `CatalogueSearch`, as BookMaster's own search goes), a barcode, a book
/// no catalogue has added by hand, a Goodreads or StoryGraph export (`BMImportView`), and before anything is typed
/// the TBR Randomizer (`BMTBRRandomizer`) and what to look for — the other reader's loved finishes, and the authors
/// and subjects of this shelf. A hit already on the shelf opens its page; any other goes on a shelf from here.
struct BMFindPage: View {
    @Environment(AppRouter.self) private var router
    @State private var query = ""
    @State private var reply: CatalogueReply?
    @State private var searching = false
    @State private var picks: BMPicks?
    @State private var scanning = false
    @State private var addingByHand = false
    @State private var importing = false
    @State private var adding: Set<String> = []
    private let bookMaster = BookMaster.shared

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        BMPageScroll(chapter: .find, title: "Find a Book",
                     deck: "Search the catalogues, scan a barcode, add a book by hand, or import from Goodreads.",
                     refresh: loadPicks) {
            if trimmed.isEmpty {
                scanRow
                handmadeRow
                importRow
                BMTBRRandomizer()
                if let picks { discover(picks) }
            } else {
                results
            }
        }
        .searchable(text: $query, prompt: "Title, author or ISBN")
        .task(id: trimmed) { await search(trimmed) }
        .task { await loadPicks() }
        .fullScreenCover(isPresented: $scanning) {
            BMScanView { code in query = code }
        }
        .sheet(isPresented: $addingByHand) {
            BMAddByHandSheet { row in
                router.bmPath.append(.book(.pin(row.userBookId)))
            }
        }
        .sheet(isPresented: $importing) { BMImportView() }
    }

    private func loadPicks() async {
        if let fresh = try? await bookMaster.fetchPicks() { picks = fresh }
    }

    /// The catalogues, asked a moment after typing stops: a keystroke cancels the search before it.
    private func search(_ text: String) async {
        guard !text.isEmpty else {
            reply = nil
            searching = false
            return
        }
        try? await Task.sleep(nanoseconds: 450_000_000)
        guard !Task.isCancelled else { return }
        searching = true
        // Hardcover leads, asked beside the others (it holds the token; with none it is not asked)
        async let hardcover = HardcoverClient.search(text, perPage: 20)
        let others = await CatalogueSearch.search(text)
        let lead = (await hardcover).hits.map(CatalogueHit.init(hardcover:))
        var answer = CatalogueSearch.leadWithHardcover(lead, others, query: text)
        guard !Task.isCancelled else { return }
        CatalogueSearch.pin(&answer.books, to: bookMaster.shelfRows)
        reply = answer
        searching = false
    }

    private var scanRow: some View {
        Button { scanning = true } label: {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    PTIconTile(systemImage: "barcode.viewfinder", size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Scan a Barcode").font(.ptSerif(.headline))
                        Text("Find a book from the ISBN on its back").font(.caption).foregroundStyle(Color.ptMuted)
                    }
                    Spacer()
                    Image(systemName: "chevron.forward")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.ptMuted.opacity(0.7))
                }
                .padding(.vertical, 10)
                BMRule()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
    }

    /// BookMaster's by-hand path: a book no catalogue has, typed in and shelved from here.
    private var handmadeRow: some View {
        Button { addingByHand = true } label: {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    PTIconTile(systemImage: "square.and.pencil", size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Add a Book by Hand").font(.ptSerif(.headline))
                        Text("For anything the catalogues don’t have").font(.caption).foregroundStyle(Color.ptMuted)
                    }
                    Spacer()
                    Image(systemName: "chevron.forward")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.ptMuted.opacity(0.7))
                }
                .padding(.vertical, 10)
                BMRule()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
    }

    /// BookMaster's Goodreads and StoryGraph import: a whole library brought across from an export.
    private var importRow: some View {
        Button { importing = true } label: {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    PTIconTile(systemImage: "tray.and.arrow.down.fill", size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Import from Goodreads").font(.ptSerif(.headline))
                        Text("Bring a whole library across from Goodreads or StoryGraph")
                            .font(.caption).foregroundStyle(Color.ptMuted)
                            .lineLimit(2).multilineTextAlignment(.leading)
                    }
                    Spacer()
                    Image(systemName: "chevron.forward")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.ptMuted.opacity(0.7))
                }
                .padding(.vertical, 10)
                BMRule()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityHint("Choose the CSV export in Files")
    }

    @ViewBuilder
    private func discover(_ picks: BMPicks) -> some View {
        if !picks.partnerPicks.isEmpty {
            BMSection(title: "\(picks.partnerName ?? "The other reader") loved", folio: "\(picks.partnerPicks.count)") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(picks.partnerPicks) { pick in
                            Button { query = [pick.title, pick.author ?? ""].joined(separator: " ") } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    BMCover(urls: pick.coverURLs, title: pick.title, author: pick.author, width: 84)
                                    Text(pick.title)
                                        .font(.caption.weight(.semibold))
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                    if let rating = pick.rating { BMStars(rating: rating, size: 9) }
                                }
                                .frame(width: 84, alignment: .leading)
                            }
                            .buttonStyle(PressableStyle())
                            .accessibilityLabel(pick.title)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        if !picks.authors.isEmpty {
            BMSection(title: "More by authors you read") {
                BMChips(words: picks.authors) { query = $0 }
            }
        }
        if !picks.subjects.isEmpty {
            BMSection(title: "Subjects you like") {
                BMChips(words: picks.subjects) { query = $0 }
            }
        }
    }

    @ViewBuilder
    private var results: some View {
        if let reply {
            if let corrected = reply.correctedTo {
                Button { query = corrected } label: {
                    Text("Did you mean \(Text(corrected).bold())?")
                }
                .font(.subheadline)
            }
            if reply.failed {
                BMFailure(message: "The catalogues couldn’t be reached.") { Task { await search(trimmed) } }
            } else if reply.books.isEmpty {
                PTEmpty.search(text: trimmed)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(reply.books, id: \.key) { hit($0) }
                }
            }
        } else if searching || !trimmed.isEmpty {
            BMLoading()
        }
    }

    /// A hit: what it is, and either its page (it is on the shelf) or the shelves to put it on.
    @ViewBuilder
    private func hit(_ hit: CatalogueHit) -> some View {
        let card = HStack(alignment: .top, spacing: 12) {
            BMCover(urls: hit.coverURLs, title: hit.title, author: hit.author, width: 48)
            VStack(alignment: .leading, spacing: 4) {
                Text(hit.title)
                    .font(.ptSerif(.headline))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(hit.author).font(.caption).foregroundStyle(Color.ptMuted).lineLimit(1)
                Text([hit.publishedYear.map { String($0) }, hit.totalPages.map { "\($0) pages" }].compactMap { $0 }
                        .joined(separator: " · "))
                    .font(.ptFolio(.caption2))
                    .foregroundStyle(Color.ptMuted)
                if let status = hit.status { BMStatusBadge(status: status) }
            }
            Spacer(minLength: 0)
        }
        if let pin = hit.userBookId {
            NavigationLink(value: BMDestination.book(.pin(pin))) {
                VStack(spacing: 0) {
                    card.padding(.vertical, 12)
                    BMRule()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
        } else {
            VStack(spacing: 0) {
                HStack(alignment: .center, spacing: 8) {
                    card
                    Menu {
                        ForEach(BMShelfStatus.allCases, id: \.rawValue) { status in
                            Button(status.label) { add(hit, as: status) }
                        }
                    } label: {
                        Image(systemName: adding.contains(hit.key) ? "ellipsis" : "plus")
                            .font(.headline)
                            .frame(width: 40, height: 40)
                    }
                    .menuStyle(.button)
                    .ptButtonStyle(prominent: true)
                    .disabled(adding.contains(hit.key))
                    .accessibilityLabel("Add \(hit.title) to a shelf")
                }
                .padding(.vertical, 12)
                BMRule()
            }
        }
    }

    /// Onto the shelf the way BookMaster's own add does, with what the catalogue knows; the hit then opens its page.
    private func add(_ hit: CatalogueHit, as status: BMShelfStatus) {
        adding.insert(hit.key)
        let ref = BMBookRef(title: hit.title, author: hit.author, isbn: hit.isbn,
                            openLibraryId: hit.openLibraryId.isEmpty ? nil : hit.openLibraryId,
                            bookDescription: hit.summary, publishedYear: hit.publishedYear, totalPages: hit.totalPages,
                            genres: hit.genres.isEmpty ? nil : hit.genres)
        var extra: [String: Any] = [:]
        if let cover = hit.coverUrl { extra["cover_url"] = cover }
        bookMaster.attempt {
            defer { adding.remove(hit.key) }
            let answer = try await bookMaster.shelve(ref: ref, status: status, extra: extra)
            if let row = answer.userBook, var shown = reply, let i = shown.books.firstIndex(where: { $0.key == hit.key }) {
                shown.books[i].userBookId = row.userBookId
                shown.books[i].bookId = row.bookId
                shown.books[i].status = row.status
                reply = shown
            }
            bookMaster.notice = "“\(hit.title)” is on your \(status.label) shelf."
        }
    }
}
