import Foundation

/// BookMaster's reading history, brought home (`Checks/bookmaster` covers the rules in `ReadingHistorySync`).
///
/// The bridge's `GET sessions` hands back the reader's sittings with their BookMaster ids, the book each belongs to,
/// the pages or listening time and the date, and BookMaster's finishes and re-reads. `pullHistory` joins them to the
/// phone's own log under the same ids, so Reading Stats, streaks, the Reading tab, Book Info's Your History, Year in
/// Books, the phone's Wrapped figures and the reading reminders count one history — and BookMaster's Progress and
/// Wrapped count the same sittings the phone pushed. It runs beside the shelf pull (`pullShelf`).
extension BookMaster {
    /// Pull the reader's shared history and join it to the reading log (`ReadingLog.applyRemote`). Any sitting removed
    /// here that BookMaster has not yet confirmed is sent first, so a pull right after a removal cannot bring it back.
    func pullHistory(into library: LibraryStore) async {
        guard let user else { return }
        #if DEBUG
        if isFake { return }
        #endif
        await flushHistoryRemovals()
        guard let (data, status) = try? await get("sessions", query: ["username": user.username]),
              (200..<300).contains(status),
              let history = try? JSONDecoder().decode(BMHistory.self, from: data),
              self.user?.username == user.username
        else { return }
        ReadingLog.shared.applyRemote(history, library: library, shelfPins: Set(shelfRows.map(\.userBookId)))
    }

    /// Send the sittings taken out of the reading log here (`ReadingLog.pendingRemovals`) to BookMaster — the
    /// bridge's `remove`, kind session. A row already gone (404) is as good as removed; a network failure leaves it
    /// parked for the next pull.
    func flushHistoryRemovals() async {
        guard user != nil else { return }
        #if DEBUG
        if isFake { return }
        #endif
        for remote in ReadingLog.shared.pendingRemovals {
            guard let account = user?.username else { return }
            do {
                try await removeEntry(kind: "session", id: remote)
                guard self.user?.username == account else { return }
                ReadingLog.shared.removalConfirmed(remote)
            } catch let error as BMError {
                if case let .server(code, _) = error, code == 404 { ReadingLog.shared.removalConfirmed(remote) }
            } catch {
                // it waits for the next pull
            }
        }
    }
}
