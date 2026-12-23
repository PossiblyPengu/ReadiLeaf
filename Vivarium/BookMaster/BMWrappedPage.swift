import SwiftUI

/// Wrapped — the year in books, drawn as a page of the almanac: what was read, the year's marks (the longest book, the
/// fastest, the longest sitting, the first and the last), the favourite genre and day, and the year month by month.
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
                marks(wrapped)
                months(wrapped)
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

    /// The year's figures: books, pages and sittings, as an almanac's table is ruled.
    private func figures(_ w: BMWrapped) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(w.booksRead)").font(.ptFigure(.largeTitle))
                Text(w.booksRead == 1 ? "book" : "books").font(.headline).foregroundStyle(Color.ptMuted)
                Spacer(minLength: 8)
                Text("in \(String(w.year))").font(.ptFolio(.subheadline)).foregroundStyle(Color.ptMuted)
            }
            Text("\(BMNumber.grouped(w.pagesRead)) pages in \(BMNumber.grouped(w.sessions)) sittings")
                .font(.subheadline.weight(.semibold))
            BMRule()
        }
        .accessibilityElement(children: .combine)
    }

    private struct Line: Identifiable {
        var title: String
        var symbol: String
        var mark: BMWrapped.Mark
        var id: String { title }
    }

    @ViewBuilder
    private func marks(_ w: BMWrapped) -> some View {
        let dated = { (mark: BMWrapped.Mark) in BMWrapped.Mark(title: mark.title, detail: BMNumber.day(mark.detail)) }
        let candidates: [(String, String, BMWrapped.Mark?)] = [
            ("Longest book", "book.closed.fill", w.longestBook),
            ("Fastest read", "hare.fill", w.fastestBook),
            ("Longest sitting", "clock.fill", w.longestSitting),
            ("First started", "flag.fill", w.firstStarted.map(dated)),
            ("Last finished", "checkmark.seal.fill", w.lastFinished.map(dated)),
        ]
        let lines = candidates.compactMap { c in c.2.map { Line(title: c.0, symbol: c.1, mark: $0) } }
        let genre = w.topGenre
        let day = w.bestDay
        if !lines.isEmpty || genre != nil || day != nil {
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
                HStack(alignment: .top, spacing: 12) {
                    if let genre { BMFigure(title: "Favourite genre", value: genre) }
                    if let day { BMFigure(title: "Best day", value: day) }
                }
            }
        }
    }

    private func months(_ w: BMWrapped) -> some View {
        let all = w.allMonths
        let letters = ["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"]
        let busiest = all.max { $0.pages < $1.pages }
        return BMSection(title: "Month by month") {
            VStack(alignment: .leading, spacing: 8) {
                BMBars(values: all.map { Double($0.pages) }, labels: letters, height: 100)
                if let busiest, busiest.pages > 0 {
                    Text("Most pages in \(BMNumber.month(busiest.month)): \(BMNumber.grouped(busiest.pages))")
                        .font(.caption)
                        .foregroundStyle(Color.ptMuted)
                }
            }
            .padding(.top, 10)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(all.map { "\(BMNumber.month($0.month)): \($0.pages) pages" }.joined(separator: ", "))
        }
    }
}



/// A year in books as one picture to share: the year and its books on the poured surface, then its pages and sittings,
/// and the year's marks (the longest book first) — on the app's paper, in the year in books' card's look. Rendered at
/// 360 × 640, three times its size for the sharing.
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
        VStack(alignment: .leading, spacing: 14) {
            hero
            HStack(spacing: 10) {
                figure("Pages", BMNumber.grouped(wrapped.pagesRead))
                figure("Sittings", "\(wrapped.sessions)")
            }
            VStack(alignment: .leading, spacing: 8) {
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
        add("First started", wrapped.firstStarted, dated: true)
        add("Last finished", wrapped.lastFinished, dated: true)
        if let genre = wrapped.topGenre, !genre.isEmpty {
            out.append(Mark(label: "Favourite genre", value: genre))
        }
        if let day = wrapped.bestDay, !day.isEmpty {
            out.append(Mark(label: "Best day", value: day))
        }
        return out
    }
}
