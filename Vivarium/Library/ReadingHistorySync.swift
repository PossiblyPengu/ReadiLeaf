import Foundation

/// One sitting as BookMaster keeps it (`reading_sessions`). The bridge's `GET sessions` hands it back with its id, the
/// shelf row and catalogue book it belongs to, the pages read or the listening time, and the date. Pure, so it is
/// checked on Linux.
struct BMHistorySession: Codable, Equatable, Identifiable {
    var id: String
    var userBookId: String?
    var bookId: String?
    var title: String?
    var author: String?
    /// `audio`, `ebook`, `print`, or nil when the row never said.
    var format: String?
    var pagesStart: Int?
    var pagesEnd: Int?
    /// How long it lasted: the logged duration, or the listening time when no duration was logged.
    var minutes: Double?
    /// 0…100 through the book at either end — a percent when the row has no page count, pages over pages otherwise.
    var percentStart: Double?
    var percentEnd: Double?
    /// YYYY-MM-DD in the reader's own zone.
    var sessionDate: String?
    /// When the row reached BookMaster, in UTC ("YYYY-MM-DD HH:MM:SS").
    var createdAt: String?
}

/// One finish — or re-read — as BookMaster keeps it (`reads`): its id, the book and the day it was finished.
struct BMHistoryRead: Codable, Equatable, Identifiable {
    var id: String
    var userBookId: String?
    var bookId: String?
    var title: String?
    var startDate: String?
    var finishDate: String?
    var rating: Int?
}

/// The reader's shared history as the bridge's `GET sessions` answers it.
struct BMHistory: Codable, Equatable {
    var sessions: [BMHistorySession]
    var reads: [BMHistoryRead]
}

/// Joins BookMaster's shared history with the sittings this phone keeps (`ReadingLog`), so the two are one record.
///
/// A sitting is kept under its BookMaster id: the phone's own sitting goes up with that id as its `client_id`, and one
/// BookMaster logged — on the web or in the other apps — comes down as a `ReadingSession` with the same id, so a
/// sitting the phone pushed is never counted twice. Sittings pushed before the ids agreed (or a BookMaster sitting
/// with no local copy) are matched by book, day, minutes and place; a finish (`reads`) with no sitting that reached
/// the end that day becomes a finish marker in the log. A sitting the phone pushed whose row is gone from BookMaster
/// leaves the log too; a book that has left BookMaster's shelf keeps its history here as the phone's own. Pure, so
/// `Checks` runs it.
enum ReadingHistorySync {
    struct Merged: Equatable {
        var sessions: [ReadingSession]
        var changed: Bool
    }

    /// BookMaster's 32-letter hex row id as the UUID this phone keeps the sitting under, and back.
    static func uuid(fromRemote id: String) -> UUID? {
        let hex = id.trimmingCharacters(in: .whitespaces).lowercased()
        guard hex.count == 32, hex.allSatisfy({ $0.isHexDigit }) else { return UUID(uuidString: id) }
        let h = Array(hex)
        func part(_ range: Range<Int>) -> String { String(h[range]) }
        let dashed = [part(0..<8), part(8..<12), part(12..<16), part(16..<20), part(20..<32)].joined(separator: "-")
        return UUID(uuidString: dashed)
    }

    /// The remote id a sitting sent up from here is given (`client_id` in the bridge's session push).
    static func remoteID(for id: UUID) -> String {
        id.uuidString.replacingOccurrences(of: "-", with: "").lowercased()
    }

    /// A "YYYY-MM-DD" day as its three numbers.
    static func dayParts(_ text: String?) -> (year: Int, month: Int, day: Int)? {
        guard let text else { return nil }
        let parts = text.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, parts.allSatisfy({ $0 >= 0 }) else { return nil }
        return (parts[0], parts[1], parts[2])
    }

    /// When a BookMaster sitting ended, as this phone reads it: its own day from `sessionDate` with the time of day
    /// it reached BookMaster (`createdAt`, in UTC), or noon when that day is not the same one — or when the row is
    /// missing a date.
    static func end(of session: BMHistorySession, calendar: Calendar = .current) -> Date? {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        func arrival(_ text: String) -> Date? {
            let parts = text.split(separator: " ")
            guard parts.count >= 2 else { return nil }
            let d = parts[0].split(separator: "-").compactMap { Int($0) }
            let t = parts[1].split(separator: ":").compactMap { Int($0) }
            guard d.count == 3, t.count >= 2 else { return nil }
            return utc.date(from: DateComponents(year: d[0], month: d[1], day: d[2], hour: t[0], minute: t[1],
                                                 second: t.count > 2 ? t[2] : 0))
        }
        guard let day = dayParts(session.sessionDate) else {
            return session.createdAt.flatMap(arrival)
        }
        var parts = DateComponents(year: day.year, month: day.month, day: day.day)
        if let arrived = session.createdAt.flatMap(arrival) {
            let local = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: arrived)
            if local.year == day.year, local.month == day.month, local.day == day.day { return arrived }
            parts.hour = local.hour
            parts.minute = local.minute
        } else {
            parts.hour = 12
            parts.minute = 0
        }
        return calendar.date(from: parts)
    }

    /// The log with BookMaster's history joined to it.
    ///
    /// - `books`: the library, so a remote row is filed under its book's own id when that book is pinned to the row.
    /// - `shelfPins`: the shelf rows BookMaster still holds, so a sitting whose row is gone is only dropped when its
    ///   book is still on the shelf there (the row was removed) — a book that left the shelf keeps its history here.
    /// - `ignoring`: remote ids this phone has removed and BookMaster has not yet confirmed (`ReadingLog.pendingRemovals`).
    static func merge(
        local: [ReadingSession], remote: BMHistory, books: [Book], shelfPins: Set<String>,
        ignoring: Set<String> = [], calendar: Calendar = .current
    ) -> Merged {
        let remoteSessions = remote.sessions.filter { !ignoring.contains($0.id) }
        let remoteReads = remote.reads.filter { !ignoring.contains($0.id) }
        let known = Set(remoteSessions.map(\.id)).union(remoteReads.map(\.id))

        func localBook(for userBookId: String?, bookId: String?) -> UUID {
            if let pin = userBookId, let book = books.first(where: { $0.bookmasterId == pin }) { return book.id }
            if let bid = bookId, let id = uuid(fromRemote: bid) { return id }
            if let uid = userBookId, let id = uuid(fromRemote: uid) { return id }
            return UUID()
        }
        func title(for bookID: UUID, remote: String?) -> String {
            let said = remote?.trimmingCharacters(in: .whitespaces) ?? ""
            if !said.isEmpty { return said }
            return books.first(where: { $0.id == bookID })?.title ?? ""
        }
        func share(_ raw: Double?) -> Double {
            guard let raw, raw.isFinite else { return 0 }
            return min(max(raw / 100, 0), 1)
        }
        func pages(of row: BMHistorySession) -> Int? {
            guard let start = row.pagesStart, let end = row.pagesEnd, end >= start else { return nil }
            return end - start
        }

        // sittings linked to BookMaster that are gone from it: removed there → gone here; a book that left its
        // shelf → the sitting stays as this phone's own
        var out: [ReadingSession] = []
        for sitting in local {
            guard let rid = sitting.remoteId, !known.contains(rid) else {
                out.append(sitting)
                continue
            }
            if let book = books.first(where: { $0.id == sitting.bookID }),
               book.bookmasterId.map({ !shelfPins.contains($0) }) ?? true {
                var copy = sitting
                copy.remoteId = nil
                out.append(copy)
            }
        }

        // BookMaster's sittings: matched under their id (or a legacy link), else by book, day, length and place,
        // else new to the log under the id both sides now share
        var claimed = Set<UUID>()
        for row in remoteSessions {
            let bookID = localBook(for: row.userBookId, bookId: row.bookId)
            guard let end = end(of: row, calendar: calendar) else { continue }
            let minutes = max(row.minutes?.isFinite == true ? row.minutes ?? 0 : 0, 0)
            let pe = row.percentEnd.map(share), ps = row.percentStart.map(share)

            if let i = out.firstIndex(where: { $0.remoteId == row.id || $0.id == uuid(fromRemote: row.id) }) {
                if out[i].remoteId != row.id { out[i].remoteId = row.id }
                // BookMaster's count is the one both apps share: its rounded minutes and the pages it counted
                if let pages = pages(of: row) { out[i].pages = pages }
                if row.minutes != nil { out[i].minutes = minutes }
                claimed.insert(out[i].id)
                continue
            }
            if let i = out.indices.first(where: { i in
                let s = out[i]
                guard !claimed.contains(s.id), s.remoteId == nil, s.bookID == bookID,
                      calendar.isDate(s.end, inSameDayAs: end) else { return false }
                if let format = row.format, format.isEmpty == false, (format == "audio") != s.audio { return false }
                if let pe, abs(s.progressEnd - pe) > 0.035 { return false }
                return row.minutes == nil || abs(s.minutes - minutes) < 1.5
            }) {
                out[i].remoteId = row.id
                if let pages = pages(of: row) { out[i].pages = pages }
                if row.minutes != nil { out[i].minutes = minutes }
                claimed.insert(out[i].id)
                continue
            }
            out.append(ReadingSession(
                id: uuid(fromRemote: row.id) ?? UUID(), bookID: bookID,
                title: title(for: bookID, remote: row.title),
                end: end, minutes: minutes,
                progressStart: ps ?? 0, progressEnd: pe ?? 0,
                audio: row.format == "audio", remoteId: row.id, pages: pages(of: row)))
            claimed.insert(out.last!.id)
        }

        // BookMaster's finishes and re-reads: one not already a sitting that reached the end that day becomes a
        // finish marker — no minutes, all of the book — so the year, the month and Your History count it
        for read in remoteReads {
            guard let day = dayParts(read.finishDate),
                  let when = calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day,
                                                                hour: 12)) else { continue }
            let bookID = localBook(for: read.userBookId, bookId: read.bookId)
            if out.contains(where: { $0.remoteId == read.id || $0.id == uuid(fromRemote: read.id) }) { continue }
            if out.contains(where: { $0.bookID == bookID && $0.finishedBook && calendar.isDate($0.end, inSameDayAs: when) }) {
                continue
            }
            out.append(ReadingSession(
                id: uuid(fromRemote: read.id) ?? UUID(), bookID: bookID,
                title: title(for: bookID, remote: read.title),
                end: when, minutes: 0, progressStart: 0, progressEnd: 1,
                audio: false, remoteId: read.id))
        }

        out.sort { $0.end != $1.end ? $0.end < $1.end : $0.id.uuidString < $1.id.uuidString }
        return Merged(sessions: out, changed: out != local)
    }
}
