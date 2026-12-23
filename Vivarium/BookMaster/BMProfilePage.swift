import SwiftUI

/// Profile — the reader on BookMaster, drawn as a page of the almanac: the name the other reader sees (changed here),
/// the counts, every quote and note kept, the library exported as a spreadsheet, in Goodreads' layout or as
/// BookMaster's archive (with the steps to take the Goodreads file there), the chat and the other apps, and
/// BookMaster's own site for whatever it has that is not drawn here.
struct BMProfilePage: View {
    /// Which export is being made, so its button says so and the others wait.
    private enum Exported: Equatable {
        case csv, goodreads, json
    }

    @Environment(AppRouter.self) private var router
    @State private var overview: BMOverview?
    @State private var renaming = false
    @State private var newName = ""
    @State private var exporting: Exported?
    @State private var goodreadsFile: String?
    @State private var shareItem: ShareItem?
    private let bookMaster = BookMaster.shared

    var body: some View {
        BMPageScroll(above: "BookMaster", title: name,
                     deck: "The reader — the name the other reader sees, the quotes you keep and the library’s export.",
                     refresh: load) {
            if let stats = overview?.stats { figures(stats) }
            section("The reader") {
                Button {
                    newName = name
                    renaming = true
                } label: {
                    row("Change Name", symbol: "pencil")
                }
                .buttonStyle(PressableStyle())
            }
            section("Your words") {
                NavigationLink(value: BMDestination.kept) {
                    row("Quotes & notes", symbol: "quote.opening")
                }
                .buttonStyle(PressableStyle())
            }
            section("Export your library") {
                Button { export(.csv) } label: {
                    row(exporting == .csv ? "Exporting…" : "Spreadsheet (CSV)", symbol: "tablecells")
                }
                .buttonStyle(PressableStyle())
                Button { export(.goodreads) } label: {
                    row(exporting == .goodreads ? "Exporting…" : "Goodreads", symbol: "tray.and.arrow.up")
                }
                .buttonStyle(PressableStyle())
                Button { export(.json) } label: {
                    row(exporting == .json ? "Exporting…" : "BookMaster archive (JSON)", symbol: "archivebox")
                }
                .buttonStyle(PressableStyle())
            }
            .disabled(exporting != nil)
            if let goodreadsFile {
                BMSection(title: "Move it to Goodreads") {
                    BMGoodreadsExportSteps(fileName: goodreadsFile, downloading: exporting == .goodreads,
                                           onDownloadAgain: { export(.goodreads) })
                }
            }
            section("The suite") {
                Button { router.showChat = true; Notifier.shared.noteChatOpened() } label: {
                    row("Chat", symbol: "bubble.left.and.bubble.right.fill")
                }
                .buttonStyle(PressableStyle())
                ForEach(BMWebApp.allCases.filter { $0 != .bookmaster }) { app in
                    Button { router.browser = BMWebLaunch(app: app, url: nil) } label: {
                        row(app.name, symbol: app.symbol)
                    }
                    .buttonStyle(PressableStyle())
                }
                Button { router.browser = BMWebLaunch(app: .bookmaster, url: nil) } label: {
                    row("BookMaster on the web", symbol: "safari")
                }
                .buttonStyle(PressableStyle())
                Button { router.showSettings = true } label: {
                    row("Account, sync & notifications", symbol: "gearshape.fill")
                }
                .buttonStyle(PressableStyle())
            }
        }
        .task { await load() }
        .alert("Your Name", isPresented: $renaming) {
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Save") { rename() }
        } message: {
            Text("What the other reader sees, in every app.")
        }
        .sheet(item: $shareItem) { ShareSheet(items: [$0.url]) }
    }

    private func load() async {
        if let fresh = try? await bookMaster.fetchOverview() { overview = fresh }
    }

    private var name: String { bookMaster.user?.displayName ?? bookMaster.user?.username ?? "Reader" }

    private func figures(_ h: BMHeadline) -> some View {
        HStack(alignment: .top, spacing: 12) {
            BMFigure(title: "Finished", value: BMNumber.grouped(h.booksFinished))
            BMFigure(title: "Streak", value: h.currentStreak == 1 ? "1 day" : "\(h.currentStreak) days")
            BMFigure(title: "Quotes", value: BMNumber.grouped(h.quotesSaved))
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: @escaping () -> Content) -> some View {
        BMSection(title: title) {
            content()
        }
    }

    private func row(_ title: String, symbol: String) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                PTIconTile(systemImage: symbol, size: 32)
                Text(title).font(.subheadline.weight(.semibold))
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

    private func rename() {
        let wanted = newName
        bookMaster.attempt { try await bookMaster.rename(wanted) }
    }

    /// The library as BookMaster exports it, into a file for the share sheet (Files, Numbers, AirDrop). The
    /// Goodreads layout is BookMaster's web file, and the steps to take it to Goodreads show beneath the buttons.
    private func export(_ kind: Exported) {
        exporting = kind
        Task {
            defer { exporting = nil }
            do {
                let data: Data
                let name: String
                switch kind {
                case .csv:
                    data = try await bookMaster.export(csv: true)
                    name = "BookMaster-\(day()).csv"
                case .json:
                    data = try await bookMaster.export(csv: false)
                    name = "BookMaster-\(day()).json"
                case .goodreads:
                    data = try await bookMaster.exportGoodreads()
                    name = BMGoodreadsExport.fileName()
                }
                let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
                try data.write(to: url, options: .atomic)
                if kind == .goodreads { goodreadsFile = name }
                shareItem = ShareItem(url: url)
            } catch {
                bookMaster.notice = error.localizedDescription
            }
        }
    }

    /// The day the spreadsheet and the archive are named for, as the app always named them.
    private func day() -> String {
        BMNumber.day(ISO8601DateFormatter().string(from: Date()))?.replacingOccurrences(of: " ", with: "-") ?? "export"
    }
}

/// Every quote and note kept, newest first, searchable — each can be copied, shared or taken back.
struct BMKeptPage: View {    @State private var kept: [BMKept]?
    @State private var failure: String?
    @State private var query = ""
    @State private var removing: String?
    private let bookMaster = BookMaster.shared

    var body: some View {
        BMPageScroll(above: "Profile", title: "Quotes & Notes",
                     deck: "Every quote and note you kept, newest first.", refresh: load) {
            if let kept {
                let words = query.lowercased().split(separator: " ").map(String.init)
                let shown = kept.filter { entry in
                    let hay = "\(entry.content) \(entry.title ?? "") \(entry.author ?? "")".lowercased()
                    return words.allSatisfy { hay.contains($0) }
                }
                if kept.isEmpty {
                    PTEmpty {
                        Label("No Quotes Yet", systemImage: "quote.opening")
                    } description: {
                        Text("Quotes you keep from your books — here, in the reader, or in BookMaster — gather here.")
                    }
                } else if shown.isEmpty {
                    PTEmpty.search(text: query)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(shown) { entry in
                            card(entry)
                        }
                    }
                }
            } else if let failure {
                BMFailure(message: failure) { Task { await load() } }
            } else {
                BMLoading()
            }
        }
        .navigationTitle("Quotes & Notes")
        .searchable(text: $query, prompt: "Words, book or author")
        .task { await load() }
    }

    private func load() async {
        do {
            kept = try await bookMaster.fetchKept()
            failure = nil
        } catch {
            if kept == nil { failure = error.localizedDescription }
        }
    }

    @ViewBuilder
    private func card(_ entry: BMKept) -> some View {
        let shared = entry.isNote ? entry.content
            : "“\(entry.content)”" + (entry.title.map { " — \($0)\(entry.author.map { ", \($0)" } ?? "")" } ?? "")
        let card = BMKeptCard(entry: entry, showsBook: true)
            .contextMenu {
                Button { UIPasteboard.general.string = entry.content } label: { Label("Copy", systemImage: "doc.on.doc") }
                ShareLink(item: shared) { Label("Share", systemImage: "square.and.arrow.up") }
                Button(role: .destructive) { removing = entry.id } label: {
                    Label(entry.isNote ? "Remove Note" : "Remove Quote", systemImage: "trash")
                }
            }
            .modifier(BMEntryDialog(id: entry.id, title: entry.isNote ? "Remove this note?" : "Remove this quote?",
                                    removing: $removing) { remove(entry) })
        if let pin = entry.userBookId {
            NavigationLink(value: BMDestination.book(.pin(pin))) { card }
                .buttonStyle(PressableStyle())
        } else {
            card
        }
    }

    private func remove(_ entry: BMKept) {
        removing = nil
        bookMaster.attempt {
            try await bookMaster.removeEntry(kind: "quote", id: entry.id)
            kept?.removeAll { $0.id == entry.id }
        }
    }
}
