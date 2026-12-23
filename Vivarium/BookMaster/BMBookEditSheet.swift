import PhotosUI
import SwiftUI
import UIKit

/// What an edit saved on a BookMaster book's page did: the catalogue facts that changed (sent, or parked, through
/// the bridge's `edit-book`), the copy's (sent through its `shelf` route), the row the shelf write answered and
/// the cover BookMaster now serves (pushed through its `cover` route) — so the page and the shelf show it at once.
struct BMBookEditResult {
    var changes: [String: Any]
    var copy: [String: Any]
    var row: BMShelfRow?
    var cover: BMCoverReply.Cover?
    var jpeg: Data?
}

/// Editing a BookMaster shelf book from its page: the shared catalogue's facts — title, author, pages, year, ISBN,
/// genres and blurb — a new cover, and the copy's own format and, for an audiobook, its length. Saving sends only
/// what changed: the facts through the bridge's `edit-book` (laid over BookMaster's row as it stands then — the rule
/// the app's Book Info edits keep: a field left alone keeps BookMaster's value, a cleared one is cleared there too,
/// genres are tidied to ten), the copy through its `shelf` route and the cover through its `cover` route. Cancel
/// leaves both unchanged.
struct BMBookEditSheet: View {
    let row: BMShelfRow
    let catalogue: BMCatalogue?
    let ref: BMBookRef
    let onSaved: (BMBookEditResult) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var author: String
    @State private var pages: String
    @State private var year: String
    @State private var isbn: String
    @State private var genres: String
    @State private var summary: String
    @State private var format: String
    @State private var length: String
    @State private var pickedImage: UIImage?
    @State private var photo: PhotosPickerItem?
    @State private var showLookup = false
    @State private var saving = false
    @State private var failure: String?
    private let bookMaster = BookMaster.shared

    init(row: BMShelfRow, catalogue: BMCatalogue?, ref: BMBookRef,
         onSaved: @escaping (BMBookEditResult) -> Void) {
        self.row = row
        self.catalogue = catalogue
        self.ref = ref
        self.onSaved = onSaved
        let details = BMCatalogueEdit.details(row, catalogue: catalogue)
        _title = State(initialValue: details.title)
        _author = State(initialValue: details.author)
        _pages = State(initialValue: details.pages.map(String.init) ?? "")
        _year = State(initialValue: details.year ?? "")
        _isbn = State(initialValue: details.isbn ?? "")
        _genres = State(initialValue: details.genres.joined(separator: ", "))
        _summary = State(initialValue: details.description ?? "")
        let copy = BMCatalogueEdit.copy(row)
        _format = State(initialValue: copy.format)
        _length = State(initialValue: copy.audioMinutes.map { BMNumber.clock(Double($0)) } ?? "")
    }

    var body: some View {
        NavigationStack {
            PTForm {
                coverSection
                factsSection
                Section(head: "Description") {
                    TextField("A few lines about the book", text: $summary, axis: .vertical)
                        .lineLimit(3...10)
                }
                genresSection
                copySection
                if let failure {
                    Section { Text(failure).font(.footnote).foregroundStyle(Color.ptDanger) }
                }
            }
            .navigationTitle("Edit Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!canSave || saving)
                }
            }
            .sheet(isPresented: $showLookup) {
                BookLookupSheet(
                    book: probe,
                    seeded: (title: title, author: author, isbn: isbn),
                    coverOnly: true,
                    onPick: { candidate, _ in scan(candidate) },
                    onPickCropped: { image in pickedImage = image })
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    // MARK: Cover

    /// The cover: the jacket the book wears, or the one chosen here — from the photos or from the catalogues — with
    /// the undo back to what it wore.
    private var coverSection: some View {
        Section {
            HStack(spacing: 12) {
                if let pickedImage {
                    Image(uiImage: pickedImage)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 70, height: 105)
                        .ptBound(pages: false, wrap: pickedImage)
                } else {
                    BMCover(urls: row.coverURLs, title: row.title, author: row.author, width: 70)
                }
                if pickedImage != nil {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("New cover").font(.subheadline.weight(.medium))
                        Text("Shows on BookMaster and on your shelf.")
                            .font(.caption)
                            .foregroundStyle(Color.ptMuted)
                        Button("Undo") {
                            pickedImage = nil
                            photo = nil
                        }
                        .font(.subheadline)
                    }
                }
                Spacer(minLength: 0)
            }
            PhotosPicker(selection: $photo, matching: .images) {
                Label("Choose from Photos…", systemImage: "photo")
            }
            Button { showLookup = true } label: {
                Label("Look Up Online…", systemImage: "magnifyingglass")
            }
        } header: {
            PTRunningHead(title: "Cover")
        } footer: {
            Text("You both share one entry per book, so the cover changes for both of you.")
        }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    pickedImage = image
                }
            }
        }
    }

    /// A jacket the lookup answered with: its image, put where a chosen photo goes.
    private func scan(_ candidate: MetadataCandidate) {
        Task {
            if let image = await CoverFetch.firstImage(in: candidate.coverURLs) {
                pickedImage = image
            }
        }
    }

    /// A stand-in book for the lookup sheet: the words as the form holds them, the pin and the identifiers the
    /// shelf row carries, and the copy's format — a lookup searches as the copy is read.
    private var probe: Book {
        var book = Book(id: UUID(), title: title.isEmpty ? row.title : title,
                        author: author.isEmpty ? (row.author ?? "") : author,
                        fileName: format == "audio" ? "lookup.m4b" : "lookup.epub",
                        fileNames: [], addedAt: Date())
        book.isbn = ISBN.normalize(isbn) ?? row.isbn
        book.openLibraryId = row.openLibraryId ?? catalogue?.openLibraryId
        book.bookmasterId = row.userBookId
        return book
    }

    // MARK: Details

    private var factsSection: some View {
        Section {
            TextField("Title", text: $title)
                .textInputAutocapitalization(.words)
            TextField("Author", text: $author)
                .textInputAutocapitalization(.words)
            TextField("Year", text: $year)
                .keyboardType(.numberPad)
            TextField("Pages", text: $pages)
                .keyboardType(.numberPad)
            TextField("ISBN", text: $isbn)
                .keyboardType(.numbersAndPunctuation)
                .autocorrectionDisabled()
        } header: {
            PTRunningHead(title: "Book")
        } footer: {
            Text("BookMaster keeps one entry per book, so these correct it for both of you.")
        }
    }

    private var genresSection: some View {
        Section {
            TextField("Science Fiction, Classics", text: $genres)
                .autocorrectionDisabled()
        } header: {
            PTRunningHead(title: "Genres")
        } footer: {
            Text("Comma separated, up to ten. Sent to BookMaster with the book's details.")
        }
    }

    // MARK: The copy

    private var copySection: some View {
        Section {
            Picker("Format", selection: $format) {
                Text("E-book").tag("ebook")
                Text("Audiobook").tag("audio")
            }
            .pickerStyle(.segmented)
            if format == "audio" {
                TextField("Length", text: $length)
                    .keyboardType(.numbersAndPunctuation)
                    .autocorrectionDisabled()
            }
        } header: {
            PTRunningHead(title: "Your Copy")
        } footer: {
            Text(lengthFooter)
        }
    }

    private var lengthFooter: String {
        guard format == "audio" else {
            return "The format, and an audiobook's length, are yours alone — the other reader's copy can be the other."
        }
        if lengthValue == nil {
            return "Hours and minutes, like 10:05, or whole minutes — 1 to 6,000."
        }
        return "Hours and minutes, like 10:05. Leave it empty to track in percent."
    }

    /// The length as typed when the copy is an audiobook: `.some(nil)` clears it, nil when it cannot be read.
    private var lengthValue: Int?? {
        format == "audio" ? BMCatalogueEdit.audioLength(length) : .some(nil)
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty
            && !author.trimmingCharacters(in: .whitespaces).isEmpty
            && lengthValue != nil
    }

    // MARK: Saving

    private func save() {
        guard canSave, !saving else { return }
        let was = BMCatalogueEdit.details(row, catalogue: catalogue)
        var now = was
        now.title = title.trimmingCharacters(in: .whitespaces)
        now.author = author.trimmingCharacters(in: .whitespaces)
        now.pages = Int(pages.trimmingCharacters(in: .whitespaces)).flatMap { $0 > 0 ? $0 : nil }
        let yearText = year.trimmingCharacters(in: .whitespaces)
        now.year = yearText.isEmpty ? nil : yearText
        now.isbn = ISBN.normalize(isbn)
        let blurb = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        now.description = blurb.isEmpty ? nil : blurb
        now.genres = BMCatalogueEdit.typed(genres)
        let changes = BMCatalogueEdit.changes(from: was, to: now)
        let hadCopy = BMCatalogueEdit.copy(row)
        var wantsCopy = hadCopy
        wantsCopy.format = format
        if format == "audio", let parsed = lengthValue { wantsCopy.audioMinutes = parsed }
        let copy = BMCatalogueEdit.copyChanges(from: hadCopy, to: wantsCopy)
        let jpeg = pickedImage.flatMap(upload)
        guard !changes.isEmpty || !copy.isEmpty || jpeg != nil else {
            dismiss()
            return
        }
        saving = true
        failure = nil
        Task {
            do {
                var updated: BMShelfRow?
                if !copy.isEmpty {
                    let pinned = copy.keys.contains("audio_minutes")
                    let reply = try await bookMaster.shelve(
                        pin: row.userBookId,
                        format: copy["format"] as? String,
                        audioMinutes: pinned ? .some(copy["audio_minutes"] as? Int) : nil)
                    updated = reply.userBook
                }
                if !changes.isEmpty {
                    await bookMaster.pushCatalogueEdit(pin: row.userBookId, changes: changes)
                }
                var cover: BMCoverReply.Cover?
                var sent: Data?
                if let jpeg {
                    let state = CoverState(source: .pick, at: CoverRule.now(), square: false)
                    if let answer = await bookMaster.pushCover(ref: ref, jpeg: jpeg, state: state) {
                        cover = answer.cover
                        sent = jpeg
                        if let cover = answer.cover { bookMaster.noteRowCover(row.userBookId, cover) }
                    } else {
                        bookMaster.notice = "Saved. The new cover wasn’t sent to BookMaster."
                    }
                }
                let result = BMBookEditResult(changes: changes, copy: copy, row: updated, cover: cover,
                                              jpeg: sent)
                onSaved(result)
                dismiss()
            } catch {
                self.failure = error.localizedDescription
                saving = false
            }
        }
    }

    /// The cover as it goes up to BookMaster: at most `CoverRule.uploadPixels` on its long side, as JPEG — and
    /// smaller again when the image would be more than one request takes (`LibraryStore.coverUpload`'s rule).
    private func upload(_ image: UIImage) -> Data? {
        let w = CGFloat(image.cgImage?.width ?? Int(image.size.width))
        let h = CGFloat(image.cgImage?.height ?? Int(image.size.height))
        guard w > 0, h > 0 else { return image.jpegData(compressionQuality: 0.85) }
        let long = max(w, h)
        let scale = long > CGFloat(CoverRule.uploadPixels) ? CGFloat(CoverRule.uploadPixels) / long : 1
        let size = CGSize(width: max(1, (w * scale).rounded()), height: max(1, (h * scale).rounded()))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format)
            .image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        for quality in [0.82, 0.72, 0.65] {
            if let jpeg = resized.jpegData(compressionQuality: quality), jpeg.count * 4 / 3 < 1_350_000 {
                return jpeg
            }
        }
        return resized.jpegData(compressionQuality: 0.5)
    }
}
