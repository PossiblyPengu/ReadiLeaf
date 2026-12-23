import Foundation

/// What the audiobook queue's line looks like — the rules `AudioQueue` runs on the phone, checked here.
func runAudioQueueChecks() {
    section("Audiobook queue")

    let a = UUID(), b = UUID(), c = UUID(), d = UUID()
    let all: Set<UUID> = [a, b, c, d]

    check("a book added to play next goes to the front of the line",
          AudioQueueOrder.adding(d, to: [a, b, c], next: true) == [d, a, b, c])
    check("a book added to the queue goes to the end",
          AudioQueueOrder.adding(d, to: [a, b, c], next: false) == [a, b, c, d])
    check("a book already queued moves rather than appearing twice", {
        let moved = AudioQueueOrder.adding(b, to: [a, b, c], next: true)
        return moved == [b, a, c] && moved.filter { $0 == b }.count == 1
    }(), "\(AudioQueueOrder.adding(b, to: [a, b, c], next: true))")
    check("a book already queued moves to the end too",
          AudioQueueOrder.adding(a, to: [a, b, c], next: false) == [b, c, a])
    check("a book put in an empty line is alone",
          AudioQueueOrder.adding(a, to: [], next: true) == [a] && AudioQueueOrder.adding(a, to: [], next: false) == [a])

    check("a series is queued after what is waiting, in its reading order",
          AudioQueueOrder.addingSeries([b, c, d], to: [a]) == [a, b, c, d])
    check("a queued book in the series moves into its place rather than appearing twice",
          AudioQueueOrder.addingSeries([c, d], to: [c, a, b]) == [a, b, c, d],
          "\(AudioQueueOrder.addingSeries([c, d], to: [c, a, b]))")
    check("the book on stage is not put behind itself",
          AudioQueueOrder.addingSeries([a, b], to: [c], playing: a) == [c, b])
    check("a series queued twice is in the line once",
          AudioQueueOrder.addingSeries([a, b], to: AudioQueueOrder.addingSeries([a, b], to: [])) == [a, b])
    check("a series with nothing to queue leaves the line as it was",
          AudioQueueOrder.addingSeries([], to: [a, b], playing: b) == [a, b])

    check("a book deleted or set aside leaves the rest in order",
          AudioQueueOrder.kept([a, b, c], available: [a, c, d]) == [a, c])
    check("a book gone from the library is not next — the one after it is",
          AudioQueueOrder.isNext(c, items: [a, b, c], available: [c, d], playing: nil)
              && !AudioQueueOrder.isNext(a, items: [a, b, c], available: [c, d], playing: nil))
    check("the book playing now is never the next one",
          !AudioQueueOrder.isNext(a, items: [a, b], available: all, playing: a)
              && AudioQueueOrder.isNext(b, items: [a, b], available: all, playing: a))
    check("an empty line has no next book",
          !AudioQueueOrder.isNext(a, items: [], available: all, playing: nil))

    check("what is next is said by its title, then how many wait behind it",
          AudioQueueOrder.summary(items: [a], titles: [a: "Dune"]) == "Up next · Dune · 1 waiting"
              && AudioQueueOrder.summary(items: [a, b, c], titles: [a: "Dune"]) == "Up next · Dune · 3 waiting",
          AudioQueueOrder.summary(items: [a, b, c], titles: [a: "Dune"]) ?? "nil")
    check("a line of books not in the library says how many wait",
          AudioQueueOrder.summary(items: [a, b], titles: [:]) == "2 audiobooks waiting")
    check("an empty line says nothing",
          AudioQueueOrder.summary(items: [], titles: [a: "Dune"]) == nil)

    // the line here and BookMaster's Up next are one list
    func book(_ title: String, audio: Bool) -> Book {
        let file = audio ? "x.m4b" : "x.epub"
        return Book(id: UUID(), title: title, author: "Frank Herbert", fileName: file,
                    fileNames: [file], addedAt: Date())
    }
    func row(_ pin: String, _ title: String, audio: Bool, upNext: Int? = nil) -> BMShelfRow {
        BMShelfRow(userBookId: "ub-\(pin)", bookId: "b-\(pin)", title: title, author: "Frank Herbert",
                   status: "want_to_read", upNext: upNext, format: audio ? "audio" : "ebook")
    }
    let dune = book("Dune", audio: true)
    let messiah = book("Dune Messiah", audio: true)
    let piranesi = book("Piranesi", audio: false)
    let shelf = [row("m", "Dune Messiah", audio: true, upNext: 2), row("d", "Dune", audio: true, upNext: 1),
                 row("p", "Piranesi", audio: false, upNext: 3)]
    check("the line takes BookMaster's Up next in its order — the audiobooks only",
          BMShelf.queueOrder(rows: shelf, books: [dune, messiah, piranesi]) == [dune.id, messiah.id],
          "\(BMShelf.queueOrder(rows: shelf, books: [dune, messiah, piranesi]))")
    check("an audiobook BookMaster has on Up next that is not on the phone waits on the shelf, not the line",
          BMShelf.queueOrder(rows: [row("h", "Hyperion", audio: true, upNext: 1)], books: [dune]).isEmpty)
    check("a book put on the line is written to BookMaster's Up next in the same order",
          BMShelf.upNextWrite(queue: [messiah.id, dune.id], books: [dune, messiah, piranesi], rows: shelf)
              == ["ub-m", "ub-d", "ub-p"],
          "\(String(describing: BMShelf.upNextWrite(queue: [messiah.id, dune.id], books: [dune, messiah, piranesi], rows: shelf)))")
    check("a line BookMaster already holds is not written again",
          BMShelf.upNextWrite(queue: [dune.id, messiah.id], books: [dune, messiah, piranesi], rows: shelf) == nil)
    check("clearing the line leaves an ebook on BookMaster's Up next",
          BMShelf.upNextWrite(queue: [], books: [dune, messiah, piranesi], rows: shelf) == ["ub-p"])
    check("a book taken off the line leaves BookMaster's Up next, the ebook staying",
          BMShelf.upNextWrite(queue: [messiah.id], books: [dune, messiah, piranesi], rows: shelf) == ["ub-m", "ub-p"],
          "\(String(describing: BMShelf.upNextWrite(queue: [messiah.id], books: [dune, messiah, piranesi], rows: shelf)))")
}
