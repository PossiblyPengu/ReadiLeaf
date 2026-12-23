import Foundation
import UIKit

/// Goodreads and StoryGraph import on BookMaster's shelf: the rows parsed on the phone go through the bridge's
/// `import` — counted first, then shelved — the shelf and the tab refresh, and what the export lacked (its
/// covers, blurbs and genres) fills in through the app's lookup (`MetadataLookup`) afterwards.
extension BookMaster {
    /// What the export holds, counted by BookMaster without writing anything: the rows parsed here, how many
    /// are already on the shelf and how many are new, the shelf each will land on and a few samples.
    func previewImport(_ rows: [BMImport.Row]) async throws -> BMImportPreview {
        let data = try await write("import", ["rows": rows.map(\.json), "preview": true])
        return try JSONDecoder().decode(BMImportPreview.self, from: data)
    }

    /// Shelve the rows parsed here — the file never leaves the phone, only the books do. Answers with what
    /// was imported, what was already on the shelf and any badges it earned.
    func importRows(_ rows: [BMImport.Row]) async throws -> BMImportReply {
        let data = try await write("import", ["rows": rows.map(\.json)])
        return try JSONDecoder().decode(BMImportReply.self, from: data)
    }

    /// The badges a reply names only by id (a BookMaster from before the bridge hydrated them): looked up in
    /// the badge wall for their names and icons.
    func badges(for ids: [String]) async -> [BMAchievement] {
        guard !ids.isEmpty, let wall = try? await fetchBadges() else { return [] }
        let wanted = Set(ids)
        return wall.filter { wanted.contains($0.id) }.map {
            BMAchievement(id: $0.id, name: $0.name, icon: $0.icon)
        }
    }

    /// Fill what an import's export lacked — its cover, blurb and genres — through the app's lookup
    /// (`MetadataLookup.sureMatch`, the agreement that only the book itself fills a gap). Three books at a time;
    /// a row that already has one keeps it, and what the lookup finds goes up to BookMaster (`edit-book` for the
    /// blurb and genres, `cover` for the jacket) and into the cached shelf.
    func fillImported(_ rows: [BMShelfRow]) async {
        guard isLinked, syncEnabled, !rows.isEmpty else { return }
        #if DEBUG
        if isFake { return }
        #endif
        let pending = rows.filter { row in
            row.coverUrl == nil
                || (row.description ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || (row.genres ?? []).isEmpty
        }
        guard !pending.isEmpty else { return }
        var next = 0
        await withTaskGroup(of: Void.self) { group in
            func start() {
                guard next < pending.count else { return }
                let row = pending[next]
                next += 1
                group.addTask { @MainActor in
                    await self.fillImported(row)
                }
            }
            for _ in 0 ..< min(3, pending.count) { start() }
            for await _ in group { start() }
        }
    }

    private func fillImported(_ row: BMShelfRow) async {
        guard isLinked, syncEnabled else { return }
        var probe = Book(id: UUID(), title: row.title, author: row.author ?? "", fileName: "import",
                          fileNames: [], addedAt: Date())
        probe.isbn = row.isbn
        guard let match = await MetadataLookup.sureMatch(for: probe) else { return }
        // the shelf may have moved on: read the row as it stands now, and fill only what is still missing
        guard let current = shelfRows.first(where: { $0.userBookId == row.userBookId }) else { return }
        var changes: [String: Any] = [:]
        let blurb = (current.description ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if blurb.isEmpty, !match.summary.isEmpty {
            changes["description"] = BMCatalogueEdit.capped(match.summary)
        }
        if (current.genres ?? []).isEmpty, !match.genres.isEmpty {
            let genres = BMCatalogueEdit.cleaned(match.genres)
            if !genres.isEmpty { changes["genres"] = genres }
        }
        if !changes.isEmpty {
            await pushCatalogueEdit(pin: current.userBookId, changes: changes)
        }
        if current.coverUrl == nil,
           let image = await MetadataLookup.jacketImage(from: match.coverURLs),
           let jpeg = image.jpegData(compressionQuality: 0.85) {
            let ref = BMBookRef(title: current.title, author: current.author ?? "", isbn: current.isbn,
                                 openLibraryId: current.openLibraryId, userBookId: current.userBookId)
            let state = CoverState(source: .found, at: CoverRule.now(), square: false)
            if let reply = await pushCover(ref: ref, jpeg: jpeg, state: state) {
                noteRowCover(current.userBookId, reply.cover)
            }
        }
    }
}
