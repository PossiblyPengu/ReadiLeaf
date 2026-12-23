import SwiftUI

/// Adding a book by hand from Find a Book — BookMaster's path for anything the catalogues don't have: the shared
/// catalogue's facts (title, author, pages, year, ISBN, genres and blurb) and the shelf to put it on. Adding
/// shelves it through the bridge's `shelf` route — matching a book already there instead of duplicating it — and
/// answers with its row so its page opens like any other's. A blank title or author is refused, the genres are
/// tidied as every edit tidies them, and Cancel adds nothing.
struct BMAddByHandSheet: View {
    let onAdded: (BMShelfRow) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var author = ""
    @State private var pages = ""
    @State private var year = ""
    @State private var isbn = ""
    @State private var genres = ""
    @State private var summary = ""
    @State private var shelf: BMShelfStatus = .wantToRead
    @State private var adding = false
    @State private var failure: String?
    private let bookMaster = BookMaster.shared

    /// The shelves a book can be added straight onto — you cannot set aside a book you have not started.
    private static let shelves: [BMShelfStatus] = [.wantToRead, .reading, .read]

    private var canAdd: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty
            && !author.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            PTForm {
                shelfSection
                factsSection
                Section(head: "Description") {
                    TextField("A few lines about the book", text: $summary, axis: .vertical)
                        .lineLimit(3...10)
                }
                genresSection
                if let failure {
                    Section { Text(failure).font(.footnote).foregroundStyle(Color.ptDanger) }
                }
            }
            .navigationTitle("Add a Book")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { add() }
                        .disabled(!canAdd || adding)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    /// The shelf the book lands on — asked, like every other add (a book already on BookMaster's shelf is
    /// moved there instead of a second copy being made).
    private var shelfSection: some View {
        Section {
            Picker("Shelf", selection: $shelf) {
                ForEach(Self.shelves) { status in Text(status.label).tag(status) }
            }
            .pickerStyle(.segmented)
        } header: {
            PTRunningHead(title: "Shelf")
        } footer: {
            Text("It opens its page once it is on the shelf.")
        }
    }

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
            Text("A title and an author are needed. BookMaster keeps one entry per book, so a book the catalogues have is matched rather than added twice.")
        }
    }

    private var genresSection: some View {
        Section {
            TextField("Science Fiction, Classics", text: $genres)
                .autocorrectionDisabled()
        } header: {
            PTRunningHead(title: "Genres")
        } footer: {
            Text("Comma separated, up to ten. Tidied as the app's other edits tidy them.")
        }
    }

    /// Shelves the book through the bridge's `shelf` route, with what the form holds tidied as every edit tidies
    /// it, and hands the row answered back so its page opens.
    private func add() {
        guard canAdd, !adding else { return }
        let details = BMCatalogueEdit.Details(
            title: title, author: author,
            pages: Int(pages.trimmingCharacters(in: .whitespaces)).flatMap { $0 > 0 ? $0 : nil },
            year: year, isbn: isbn, description: summary, genres: BMCatalogueEdit.typed(genres))
        guard let ref = BMCatalogueEdit.handmade(details) else { return }
        let chosen = shelf
        adding = true
        failure = nil
        Task {
            do {
                let answer = try await bookMaster.shelve(ref: ref, status: chosen)
                guard let row = answer.userBook else {
                    self.failure = "BookMaster didn’t answer with the book."
                    self.adding = false
                    return
                }
                onAdded(row)
                dismiss()
            } catch {
                self.failure = error.localizedDescription
                self.adding = false
            }
        }
    }
}
