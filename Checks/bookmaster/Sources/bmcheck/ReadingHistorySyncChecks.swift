import Foundation

/// Joining BookMaster's shared history to the reading log (`ReadingHistorySync`): the same sitting under one id, a
/// legacy sitting matched by its shape, finishes and re-reads brought in as markers, and removals going both ways.
func readingHistorySyncChecks() {
    section("The shared reading history")

    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    func at(_ month: Int, _ day: Int, _ year: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }
    let dune = UUID()
    func book(_ id: UUID, _ title: String, pin: String?) -> Book {
        var b = Book(id: id, title: title, author: "Frank Herbert", fileName: "x.epub", fileNames: ["x.epub"], addedAt: Date())
        b.bookmasterId = pin
        return b
    }
    func sitting(bookID: UUID = dune, end: Date, minutes: Double,
                 from: Double = 0, to: Double = 0.1, audio: Bool = false, remote: String? = nil) -> ReadingSession {
        ReadingSession(bookID: bookID, title: "Dune", end: end, minutes: minutes,
                       progressStart: from, progressEnd: to, audio: audio, remoteId: remote)
    }
    let hex = "0123456789abcdef0123456789abcdef"

    check("a BookMaster id and the phone's UUID are one sitting, there and back",
          ReadingHistorySync.uuid(fromRemote: hex)?.uuidString.lowercased() == "01234567-89ab-cdef-0123-456789abcdef"
          && ReadingHistorySync.remoteID(for: UUID(uuidString: "01234567-89AB-CDEF-0123-456789ABCDEF")!) == hex)

    // what the phone pushed is in the log under its own id: BookMaster's row comes back with the same hex id and is the
    // same sitting, not a second copy — even though BookMaster rounded its minutes
    let pushed = sitting(end: at(3, 2, 2026, 21), minutes: 25.4, from: 0.2, to: 0.3)
    let pushedRemote = BMHistorySession(
        id: ReadingHistorySync.remoteID(for: pushed.id), userBookId: "ub1", bookId: "b1", title: "Dune",
        format: nil, pagesStart: 80, pagesEnd: 120, minutes: 25, percentStart: 20, percentEnd: 30,
        sessionDate: "2026-03-02", createdAt: "2026-03-02 21:00:00")
    let same = ReadingHistorySync.merge(
        local: [pushed], remote: BMHistory(sessions: [pushedRemote], reads: []),
        books: [book(dune, "Dune", pin: "ub1")], shelfPins: ["ub1"], calendar: calendar)
    check("a sitting pushed from here is not counted twice when it comes back",
          same.sessions.count == 1 && same.sessions[0].id == pushed.id && same.sessions[0].remoteId == pushedRemote.id,
          "\(same.sessions.count) sittings, remote \(String(describing: same.sessions.first?.remoteId))")
    check("…with BookMaster's minutes and pages, so both apps count one figure for it",
          same.sessions[0].minutes == 25 && same.sessions[0].pages == 40,
          "\(same.sessions[0].minutes) min, \(String(describing: same.sessions[0].pages)) pages")

    // a sitting from the web or another app joins the log, filed under the book's own id when the pin matches
    let web = BMHistorySession(
        id: hex, userBookId: "ub1", bookId: "b1", title: "Dune", format: nil,
        pagesStart: 120, pagesEnd: 200, minutes: 40, percentStart: 30, percentEnd: 50,
        sessionDate: "2026-03-03", createdAt: "2026-03-03 07:30:00")
    let joined = ReadingHistorySync.merge(
        local: [], remote: BMHistory(sessions: [web], reads: []),
        books: [book(dune, "Dune", pin: "ub1")], shelfPins: ["ub1"], calendar: calendar)
    let imported = joined.sessions.first
    let importedBook = imported?.bookID == dune
    let importedEnd = imported.flatMap { calendar.isDate($0.end, inSameDayAs: at(3, 3, 2026)) } ?? false
    check("a sitting BookMaster logged joins the log under its own id",
          joined.sessions.count == 1 && imported?.id == ReadingHistorySync.uuid(fromRemote: hex)
              && imported?.remoteId == hex && importedBook, "\(String(describing: imported))")
    check("…with its book, minutes, place and day",
          imported?.title == "Dune" && imported?.minutes == 40 && abs((imported?.progressEnd ?? 0) - 0.5) < 1e-9
              && importedEnd, "\(String(describing: imported))")
    check("…and the pages BookMaster counted for it", imported?.pages == 80,
          String(describing: imported?.pages))
    let again = ReadingHistorySync.merge(
        local: joined.sessions, remote: BMHistory(sessions: [web], reads: []),
        books: [book(dune, "Dune", pin: "ub1")], shelfPins: ["ub1"], calendar: calendar)
    check("pulling the same history again changes nothing", !again.changed && again.sessions.count == 1)

    // a sitting pushed before the ids agreed: matched by book, day, length and place, never doubled
    let legacy = sitting(end: at(3, 4, 2026, 21), minutes: 30, from: 0.5, to: 0.6)
    let legacyRemote = BMHistorySession(
        id: "fedcba9876543210fedcba9876543210", userBookId: "ub1", bookId: "b1", title: "Dune",
        format: nil, pagesStart: 200, pagesEnd: 240, minutes: 30, percentStart: 50, percentEnd: 60,
        sessionDate: "2026-03-04", createdAt: "2026-03-04 21:05:00")
    let linked = ReadingHistorySync.merge(
        local: [legacy], remote: BMHistory(sessions: [legacyRemote], reads: []),
        books: [book(dune, "Dune", pin: "ub1")], shelfPins: ["ub1"], calendar: calendar)
    check("a sitting pushed before the ids agreed is matched, not counted twice",
          linked.sessions.count == 1 && linked.sessions[0].id == legacy.id
              && linked.sessions[0].remoteId == legacyRemote.id,
          "\(linked.sessions.count) sittings, remote \(String(describing: linked.sessions.first?.remoteId))")

    // finishes and re-reads: a finish with no sitting reaching the end that day becomes a marker
    let read1 = BMHistoryRead(id: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", userBookId: "ub1", bookId: "b1",
                              title: "Dune", startDate: "2026-01-01", finishDate: "2026-03-05", rating: 5)
    let read2 = BMHistoryRead(id: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", userBookId: "ub1", bookId: "b1",
                              title: "Dune", startDate: "2026-03-06", finishDate: "2026-04-01", rating: 4)
    let finished = ReadingHistorySync.merge(
        local: [], remote: BMHistory(sessions: [], reads: [read1, read2]),
        books: [book(dune, "Dune", pin: "ub1")], shelfPins: ["ub1"], calendar: calendar)
    let markers = finished.sessions.filter { $0.finishedBook }
    check("BookMaster's finishes and re-reads come in as finish markers",
          markers.count == 2 && markers.allSatisfy { $0.minutes == 0 && $0.bookID == dune && $0.progressEnd == 1 },
          "\(markers.count) markers")
    let year = ReadingYear.compute(finished.sessions, year: 2026, calendar: calendar)
    check("…and the year counts them as a book finished, with no minutes invented",
          year.booksFinished == 1 && year.minutes == 0, "\(year.booksFinished) books, \(year.minutes) min")
    let march = ReadingCalendar.months(finished.sessions, ending: at(3, 31, 2026), count: 1, calendar: calendar).last
    let markerDay = calendar.startOfDay(for: at(3, 5, 2026))
    let markerMinutes = march?.days.compactMap { $0 }.first { $0.date == markerDay }?.minutes
    check("a finish marker shows on its day, with no minutes of its own",
          march.map { ReadingMonth.of($0, calendar: calendar).booksFinished == 1 } == true && markerMinutes == 0,
          String(describing: march.map { ReadingMonth.of($0, calendar: calendar).booksFinished }))
    let history = ReadingHistory.of(finished.sessions, bookID: dune, calendar: calendar)
    check("Your History keeps a finish marker as a finish, with its day",
          history.sittings.count == 2 && history.sittings.allSatisfy(\.finished) && history.minutesTotal == 0,
          "\(history.sittings.count) sittings")
    // a finish already reached by a sitting that day is not marked twice
    let reachesEnd = sitting(end: at(3, 5, 2026, 20), minutes: 15, from: 0.9, to: 1)
    let noDouble = ReadingHistorySync.merge(
        local: [reachesEnd], remote: BMHistory(sessions: [], reads: [read1]),
        books: [book(dune, "Dune", pin: "ub1")], shelfPins: ["ub1"], calendar: calendar)
    check("a finish a sitting already reached that day is not marked again",
          noDouble.sessions.count == 1 && !noDouble.changed, "\(noDouble.sessions.count) sittings")

    // a sitting removed on BookMaster goes here; a book that left its shelf keeps its history here as the phone's own
    let linkedSitting = sitting(end: at(3, 2, 2026, 21), minutes: 20, remote: "cccccccccccccccccccccccccccccccc")
    let gone = ReadingHistorySync.merge(
        local: [linkedSitting], remote: BMHistory(sessions: [], reads: []),
        books: [book(dune, "Dune", pin: "ub1")], shelfPins: ["ub1"], calendar: calendar)
    check("a sitting removed on BookMaster goes from the log", gone.sessions.isEmpty, "\(gone.sessions.count)")
    let leftShelf = ReadingHistorySync.merge(
        local: [linkedSitting], remote: BMHistory(sessions: [], reads: []),
        books: [book(dune, "Dune", pin: "ub1")], shelfPins: [], calendar: calendar)
    check("…but a book that left BookMaster's shelf keeps its sitting here as this phone's own",
          leftShelf.sessions.count == 1 && leftShelf.sessions[0].remoteId == nil, "\(leftShelf.sessions.count)")
    // a sitting removed here that BookMaster has not confirmed yet is not brought back by a pull
    let pending = ReadingHistorySync.merge(
        local: [], remote: BMHistory(sessions: [web], reads: []),
        books: [book(dune, "Dune", pin: "ub1")], shelfPins: ["ub1"], ignoring: [web.id], calendar: calendar)
    check("a removal waiting to reach BookMaster is not undone by a pull", pending.sessions.isEmpty,
          "\(pending.sessions.count)")
}
