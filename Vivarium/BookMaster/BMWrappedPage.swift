import SwiftUI

/// Wrapped — the year in books, drawn as a page of the almanac: what was read and the time it took, the shelf of books
/// finished, the year's marks (the longest book, the fastest, the longest sitting, the top rated, the first and the
/// last), the genres and authors it leaned on, the year month by month, and how it compares with the year before.
/// Share beside the year picker draws the year on screen as one picture (`BMWrappedCard`) for the share sheet; a year
/// with no books yet draws none and says so.
struct BMWrappedPage: View {
    @State private var year = Calendar.current.component(.year, from: Date())
    @State private var wrapped: BMWrapped?
    @State private var failure: String?
    /// The year drawn to share, and whether Share was asked of a year with no books yet.
    @State private var shared: SharedImage?
    @State private var noPicture = false
    private let bookMaster = BookMaster.shared

    private var years: [Int] {
        let now = Calendar.current.component(.year, from: Date())
        return Array((now - 5)...now).reversed()
    }

    var body: some View {
        BMPageScroll(chapter: .wrapped, title: "Your year in books",
                     deck: "What you read, month by month, in \(String(year)).", refresh: load) {
            yearPicker
            if let wrapped, wrapped.year == year {
                figures(wrapped)
                shelf(wrapped)
                marks(wrapped)
                tastes(wrapped)
                months(wrapped)
                comparison(wrapped)
            } else if let failure {
                BMFailure(message: failure) { Task { await load() } }
            } else {
                BMLoading()
            }
        }
        .task(id: year) { await load() }
        .sheet(item: $shared) { ShareSheet(items: [$0.image]) }
        .alert("No picture yet", isPresented: $noPicture) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("There are no books in \(String(year)) yet — there is nothing to share for it.")
        }
    }

    /// Which year: the last six, newest first — and Share beside it, drawing the year on screen.
    private var yearPicker: some View {
        HStack(alignment: .center, spacing: 8) {
            PTEyebrow("Year", colour: .ptMuted)
            Spacer(minLength: 8)
            Button { shareYear() } label: {
                Label("Share", systemImage: "square.and.arrow.up")
                    .font(.footnote.weight(.semibold))
                    .ptChip(false)
            }
            .buttonStyle(.plain)
            .disabled(wrapped?.year != year)
            .accessibilityLabel("Share \(String(year)) as a picture")
            Menu {
                Picker("Year", selection: $year) {
                    ForEach(years, id: \.self) { Text(String($0)).tag($0) }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(String(year)).font(.ptSerif(.headline))
                    Image(systemName: "chevron.down").font(.caption.weight(.bold))
                }
                .ptChip(false)
            }
            .accessibilityLabel("Year")
            .accessibilityValue(String(year))
        }
    }

    /// Draw the year on screen as one picture — the app's paper and leaf green, in the year in books' card's look —
    /// and hand it to the share sheet. A year with no books yet draws none and says so.
    private func shareYear() {
        guard let w = wrapped, w.year == year else { return }
        guard w.booksRead > 0 else {
            noPicture = true
            return
        }
        let renderer = ImageRenderer(content: BMWrappedCard(wrapped: w).environment(\.colorScheme, .light))
        renderer.scale = 3
        guard let image = renderer.uiImage else { return }
        shared = SharedImage(image: image)
    }

    private func load() async {
        do {
            wrapped = try await bookMaster.fetchWrapped(year: year)
            failure = nil
        } catch {
            failure = error.localizedDescription
        }
    }

    /// The year's figures: books and the pages and sittings, then time read, reading days, the longest streak and the
    /// average rating, ruled as an almanac's table is.
    private func figures(_ w: BMWrapped) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(w.booksRead)").font(.ptFigure(.largeTitle))
                Text(w.booksRead == 1 ? "book" : "books").font(.headline).foregroundStyle(Color.ptMuted)
                Spacer(minLength: 8)
                Text("in \(String(w.year))").font(.ptFolio(.subheadline)).foregroundStyle(Color.ptMuted)
            }
            Text("\(BMNumber.grouped(w.pagesRead)) pages in \(BMNumber.grouped(w.sessions)) sittings")
                .font(.subheadline.weight(.semibold))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 4) {
                BMFigure(title: "Time reading", value: BMNumber.minutes(Double(w.totalMinutes)), symbol: "clock.fill")
                BMFigure(title: "Reading days", value: BMNumber.grouped(w.readingDays), symbol: "calendar")
                BMFigure(title: "Longest streak",
                         value: w.longestStreak == 1 ? "1 day" : "\(w.longestStreak) days", symbol: "flame.fill")
                if let rating = w.averageRating {
                    BMFigure(title: "Average rating", value: "\(BMNumber.grouped(rating)) of 5", symbol: "star.fill")
                }
            }
            BMRule()
        }
        .accessibilityElement(children: .combine)
    }

    /// The books finished in the year, jacket first, each opening its own page.
    @ViewBuilder
    private func shelf(_ w: BMWrapped) -> some View {
        if !w.books.isEmpty {
            BMSection(title: "The year’s shelf", folio: "\(w.books.count) book\(w.books.count == 1 ? "" : "s")") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 82), spacing: 12, alignment: .top)],
                          alignment: .leading, spacing: 16) {
                    ForEach(w.books) { book in
                        NavigationLink(value: BMDestination.book(
                            book.userBookId.isEmpty ? BMBookKey.book(book.bookId) : BMBookKey.pin(book.userBookId)
                        )) {
                            shelfCell(book)
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel(book.title)
                        .accessibilityHint("Opens the book")
                    }
                }
                .padding(.top, 12)
            }
        }
    }

    private func shelfCell(_ book: BMWrapped.Book) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            BMCover(urls: book.coverURLs, title: book.title, author: book.author, width: 84)
            Text(book.title)
                .font(.ptSerif(.footnote))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            if let rating = book.rating {
                BMStars(rating: rating, size: 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private struct Line: Identifiable {
        var title: String
        var symbol: String
        var mark: BMWrapped.Mark
        var id: String { title }
    }

    /// The year's marks: its longest, fastest and longest sitting, the book rated highest, the first begun and the
    /// last finished, and the day it read most.
    @ViewBuilder
    private func marks(_ w: BMWrapped) -> some View {
        let dated = { (mark: BMWrapped.Mark) in BMWrapped.Mark(title: mark.title, detail: BMNumber.day(mark.detail)) }
        let candidates: [(String, String, BMWrapped.Mark?)] = [
            ("Longest book", "book.closed.fill", w.longestBook),
            ("Fastest read", "hare.fill", w.fastestBook),
            ("Longest sitting", "clock.fill", w.longestSitting),
            ("Top rated", "star.fill", w.topRated),
            ("First started", "flag.fill", w.firstStarted.map(dated)),
            ("Last finished", "checkmark.seal.fill", w.lastFinished.map(dated)),
        ]
        let lines: [Line] = {
            var out = candidates.compactMap { c in c.2.map { Line(title: c.0, symbol: c.1, mark: $0) } }
            if let day = w.bestDay, !day.isEmpty {
                out.append(Line(title: "Busiest day", symbol: "calendar",
                                mark: BMWrapped.Mark(title: day, detail: "when you read most often")))
            }
            return out
        }()
        if !lines.isEmpty {
            BMSection(title: "The year’s marks") {
                ForEach(lines) { line in
                    VStack(spacing: 0) {
                        HStack(alignment: .top, spacing: 12) {
                            PTIconTile(systemImage: line.symbol, size: 32)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(line.title)
                                    .font(.system(size: 10, weight: .semibold))
                                    .tracking(0.8)
                                    .textCase(.uppercase)
                                    .foregroundStyle(Color.ptMuted)
                                Text(line.mark.title).font(.ptSerif(.headline))
                                if let detail = line.mark.detail {
                                    Text(detail).font(.caption).foregroundStyle(Color.ptMuted)
                                }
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

    /// The genres and authors the year leaned on most, each with a vine for its share of the top.
    @ViewBuilder
    private func tastes(_ w: BMWrapped) -> some View {
        let genres = w.topGenres
        let authors = w.topAuthors
        if !genres.isEmpty || !authors.isEmpty {
            BMSection(title: "What you read") {
                VStack(alignment: .leading, spacing: 16) {
                    if !genres.isEmpty {
                        tally("Favourite genres", "tag.fill", genres)
                    }
                    if !authors.isEmpty {
                        tally("Most read authors", "person.fill", authors)
                    }
                }
                .padding(.top, 10)
            }
        }
    }

    private func tally(_ title: String, _ symbol: String, _ items: [BMWrapped.Tally]) -> some View {
        let top = Array(items.prefix(5))
        let most = max(top.map(\.count).max() ?? 0, 1)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.ptAccent)
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.8)
                    .textCase(.uppercase)
                    .foregroundStyle(Color.ptMuted)
            }
            ForEach(top.indices, id: \.self) { index in
                let item = top[index]
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(index + 1)")
                            .font(.ptFolio(.caption2))
                            .foregroundStyle(Color.ptMuted)
                            .frame(width: 14, alignment: .leading)
                        Text(item.name).font(.ptSerif(.subheadline)).lineLimit(1)
                        Spacer(minLength: 8)
                        Text(item.count == 1 ? "1 book" : "\(item.count) books")
                            .font(.ptFolio(.caption2))
                            .foregroundStyle(Color.ptMuted)
                    }
                    PTVineBar(fraction: Double(item.count) / Double(most))
                        .padding(.leading, 22)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func months(_ w: BMWrapped) -> some View {
        let all = w.allMonths
        let letters = ["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"]
        let byPages = all.contains { $0.pages > 0 }
        let values = all.map { byPages ? $0.pages : $0.sessions }
        let most = values.max() ?? 0
        let busiest = values.firstIndex(of: most)
        return BMSection(title: "Month by month") {
            VStack(alignment: .leading, spacing: 8) {
                BMBars(values: values.map { Double($0) }, labels: letters, height: 100)
                if let busiest, most > 0 {
                    Text(byPages
                         ? "Most pages in \(BMNumber.month(all[busiest].month)): \(BMNumber.grouped(most))"
                         : "Most sittings in \(BMNumber.month(all[busiest].month)): \(BMNumber.grouped(most))")
                        .font(.caption)
                        .foregroundStyle(Color.ptMuted)
                }
            }
            .padding(.top, 10)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(all.map { "\(BMNumber.month($0.month)): \($0.pages) pages, \($0.sessions) sittings" }
                .joined(separator: ", "))
        }
    }

    private struct CompareRow: Identifiable {
        let label: String
        let now: Int
        let before: Int
        var id: String { label }
    }

    /// How this year sits beside the one before it in the three figures that add up fastest.
    private func comparison(_ w: BMWrapped) -> some View {
        let rows = [
            CompareRow(label: "Books", now: w.booksRead, before: w.previousYear.booksRead),
            CompareRow(label: "Pages", now: w.pagesRead, before: w.previousYear.pagesRead),
            CompareRow(label: "Sittings", now: w.sessions, before: w.previousYear.sessions),
        ]
        let anyBefore = rows.contains { $0.before > 0 }
        return BMSection(title: "Against \(String(w.year - 1))") {
            VStack(alignment: .leading, spacing: 0) {
                if !anyBefore {
                    Text("Nothing was logged in \(String(w.year - 1)) — this year is all new.")
                        .font(.footnote)
                        .foregroundStyle(Color.ptMuted)
                        .padding(.vertical, 10)
                }
                ForEach(rows) { row in
                    let diff = row.now - row.before
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(row.label).font(.footnote).foregroundStyle(Color.ptMuted)
                        Spacer(minLength: 8)
                        Text(BMNumber.grouped(row.now)).font(.ptFigure(.title3))
                        if anyBefore {
                            Text("was \(BMNumber.grouped(row.before))")
                                .font(.ptFolio(.caption2))
                                .foregroundStyle(Color.ptMuted)
                            HStack(spacing: 2) {
                                Image(systemName: diff > 0 ? "arrow.up.right"
                                      : (diff < 0 ? "arrow.down.right" : "minus"))
                                    .font(.system(size: 9, weight: .bold))
                                Text(diff > 0 ? "+\(BMNumber.grouped(diff))" : BMNumber.grouped(diff))
                                    .font(.ptFolio(.caption2))
                            }
                            .foregroundStyle(diff > 0 ? Color.ptAccent : Color.ptMuted)
                        }
                    }
                    .padding(.vertical, 10)
                    .accessibilityElement(children: .combine)
                    BMRule()
                }
            }
        }
    }
}

/// A year in books as one picture to share: the year and its books on the poured surface, then its pages and time,
/// reading days and longest streak, and the year's marks (the longest book first, the top rated among them) on the
/// app's paper, in the year in books' card's look. Rendered at 360 × 640, three times its size for the sharing.
struct BMWrappedCard: View {
    let wrapped: BMWrapped

    /// The page's ink: the paper theme's text at its lightest, so the picture reads the same everywhere.
    private var ink: Color { Color(rgb: 0x1D1A14) }
    private var muted: Color { Color(rgb: 0x6B6258) }

    /// One of the year's marks as the picture says it: its name, and what of it there is to say.
    private struct Mark: Identifiable {
        let label: String
        let value: String
        var id: String { label }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            hero
            HStack(spacing: 8) {
                figure("Pages", BMNumber.grouped(wrapped.pagesRead))
                figure("Time", BMNumber.minutes(Double(wrapped.totalMinutes)))
            }
            HStack(spacing: 8) {
                figure("Days read", BMNumber.grouped(wrapped.readingDays))
                figure("Streak", wrapped.longestStreak == 1 ? "1 day" : "\(wrapped.longestStreak) days")
            }
            VStack(alignment: .leading, spacing: 5) {
                ForEach(marks) { mark in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(mark.label).font(.system(size: 12)).foregroundStyle(muted)
                        Spacer(minLength: 0)
                        Text(mark.value)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
            }
            Spacer(minLength: 0)
            Text("Vivarium Reader")
                .font(.system(size: 10, weight: .medium))
                .tracking(1.2)
                .textCase(.uppercase)
                .foregroundStyle(muted)
        }
        .padding(24)
        .frame(width: 360, height: 640, alignment: .topLeading)
        .background(Color(rgb: 0xF8F4ED))
        .environment(\.colorScheme, .light)
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 5) {
            PTEyebrow("Year in Books", colour: .white.opacity(0.92))
            Text(String(wrapped.year))
                .font(.system(size: 52, weight: .bold, design: .serif))
                .foregroundStyle(.white)
            Text(wrapped.booksRead == 1 ? "1 book read" : "\(wrapped.booksRead) books read")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(22)
        .ptHero(cornerRadius: 26)
    }

    private func figure(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 11)).foregroundStyle(muted)
            Text(value)
                .font(.system(size: 22, weight: .bold, design: .serif))
                .foregroundStyle(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(rgb: 0xFFFDFA), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    /// The year's marks, the longest book first — dated marks given a day's name, as the page dates them.
    private var marks: [Mark] {
        var out: [Mark] = []
        func add(_ label: String, _ mark: BMWrapped.Mark?, dated: Bool = false) {
            guard let mark, !mark.title.isEmpty else { return }
            let detail = (dated ? BMNumber.day(mark.detail) : mark.detail).flatMap { $0.isEmpty ? nil : $0 }
            out.append(Mark(label: label, value: detail.map { "\(mark.title) · \($0)" } ?? mark.title))
        }
        add("Longest book", wrapped.longestBook)
        add("Fastest read", wrapped.fastestBook)
        add("Longest sitting", wrapped.longestSitting)
        add("Top rated", wrapped.topRated)
        add("First started", wrapped.firstStarted, dated: true)
        add("Last finished", wrapped.lastFinished, dated: true)
        if let genre = wrapped.topGenres.first?.name ?? wrapped.topGenre, !genre.isEmpty {
            out.append(Mark(label: "Favourite genre", value: genre))
        }
        if let day = wrapped.bestDay, !day.isEmpty {
            out.append(Mark(label: "Best day", value: day))
        }
        return out
    }
}
