import SwiftUI
import UniformTypeIdentifiers

/// Picking a Goodreads or StoryGraph export in Files — a copy the app reads once and throws away, never the
/// file in Files itself. The CSV's words stay on the phone: only the parsed rows go to BookMaster.
@MainActor
enum BMImportPicker {
    private static let picker = DocumentPicker(log: "import")

    static func present(_ read: @escaping (URL) async -> Void) {
        picker.present("Goodreads export", types: [.commaSeparatedText, .plainText], many: false) { urls in
            guard let url = urls.first else { return }
            await read(url)
            urls.forEach { DocumentPicker.discard($0) }
        }
    }
}

/// Import from Goodreads — BookMaster's Goodreads and StoryGraph CSV import, in Find a Book's add flow:
/// choose the export in Files, see what it holds before anything is written (the total, what is new, what is
/// already on the shelf and on each shelf, a few samples), then "Import N" shelves the rows through the
/// bridge and reports what landed, what was already there and any new badges. The CSV is parsed on the phone
/// and never leaves it; what the export lacked — covers, blurbs and genres — fills in through the app's lookup.
struct BMImportView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var library: LibraryStore
    @State private var preview: BMImportPreview?
    @State private var rows: [BMImport.Row] = []
    @State private var skipped: [BMImport.Skipped] = []
    @State private var report: BMImportReply?
    @State private var badges: [BMAchievement] = []
    @State private var reading = false
    @State private var importing = false
    @State private var error: String?
    private let bookMaster = BookMaster.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 14) {
                        BMRunningHead(above: "Find a Book")
                        BMMasthead(title: "Import from Goodreads",
                                   deck: "Bring your books across from Goodreads or StoryGraph.")
                    }
                    if let report {
                        reportCard(report)
                    } else if let preview {
                        previewCard(preview)
                    } else {
                        chooseCard
                    }
                    actions
                    PTListEnd()
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 30)
                .ptReadableWidth()
            }
            .ptPage()
            .ptSoftScrollEdges()
            .navigationTitle("Import from Goodreads")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .interactiveDismissDisabled(reading || importing)
    }

    // MARK: - Before the file

    private var chooseCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                PTIconTile(systemImage: "tray.and.arrow.down.fill", size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Bring a whole library across")
                        .font(.ptSerif(.headline))
                    Text("Goodreads or StoryGraph export")
                        .font(.caption)
                        .foregroundStyle(Color.ptMuted)
                }
                Spacer(minLength: 0)
            }
            Text("In Goodreads: open goodreads.com/review/import and press Export Library. In StoryGraph: Manage Account → Export. Then choose the CSV file — it is read on this phone, and nothing is saved until you confirm.")
                .font(.subheadline)
                .foregroundStyle(Color.ptMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ptCard(cornerRadius: 24)
    }

    // MARK: - What the file holds

    private func previewCard(_ preview: BMImportPreview) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                PTIconTile(systemImage: "tray.and.arrow.down.fill", size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ready to Import")
                        .font(.ptDisplay(.title3))
                    Text("Nothing has been saved yet.")
                        .font(.caption)
                        .foregroundStyle(Color.ptMuted)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                BMFigure(title: "Total", value: "\(preview.total)")
                BMFigure(title: "New", value: "\(preview.willAdd)")
                BMFigure(title: "On the shelf", value: "\(preview.alreadyHave)")
            }
            let shelves = preview.shelves
            if !shelves.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Where they land")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.ptMuted)
                    BMFlow(spacing: 8) {
                        ForEach(shelves, id: \.status) { shelf in
                            Text("\(shelf.count) \(shelf.status.label)")
                                .font(.footnote.weight(.semibold))
                                .ptChip(false)
                                .accessibilityLabel("\(shelf.count) \(shelf.status.label)")
                        }
                    }
                }
            }
            if !preview.sample.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("A few of them")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.ptMuted)
                    ForEach(Array(preview.sample.enumerated()), id: \.offset) { _, sample in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(sample.title)
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                Text(sample.author)
                                    .font(.caption)
                                    .foregroundStyle(Color.ptMuted)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 8)
                            if let rating = sample.rating {
                                BMStars(rating: rating, size: 9)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("\(sample.title), \(sample.author)")
                    }
                    if preview.total > preview.sample.count {
                        Text("…and \(preview.total - preview.sample.count) more.")
                            .font(.caption)
                            .foregroundStyle(Color.ptMuted)
                    }
                }
            }
            if !skipped.isEmpty {
                skippedLine(skipped, future: true)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ptCard(cornerRadius: 24)
    }

    // MARK: - What landed

    private func reportCard(_ report: BMImportReply) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                PTIconTile(systemImage: "checkmark.seal.fill", size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(reportTitle(report))
                        .font(.ptDisplay(.title3))
                        .fixedSize(horizontal: false, vertical: true)
                    if report.duplicates > 0 {
                        Text("\(report.duplicates) \(report.duplicates == 1 ? "was" : "were") already on your shelf.")
                            .font(.subheadline)
                            .foregroundStyle(Color.ptMuted)
                    }
                }
                Spacer(minLength: 0)
            }
            if !badges.isEmpty || report.badgeCount > 0 {
                BMRule()
                VStack(alignment: .leading, spacing: 8) {
                    Text("New badges")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.ptMuted)
                    if !badges.isEmpty {
                        ForEach(Array(badges.enumerated()), id: \.offset) { _, badge in
                            HStack(spacing: 8) {
                                Text(badge.icon ?? "🏆")
                                Text(badge.name ?? "Badge earned")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .accessibilityElement(children: .combine)
                        }
                    } else {
                        Text("\(report.badgeCount) new \(report.badgeCount == 1 ? "badge" : "badges") earned.")
                            .font(.subheadline.weight(.semibold))
                    }
                }
            }
            if !skipped.isEmpty {
                skippedLine(skipped, future: false)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ptCard(cornerRadius: 24)
    }

    private func reportTitle(_ report: BMImportReply) -> String {
        if report.imported == 0 {
            return report.total == 0 ? "Nothing Imported" : "Nothing New to Import"
        }
        return "Imported \(report.imported) \(report.imported == 1 ? "Book" : "Books")"
    }

    private func skippedLine(_ skipped: [BMImport.Skipped], future: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "exclamationmark.triangle")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.ptWarning)
                .accessibilityHidden(true)
            Text("\(skipped.count) \(skipped.count == 1 ? "row" : "rows") \(future ? "will be skipped" : "skipped") (\(skipped.first?.reason ?? "unreadable")).")
                .font(.footnote)
                .foregroundStyle(Color.ptMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Actions

    @ViewBuilder
    private var actions: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let error { errorLine(error) }
            if report != nil {
                Button { dismiss() } label: {
                    Text("Done").frame(maxWidth: .infinity)
                }
                .ptButtonStyle(prominent: true)
                .accessibilityLabel("Done importing")
            } else if let preview {
                Button { confirm(preview) } label: {
                    HStack(spacing: 8) {
                        if importing { ProgressView().tint(Color.ptOnAccent) }
                        Text(importing ? "Importing…" : (preview.willAdd == 0 ? "Nothing New to Add" : "Import \(preview.willAdd)"))
                    }
                    .frame(maxWidth: .infinity)
                }
                .ptButtonStyle(prominent: true)
                .disabled(importing || preview.willAdd == 0)
                .accessibilityLabel(preview.willAdd == 0 ? "Nothing new to add" : "Import \(preview.willAdd) books")
                Button { choose() } label: {
                    Text("Choose a Different File").frame(maxWidth: .infinity)
                }
                .ptButtonStyle()
                .disabled(importing)
            } else {
                Button { choose() } label: {
                    HStack(spacing: 8) {
                        if reading { ProgressView().tint(Color.ptOnAccent) }
                        Text(reading ? "Reading your export…" : "Choose CSV File")
                    }
                    .frame(maxWidth: .infinity)
                }
                .ptButtonStyle(prominent: true)
                .disabled(reading)
                .accessibilityLabel(reading ? "Reading your export" : "Choose CSV file")
            }
        }
    }

    private func errorLine(_ message: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.footnote)
                .foregroundStyle(Color.ptDanger)
                .accessibilityHidden(true)
            Text(message)
                .font(.footnote)
                .foregroundStyle(Color.ptDanger)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Error: \(message)")
    }

    // MARK: - Reading and importing

    private func choose() {
        guard !reading, !importing else { return }
        BMImportPicker.present { url in
            await read(url)
        }
    }

    private func read(_ url: URL) async {
        error = nil
        preview = nil
        report = nil
        badges = []
        rows = []
        skipped = []
        reading = true
        defer { reading = false }
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize
        if let size, size > BMImport.maxBytes {
            error = "File too large (5MB maximum)"
            return
        }
        guard let data = try? Data(contentsOf: url) else {
            error = "That file couldn’t be read from Files."
            return
        }
        guard let text = BMImport.text(from: data) else {
            error = "That file isn’t text this phone can read."
            return
        }
        let parsed = BMImport.parse(text)
        if let problem = BMImport.problem(parsed) {
            error = problem
            return
        }
        skipped = parsed.skipped
        rows = parsed.books
        do {
            preview = try await bookMaster.previewImport(parsed.books)
        } catch {
            rows = []
            skipped = []
            self.error = error.localizedDescription
        }
    }

    private func confirm(_ preview: BMImportPreview) {
        guard !importing, preview.willAdd > 0 else { return }
        let rows = self.rows
        let before = Set(bookMaster.shelfRows.map(\.userBookId))
        importing = true
        error = nil
        Task { @MainActor in
            defer { importing = false }
            do {
                let reply = try await bookMaster.importRows(rows)
                // the shelf and the tab refresh before the report says what landed
                let pulled = await bookMaster.pullShelf(into: library)
                var earned = reply.newAchievements
                if earned.isEmpty, !reply.achievementIDs.isEmpty {
                    earned = await bookMaster.badges(for: reply.achievementIDs)
                }
                self.badges = earned
                self.report = reply
                self.preview = nil
                if pulled {
                    let fresh = bookMaster.shelfRows.filter { !before.contains($0.userBookId) }
                    if !fresh.isEmpty {
                        // what the export lacked fills in through the app's lookup afterwards, in the background
                        Task { @MainActor in
                            await bookMaster.fillImported(fresh)
                        }
                    }
                }
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
