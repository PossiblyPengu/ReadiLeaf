import Foundation

/// Logging reading on a book's BookMaster page — where you are, how long you read, and a re-read — worked out
/// the way BookMaster's own log form works it out (`src/components/QuickLog.tsx` and `src/lib/utils.ts`): a
/// book with pages goes by the page, an audiobook with no length by the percent, and an audiobook with a
/// length by the minute. Foundation only, so `Checks/bookmaster` works it out on Linux; the page and the
/// bridge's two writes follow it.
struct BMReadingLog {
    let row: BMShelfRow

    init(_ row: BMShelfRow) { self.row = row }

    /// An audiobook whose length is known goes by the clock, in minutes.
    var timed: Bool { row.format == "audio" && (row.audioMinutes ?? 0) > 0 }
    /// An audiobook with no length goes by the percent.
    var audio: Bool { row.format == "audio" }
    /// The page count BookMaster knows, when it knows one.
    private var pages: Int? { row.totalPages.flatMap { $0 > 0 ? $0 : nil } }
    /// The audiobook's length in minutes, when it is known.
    private var length: Int { max(0, row.audioMinutes ?? 0) }

    /// Where the bookmark sits as a page: the row's own current page, or what its percent works back to when
    /// an older row carries none.
    private var pageNow: Int {
        if let page = row.currentPage { return max(0, page) }
        guard let total = pages, let percent = row.percent, percent.isFinite else { return 0 }
        return min(total, max(0, Int((percent / 100 * Double(total)).rounded())))
    }

    /// How far the bookmark is through the book, 0–100 in whole percent — BookMaster's own figure.
    var percent: Double {
        if let total = pages { return min(100, max(0, (Double(pageNow) / Double(total) * 100).rounded())) }
        if let pushed = row.percent, pushed.isFinite { return min(100, max(0, pushed.rounded())) }
        return audio ? min(100, max(0, Double(pageNow))) : 0
    }

    /// The minute got to in a timed audiobook: the minute last given, or what its percent works back to.
    var listened: Int {
        guard timed else { return 0 }
        if let minutes = row.listenedMinutes { return min(max(0, minutes), length) }
        return min(length, max(0, Int((percent / 100 * Double(length)).rounded())))
    }

    /// Where you are in the book, in the units the field takes: the page, the percent, or the minute listened.
    var here: Double {
        if timed { return Double(listened) }
        if audio { return percent }
        return Double(pageNow)
    }

    /// The highest position the field takes: the book's pages, 100 for an audiobook, the length for a timed one.
    /// Nil when a book with no page count has no ceiling to enforce.
    var ceiling: Double? {
        if timed { return Double(length) }
        if audio { return 100 }
        return pages.map(Double.init)
    }

    // MARK: The field and its chips

    /// What the field is headed: "Listened to", "Listened" or "On page".
    var heading: String { timed ? "Listened to" : audio ? "Listened" : "On page" }

    /// What follows the number: a percent for an audiobook without a length, the end of the book when it is
    /// known, or nothing.
    var suffix: String? {
        if audio && !timed { return "%" }
        guard let ceiling else { return nil }
        return "of \(timed ? BMNumber.clock(ceiling) : BMNumber.grouped(Int(ceiling.rounded())))"
    }

    /// A number as the field spells it: a clock time for a timed audiobook, a whole number otherwise.
    func spell(_ value: Double) -> String {
        timed ? BMNumber.clock(value) : String(whole(value))
    }

    /// A stretch as the chips and the button say it: "+25", "+25%", "+1h 5m".
    func say(_ value: Double) -> String {
        if timed { return BMNumber.minutes(value) }
        return audio ? "\(whole(value))%" : "\(whole(value))"
    }

    /// A place in the book: "p. 25", "25%", "3:05".
    func place(_ value: Double) -> String {
        if timed { return BMNumber.clock(value) }
        return audio ? "\(whole(value))%" : "p. \(BMNumber.grouped(whole(value)))"
    }

    /// The stretches worth one tap each: a few pages, a few percent, a few minutes.
    var steps: [Double] { timed ? [15, 30, 60] : audio ? [5, 10, 25] : [10, 25, 50] }

    func stepLabel(_ step: Double) -> String {
        if timed {
            let n = whole(step)
            return n % 60 == 0 ? "+\(n / 60)h" : "+\(n)m"
        }
        return audio ? "+\(whole(step))%" : "+\(whole(step))"
    }

    func stepName(_ step: Double) -> String {
        if timed { return "Add \(BMNumber.minutes(step))" }
        return audio ? "Add \(whole(step)) percent" : "Add \(whole(step)) pages"
    }

    /// The chips shown: one that would run past the end is the Finish chip's to offer instead.
    var offered: [Double] {
        let top = ceiling ?? .infinity
        return steps.filter { here + $0 < top }
    }

    /// Whether the Finish chip is offered — the book has an end and has not reached it.
    var finishOffered: Bool {
        guard let ceiling else { return false }
        return here < ceiling
    }

    /// What a chip sets the field to from `shown`, held to the end of the book.
    func adding(_ step: Double, to shown: Double) -> Double {
        min(shown + step, ceiling ?? .infinity)
    }

    /// Where the timer's Done puts the end of the sitting while the field still shows the bookmark: about half
    /// an hour on, a little less for an audiobook's percent, held to the end — BookMaster's own default.
    func defaultEnd() -> Double {
        let stretch: Double = timed ? 30 : audio ? 10 : 30
        return min(here + stretch, ceiling ?? here + stretch)
    }

    /// A number typed into the field, in its units: a whole page or percent, or minutes as typed ("3:42",
    /// "3h 42m", "42m", "42"). Nil when it is none of those or below zero.
    func parse(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if timed { return Self.duration(trimmed) }
        guard let n = Int(trimmed), n >= 0 else { return nil }
        return Double(n)
    }

    /// Minutes as typed: "3:42", "3h 42m", "3h42", "3h", "42m", or bare minutes. Nil when it is not one.
    static func duration(_ input: String) -> Double? {
        let s = input.trimmingCharacters(in: .whitespaces).lowercased()
        guard !s.isEmpty, let colon = colonForm, let hours = hourForm, let minutes = minuteForm,
              let bare = bareForm else { return nil }
        let full = NSRange(s.startIndex..., in: s)
        func groups(_ regex: NSRegularExpression) -> [String]? {
            guard let match = regex.firstMatch(in: s, range: full) else { return nil }
            return (0..<match.numberOfRanges).map { i in
                Range(match.range(at: i), in: s).map { String(s[$0]) } ?? ""
            }
        }
        if let g = groups(colon) { return Double((Int(g[1]) ?? 0) * 60 + (Int(g[2]) ?? 0)) }
        if let g = groups(hours) {
            return Double((Int(g[1]) ?? 0) * 60 + (g.count > 2 ? Int(g[2]) ?? 0 : 0))
        }
        if let g = groups(minutes) { return Double(Int(g[1]) ?? 0) }
        if bare.firstMatch(in: s, range: full) != nil { return Double(Int(s) ?? 0) }
        return nil
    }

    // The four shapes a typed duration takes — BookMaster's own expressions (`src/lib/utils.ts`).
    private static let colonForm = try? NSRegularExpression(pattern: #"^(\d+):([0-5]?\d)$"#)
    private static let hourForm = try? NSRegularExpression(pattern: #"^(\d+)\s*h(?:\s*([0-5]?\d)\s*(?:m|min)?)?$"#)
    private static let minuteForm = try? NSRegularExpression(pattern: #"^(\d+)\s*(?:m|min)$"#)
    private static let bareForm = try? NSRegularExpression(pattern: #"^\d+$"#)

    private func whole(_ value: Double) -> Int { Int(value.rounded()) }

    // MARK: What saving the field does

    /// What saving the field does.
    enum Kind: Equatable { case log, moved, finished }

    /// What the field holds, and what saving it would do.
    struct Plan: Equatable {
        /// The field's text: what is typed, or the bookmark as it stands.
        var text: String
        /// Where the bookmark would go.
        var next: Double
        /// How far past where you are — only when a number is typed.
        var ahead: Double
        /// A whole number is typed (not the bookmark, not blank).
        var typed: Bool
        /// Past the end of the book.
        var tooFar: Bool
        /// The field can be saved: a number is typed, not past the end, and not where it already is.
        var usable: Bool
        /// Whether a sitting is logged: the number is further on (a later minute, on a timed audiobook).
        var forward: Bool
        /// At, or held past, the end of the book — saving it finishes the book.
        var finishing: Bool
        var kind: Kind
        /// What the button says: "Finish Book", "Log +25", "Move to p. 40" or "Log".
        var label: String
    }

    /// The plan for what the field holds. `draft` is what has been typed or tapped; nil while the field just
    /// shows the bookmark.
    func plan(draft: String?) -> Plan {
        let text = draft ?? spell(here)
        let blank = draft.map { $0.trimmingCharacters(in: .whitespaces).isEmpty } ?? false
        let given = draft != nil && !blank
        let parsed = given ? parse(draft ?? "") : nil
        let next = parsed ?? here
        let known = given && parsed != nil
        let tooFar = known && ceiling.map { next > $0 } ?? false
        let usable = known && !tooFar && next != here
        let ahead = known ? next - here : 0
        let forward = known && (timed ? next > here : storedPage(next) > pageNow)
        let finishing = usable && ceiling.map { next >= $0 } ?? false
        let kind: Kind = finishing ? .finished : forward ? .log : .moved
        let label: String
        if finishing { label = "Finish Book" }
        else if usable && forward { label = "Log +\(say(ahead))" }
        else if usable { label = "Move to \(place(next))" }
        else { label = "Log" }
        return Plan(text: text, next: next, ahead: ahead, typed: known, tooFar: tooFar,
                    usable: usable, forward: forward, finishing: finishing, kind: kind, label: label)
    }

    // MARK: What the bridge keeps

    /// Where the bookmark stands as the bridge keeps it: the percent the row shows, the page column, and the
    /// minutes of a timed audiobook (cleared for any other push).
    struct Kept: Equatable {
        var percent: Double
        var currentPage: Int
        var listenedMinutes: Int?
    }

    /// The page column for a position: the book's pages worked out from a percent on an audiobook that has a
    /// page count, the minutes worked into the book's scale on a timed audiobook, and the number itself
    /// otherwise.
    func storedPage(_ entered: Double) -> Int {
        if timed {
            let scale = pages ?? 100
            return min(scale, max(0, Int((entered / Double(length) * Double(scale)).rounded())))
        }
        if audio, let total = pages {
            return min(total, max(0, Int((entered / 100 * Double(total)).rounded())))
        }
        return max(0, Int(entered.rounded()))
    }

    /// The percent a push carries for a position: the book's pages' share for a book with pages, the percent
    /// itself for an audiobook, and the number itself for a book with no page count.
    func pushPercent(_ entered: Double) -> Double {
        let raw: Double
        if timed {
            raw = entered / Double(length) * 100
        } else if audio {
            raw = entered
        } else if let total = pages {
            raw = entered / Double(total) * 100
        } else {
            raw = entered
        }
        return min(100, max(0, raw))
    }

    /// The row as the bridge keeps it after a push to `entered`: the percent it shows, the page column, and
    /// the minutes.
    func kept(_ entered: Double) -> Kept {
        let page = storedPage(entered)
        let percent: Double
        if let total = pages {
            percent = min(100, max(0, (Double(page) / Double(total) * 1000).rounded() / 10))
        } else {
            percent = pushPercent(entered)
        }
        return Kept(percent: percent, currentPage: page, listenedMinutes: timed ? whole(entered) : nil)
    }

    // MARK: The writes

    /// One write the page makes: a sitting through the bridge's session route, or the bookmark — and a
    /// finish, a re-read — through its progress route.
    enum Step: Equatable {
        case session(percentStart: Double, percentEnd: Double, listenedStart: Int?, listenedEnd: Int?,
                     duration: Int?)
        case progress(percent: Double, status: String?, listenedMinutes: Int?)
    }

    /// The writes saving `plan` makes, in order: a sitting first and a finish after it, a bookmark
    /// correction alone, or a finish alone when the number did not move the bookmark on.
    func steps(_ plan: Plan, duration: Int? = nil) -> [Step] {
        guard plan.usable else { return [] }
        let ran = duration.flatMap { $0 > 0 ? min($0, 24 * 60) : nil }
        let start = pushPercent(here)
        let end = pushPercent(plan.next)
        let listenStart = timed ? whole(here) : nil
        let listenEnd = timed ? whole(plan.next) : nil
        switch plan.kind {
        case .moved:
            return [.progress(percent: end, status: nil, listenedMinutes: listenEnd)]
        case .log:
            return [.session(percentStart: start, percentEnd: end, listenedStart: listenStart,
                             listenedEnd: listenEnd, duration: ran)]
        case .finished:
            var out: [Step] = []
            if plan.forward {
                out.append(.session(percentStart: start, percentEnd: end, listenedStart: listenStart,
                                    listenedEnd: listenEnd, duration: ran))
            }
            out.append(.progress(percent: 100, status: "read", listenedMinutes: nil))
            return out
        }
    }

    /// Whether the book is finished, so a re-read can start.
    var canReread: Bool { row.status == "read" }

    /// The write that starts a re-read for a finished book: back to page one and Reading, the read count
    /// kept.
    var reread: Step { .progress(percent: 0, status: "reading", listenedMinutes: nil) }

    /// The row after a re-read: back to page one, its minutes left to be worked out from the percent.
    var rereadKept: Kept {
        let k = kept(0)
        return Kept(percent: k.percent, currentPage: k.currentPage, listenedMinutes: nil)
    }

    /// What Undo sends, and what the row goes back to.
    struct Undo: Equatable {
        /// The sitting to take back, when one was logged.
        var sessionId: String?
        /// The progress write that puts the bookmark back.
        var step: Step
        /// The row as it stood before the log.
        var before: Kept
        /// The standing it has once the bookmark is back: a book the log started to reading stays reading,
        /// as the bridge's progress route leaves it.
        var status: String
    }

    /// What saving a plan did, as the page shows it: what was logged, the row as BookMaster holds it now,
    /// the sitting written and the badges earned.
    struct Receipt: Equatable {
        var kind: Kind
        var label: String
        var badges: [BMAchievement]
        var sitting: BMSitting?
        var percent: Double
        var currentPage: Int
        var listenedMinutes: Int?
        var status: String
        /// The way back: a bookmark correction, or a sitting that earned no badge. Nil for a finish (it
        /// counts a read) and for anything that earned a badge (it cannot be un-given).
        var undo: Undo?
    }

    /// The receipt for a plan the bridge answered: `session` is the sitting it wrote (a session's answer),
    /// and `badges` those it earned.
    func receipt(_ plan: Plan, session: BMSitting?, badges: [BMAchievement], title: String) -> Receipt {
        let after = kept(plan.next)
        let standing = plan.kind == .finished ? "read"
            : (row.status == "want_to_read" ? "reading" : row.status)
        let label: String
        switch plan.kind {
        case .finished:
            label = "Finished “\(title)”"
        case .moved:
            label = "Moved to \(place(plan.next))"
        case .log:
            if timed {
                label = "Logged \(BMNumber.minutes(plan.ahead)) listened"
            } else if audio {
                label = "Logged \(whole(plan.ahead))%"
            } else {
                let read = whole(plan.ahead)
                label = "Logged \(read) \(read == 1 ? "page" : "pages")"
            }
        }
        let finished = plan.kind == .finished
        var undo: Undo?
        if badges.isEmpty, !finished, plan.kind == .moved || session != nil {
            undo = Undo(
                sessionId: session?.id,
                step: .progress(percent: pushPercent(here), status: nil,
                                listenedMinutes: timed ? listened : nil),
                before: kept(here),
                status: standing)
        }
        return Receipt(kind: plan.kind, label: label, badges: badges, sitting: session,
                       percent: finished ? 100 : after.percent,
                       currentPage: finished ? (pages ?? 100) : after.currentPage,
                       listenedMinutes: finished ? nil : after.listenedMinutes,
                       status: standing, undo: undo)
    }
}

/// A reading timer on a book's BookMaster page: it counts up from the moment it was started, so a phone
/// locked while it runs still counts what was read, and it hands its whole minutes to the log form when it is
/// done. Pure, so the checks work it out — "now" comes in.
struct BMReadingTimer: Equatable {
    enum State: Equatable { case idle, running, paused }

    private(set) var state: State = .idle
    private var startedAt: Date?
    private var accumulated: TimeInterval = 0

    /// Starts the timer (or resumes it after a pause), from `now`.
    mutating func start(at now: Date) {
        guard state != .running else { return }
        startedAt = now
        state = .running
    }

    /// Pauses it, keeping the seconds it has counted.
    mutating func pause(at now: Date) {
        guard state == .running else { return }
        if let startedAt { accumulated += max(0, now.timeIntervalSince(startedAt)) }
        startedAt = nil
        state = .paused
    }

    /// Puts it back to nothing, as Done with no minute read does.
    mutating func reset() {
        state = .idle
        startedAt = nil
        accumulated = 0
    }

    /// The seconds it has counted by `now`.
    func elapsed(at now: Date) -> Int {
        let running = startedAt.map { max(0, now.timeIntervalSince($0)) } ?? 0
        return max(0, Int((accumulated + running).rounded(.down)))
    }

    /// The whole minutes it has counted by `now` — what Done hands the form; a minute or more is a sitting.
    func minutes(at now: Date) -> Int { elapsed(at: now) / 60 }

    /// "03:42".
    func clock(at now: Date) -> String {
        let total = elapsed(at: now)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
