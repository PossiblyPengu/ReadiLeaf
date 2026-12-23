import Foundation

/// What the BookMaster tab's native pages ask the bridge, each one route of BookMaster's
/// `functions/_lib/routes/vivarium.ts`. Reads decode leniently (`BMNative.swift`); writes are posted as they are made
/// and never queued — a page shows what came back.
extension BookMaster {
    // MARK: Reads

    /// Streaks, goals and the latest badges. The goals it answers are mirrored into the phone's goal prefs, so
    /// Vivarium Reader's year and month goals and Year in Books show BookMaster's.
    func fetchOverview() async throws -> BMOverview {
        let overview = try await read("overview", as: BMOverview.self)
        #if DEBUG
        if !isFake { applyGoals(overview.goals) }
        #else
        applyGoals(overview.goals)
        #endif
        return overview
    }

    /// The Progress page's stat block: counts, level and the last month.
    func fetchStats() async throws -> BMStats { try await read("stats") }

    /// Every badge, earned or on its way.
    func fetchBadges() async throws -> [BMBadge] {
        struct Reply: Decodable {
            var achievements: [BMBadge]
            init(from decoder: Decoder) throws {
                achievements = try decoder.container(keyedBy: BMKey.self).list("achievements")
            }
        }
        return try await read("achievements", as: Reply.self).achievements
    }

    /// One book as its page shows it. `reveal` opens notes the other reader left further on than this one has got.
    func fetchBook(_ key: BMBookKey, reveal: Bool = false) async throws -> BMBookPage {
        let (name, value) = key.query
        var query = [name: value]
        if reveal { query["reveal"] = "1" }
        return try await read("book", query: query)
    }

    /// The other reader's shelf and their year, asked with what the page's shelf is browsing by
    /// (`BMTheirShelfView.query`: the shelf, the search, the order and the page).
    func fetchTheirShelf(query: [String: String] = [:]) async throws -> BMTheirShelf {
        try await read("partner-shelf", query: query)
    }

    /// The year in books (this year when `year` is nil).
    func fetchWrapped(year: Int? = nil) async throws -> BMWrapped {
        try await read("wrapped", query: year.map { ["year": String($0)] } ?? [:])
    }

    /// Authors and subjects to look for, and the other reader's liked finishes not on this shelf.
    func fetchPicks() async throws -> BMPicks { try await read("recommendations") }

    /// Every series either reader is part-way through.
    func fetchSeries() async throws -> [BMSeries] {
        struct Reply: Decodable {
            var series: [BMSeries]
            init(from decoder: Decoder) throws { series = try decoder.container(keyedBy: BMKey.self).list("series") }
        }
        return try await read("series", as: Reply.self).series
    }

    func fetchSeriesDetail(_ id: String) async throws -> BMSeriesDetail {
        try await read("series-detail", query: ["id": id])
    }

    /// Every quote and note kept, newest first.
    func fetchKept() async throws -> [BMKept] {
        struct Reply: Decodable {
            var quotes: [BMKept]
            init(from decoder: Decoder) throws { quotes = try decoder.container(keyedBy: BMKey.self).list("quotes") }
        }
        return try await read("quotes", as: Reply.self).quotes
    }

    /// The whole library: CSV for a spreadsheet, or BookMaster's JSON archive.
    func export(csv: Bool) async throws -> Data {
        try await readData("export", query: csv ? ["format": "csv"] : [:])
    }

    /// The shelf in Goodreads' own import layout — BookMaster's web file, which its importer reads.
    func exportGoodreads() async throws -> Data {
        try await readData("export", query: ["format": BMGoodreadsExport.format])
    }

    // MARK: Chat

    /// The shared room: the newest page, or messages after one, or the page before one.
    func fetchChat(after: Int? = nil, before: Int? = nil, limit: Int? = nil) async throws -> BMChatView {
        #if DEBUG
        if isFake {
            guard let chat = debugChat else { throw BMError.server(404, "Not found") }
            return chat
        }
        #endif
        var query: [String: String] = [:]
        if let after { query["after"] = String(after) }
        if let before { query["before"] = String(before) }
        if let limit { query["limit"] = String(limit) }
        return try await read("chat", query: query)
    }

    /// A message sent from Vivarium Reader — tagged as written here, and answered as BookMaster stored it.
    func sendChat(_ text: String) async throws -> BMChatMessage {
        let message = text.trimmingCharacters(in: .whitespacesAndNewlines)
        #if DEBUG
        if isFake {
            guard var chat = debugChat else { throw BMError.server(404, "Not found") }
            let id = (chat.messages.map(\.id).max() ?? 0) + 1
            let sent = BMChatMessage(id: id, userId: chat.me.id, name: chat.me.displayName, body: message,
                                     app: "vivarium", at: Date().timeIntervalSince1970 * 1000)
            chat.messages.append(sent)
            chat.read.mine = max(chat.read.mine, id)
            debugChat = chat
            return sent
        }
        #endif
        let data = try await write("chat", ["body": message, "app": "vivarium"])
        return try JSONDecoder().decode(BMChatSendReply.self, from: data).message
    }

    /// "I have seen everything up to here." BookMaster only ever moves it forward.
    func markChatRead(upTo: Int) async throws {
        #if DEBUG
        if isFake {
            if var chat = debugChat {
                chat.read.mine = max(chat.read.mine, upTo)
                debugChat = chat
            }
            return
        }
        #endif
        _ = try await write("chat-read", ["upTo": upTo])
    }

    /// Take back one of your own messages, for both of you.
    func removeChatMessage(_ id: Int) async throws {
        #if DEBUG
        if isFake {
            if var chat = debugChat {
                chat.messages.removeAll { $0.id == id }
                debugChat = chat
            }
            return
        }
        #endif
        _ = try await write("chat-remove", ["id": id])
    }

    /// "I am typing" every few seconds while words go into the box, or "I stopped".
    func chatTyping(_ typing: Bool) async throws {
        #if DEBUG
        if isFake { return }
        #endif
        _ = try await write("chat-typing", ["typing": typing])
    }

    /// Give a message one of the five reactions, or take that one back; answers with its reactions now.
    func reactToChatMessage(_ id: Int, emoji: String, on: Bool) async throws -> [String: [String]] {
        #if DEBUG
        if isFake {
            guard var chat = debugChat, let i = chat.messages.firstIndex(where: { $0.id == id })
            else { throw BMError.server(404, "Not found") }
            let map = BMChat.toggled(chat.messages[i].reactions, emoji: emoji, user: chat.me.id, on: on)
            chat.messages[i].reactions = map.isEmpty ? nil : map
            debugChat = chat
            return map
        }
        #endif
        let data = try await write("chat-react", ["id": id, "emoji": emoji, "on": on])
        return try JSONDecoder().decode(BMChatReactReply.self, from: data).reactions
    }

    // MARK: Writes

    /// A suggestion answered: accepting puts the book on Want to read, dismissing clears it. The shelf is pulled
    /// afterwards by the caller so the book is there at once.
    func answerSuggestion(_ id: String, accept: Bool) async throws {
        try await write("nudge-answer", ["id": id, "action": accept ? "accept" : "dismiss"])
    }

    /// A goal made: a yearly one for `year` (this year when nil), a monthly one for `month` of it. The same kind
    /// and period already there is changed by the bridge, so there is one goal for each.
    @discardableResult
    func addGoal(type: String, target: Int, year: Int? = nil, month: Int? = nil, label: String? = nil) async throws -> String? {
        var fields: [String: Any] = ["type": type, "target": target]
        if let year { fields["year"] = year }
        if let month { fields["month"] = month }
        if let label, !label.isEmpty { fields["label"] = label }
        let data = try await write("goal", fields)
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["id"] as? String
    }

    func removeGoal(_ id: String) async throws {
        try await write("goal", ["id": id, "remove": true])
    }

    /// Up next, in its new order — adding, dropping and reordering are all this one write. The kept shelf follows.
    func setUpNext(_ ids: [String]) async throws {
        let order = Array(ids.prefix(BMUpNext.most))
        try await write("up-next", ["ids": order])
        var rows = shelfRows
        for i in rows.indices {
            rows[i].upNext = order.firstIndex(of: rows[i].userBookId).map { $0 + 1 }
        }
        keepShelf(rows)
    }

    /// The name the other reader sees.
    func rename(_ displayName: String) async throws {
        let name = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        try await write("profile", ["display_name": name])
        noteDisplayName(name)
    }

    /// A new series, by name; its id comes back.
    @discardableResult
    func addSeries(name: String, author: String?, totalBooks: Int?) async throws -> String? {
        var fields: [String: Any] = ["name": name]
        if let author, !author.isEmpty { fields["author"] = author }
        if let totalBooks { fields["total_books"] = totalBooks }
        let data = try await write("series", fields)
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["id"] as? String
    }

    /// A book on the reader's shelf filed into a series (at `position`), or taken out of it.
    func file(bookId: String, inSeries seriesId: String, position: Int? = nil, remove: Bool = false) async throws {
        var fields: [String: Any] = ["series_id": seriesId, "book_id": bookId]
        if remove { fields["remove"] = true }
        if let position { fields["position"] = position }
        try await write("series-book", fields)
    }

    /// A BookMaster catalogue book filed into a series by name (the library's own series): the bridge finds the
    /// series by name, making it when there is none, and files the book at `position`. Returns the series' id.
    @discardableResult
    func fileBySeriesName(bookId: String, series: String, author: String?, position: Int?) async throws -> String? {
        var fields: [String: Any] = ["series_name": series, "book_id": bookId]
        if let author, !author.isEmpty { fields["series_author"] = author }
        if let position { fields["position"] = position }
        let data = try await write("series-book", fields)
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["series_id"] as? String
    }

    /// One of the reader's own entries taken back: a sitting, a quote or a note on a book.
    func removeEntry(kind: String, id: String) async throws {
        try await write("remove", ["kind": kind, "id": id])
    }

    // MARK: Reading log

    /// The bookmark moved from a book's page — or the book finished, or a re-read started: the bridge's
    /// `progress` route. `status` is `"read"` to finish the book, `"reading"` to start a finished book over
    /// (back to page one, the read count kept), or nil to move the bookmark alone; `listenedMinutes` is the
    /// minute got to in a timed audiobook. Answers with any badges it earned — the page shows them itself.
    @discardableResult
    func logProgress(ref: BMBookRef, percent: Double, format: String, status: String? = nil,
                     listenedMinutes: Int? = nil) async throws -> [BMAchievement] {
        guard let user else { throw BMError.notLinked }
        let payload = BMProgressPush(username: user.username, book: ref, percent: percent, format: format,
                                     status: status, listenedMinutes: listenedMinutes)
        guard let data = try? JSONEncoder().encode(payload),
              let fields = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        else { return [] }
        let answer = try await write("progress", fields, announcing: false)
        return (try? JSONDecoder().decode(BMPushReply.self, from: answer))?.newAchievements ?? []
    }

    /// A sitting logged from a book's page: the bridge's `session` route, which writes BookMaster's own
    /// reading_sessions row and moves the bookmark forward to meet it. `percentStart`/`percentEnd` run 0–100
    /// through the book; a timed audiobook's sitting also carries the minutes it ran from and to, and
    /// `duration` is how long it took. `clientId` is this phone's id for the sitting, so a retried write is
    /// still one row. Answers with the sitting as BookMaster stored it (nil when it moved no ground) and any
    /// badges it earned.
    func logSession(ref: BMBookRef, percentStart: Double, percentEnd: Double,
                    listenedStart: Int? = nil, listenedEnd: Int? = nil,
                    duration: Int? = nil, at: Date = Date(), clientId: UUID? = nil) async throws -> BMSessionLog {
        guard let user else { throw BMError.notLinked }
        let payload = BMSessionPush(
            username: user.username, book: ref, percentStart: percentStart, percentEnd: percentEnd,
            durationMinutes: duration.flatMap { $0 > 0 ? min($0, 24 * 60) : nil },
            at: (at.timeIntervalSince1970 * 1000).rounded(),
            clientId: clientId.map(ReadingHistorySync.remoteID(for:)),
            listenedStart: listenedStart, listenedEnd: listenedEnd)
        guard let data = try? JSONEncoder().encode(payload),
              let fields = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        else { return BMSessionLog(session: nil) }
        let answer = try await write("session", fields, announcing: false)
        return (try? JSONDecoder().decode(BMSessionLog.self, from: answer)) ?? BMSessionLog(session: nil)
    }
}
