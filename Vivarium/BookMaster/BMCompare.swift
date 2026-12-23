import Foundation

// The two readers side by side, worked out away from the view: the comparison rows and the month's race,
// following BookMaster's own rules (`src/lib/challenge.ts`), so the Together page and the web agree on who
// leads, by how much, and what is left of the month. Foundation only, so `Checks/bookmaster` compiles it on
// Linux and decodes `BMFake`'s answers through it.

/// One measure's count for a reader — the month race's two tallies.
struct BMCompareTally: Hashable {
    var pages = 0
    var books = 0
}

/// Which reader a row's leader is: one of them, or the two tied.
enum BMLeader: String, Hashable {
    case you, them, tie
}

/// One row of the comparison: what is measured, each reader's figure, and who leads it.
struct BMCompareRow: Hashable, Identifiable {
    let label: String
    let you: Int
    let them: Int
    let leader: BMLeader
    /// What follows the number: "d" for a streak, nothing for a count.
    var suffix = ""
    var id: String { label }
}

/// The month's race: pages and books, who leads it, the days left after today, and the line that says it.
struct BMMonthRace: Hashable {
    var rows: [BMCompareRow]
    var leader: BMLeader
    var daysLeft: Int
    var headline: String
}

/// One reader's figures for the comparison (`/vivarium/together`'s `compare.you` and `compare.them`).
struct BMCompareMember: Decodable, Hashable {
    var level = 1
    var booksThisYear = 0
    var pagesThisYear = 0
    var booksThisMonth = 0
    var pagesThisMonth = 0
    var currentStreak = 0
    var longestStreak = 0
    var booksFinished = 0

    init() {}

    init(level: Int = 1, booksThisYear: Int = 0, pagesThisYear: Int = 0, booksThisMonth: Int = 0,
         pagesThisMonth: Int = 0, currentStreak: Int = 0, longestStreak: Int = 0, booksFinished: Int = 0) {
        self.level = max(1, level)
        self.booksThisYear = max(0, booksThisYear)
        self.pagesThisYear = max(0, pagesThisYear)
        self.booksThisMonth = max(0, booksThisMonth)
        self.pagesThisMonth = max(0, pagesThisMonth)
        self.currentStreak = max(0, currentStreak)
        self.longestStreak = max(0, longestStreak)
        self.booksFinished = max(0, booksFinished)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: BMKey.self)
        level = max(1, c.int("level") ?? 1)
        booksThisYear = max(0, c.int("booksThisYear") ?? 0)
        pagesThisYear = max(0, c.int("pagesThisYear") ?? 0)
        booksThisMonth = max(0, c.int("booksThisMonth") ?? 0)
        pagesThisMonth = max(0, c.int("pagesThisMonth") ?? 0)
        currentStreak = max(0, c.int("currentStreak") ?? 0)
        longestStreak = max(0, c.int("longestStreak") ?? 0)
        booksFinished = max(0, c.int("booksFinished") ?? 0)
    }
}

/// The comparison block (`/vivarium/together`'s `compare`): the year and month both readers are measured
/// over, this reader's figures and — when someone else is on the instance — the other reader's.
struct BMCompare: Decodable, Hashable {
    var year: Int
    var month: String
    var you: BMCompareMember
    var them: BMCompareMember?

    init(year: Int, month: String, you: BMCompareMember, them: BMCompareMember? = nil) {
        self.year = year
        self.month = month
        self.you = you
        self.them = them
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: BMKey.self)
        year = c.int("year") ?? Calendar.current.component(.year, from: Date())
        month = c.string("month") ?? ""
        you = c.one("you") ?? BMCompareMember()
        them = c.one("them")
    }
}

/// The comparison's arithmetic, the same as BookMaster's web (`src/lib/challenge.ts`): the six measures of
/// the year, and the month's race — a split goes to pages, since a book is a lumpy thing to count, and the
/// month starts over on the first.
enum BMChallenge {
    /// The year's six measures, in the web's order, streaks in days and whoever leads each in the lead.
    static func rows(you: BMCompareMember, them: BMCompareMember) -> [BMCompareRow] {
        [
            row("Books this year", you.booksThisYear, them.booksThisYear),
            row("Pages this year", you.pagesThisYear, them.pagesThisYear),
            row("Current streak", you.currentStreak, them.currentStreak, suffix: "d"),
            row("Longest streak", you.longestStreak, them.longestStreak, suffix: "d"),
            row("Books all time", you.booksFinished, them.booksFinished),
            row("Level", you.level, them.level),
        ]
    }

    /// One measure's row: whoever has more leads it, and a tie is nobody's.
    static func row(_ label: String, _ you: Int, _ them: Int, suffix: String = "") -> BMCompareRow {
        BMCompareRow(label: label, you: you, them: them,
                     leader: you > them ? .you : them > you ? .them : .tie, suffix: suffix)
    }

    /// Days remaining in `month` (`YYYY-MM`) as of `now`, not counting today; 0 once the month is over, and
    /// the whole month when it has not started.
    static func daysLeftIn(_ month: String, now: Date = Date(), calendar: Calendar = .current) -> Int {
        let parts = month.split(separator: "-").map(String.init)
        let today = calendar.dateComponents([.year, .month, .day], from: now)
        guard parts.count == 2, let y = Int(parts[0]), let mo = Int(parts[1]), (1...12).contains(mo),
              let ty = today.year, let tm = today.month, let td = today.day else { return 0 }
        let todayKey = ty * 12 + (tm - 1)
        let monthKey = y * 12 + (mo - 1)
        if todayKey > monthKey { return 0 }
        let first = calendar.date(from: DateComponents(year: y, month: mo, day: 1))
        let length = first.flatMap { calendar.range(of: .day, in: .month, for: $0)?.count } ?? 0
        // the month has not started (a clock behind the server's): all of it is left
        if todayKey < monthKey { return length }
        return max(0, length - td)
    }

    /// This month's race, as the web's `monthChallenge` works it out: two measures, pages and books.
    /// Whoever leads more of them leads the month; a split goes to pages.
    static func month(
        you: BMCompareMember,
        them: BMCompareMember,
        themName: String,
        month: String,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> BMMonthRace {
        let youTally = BMCompareTally(pages: you.pagesThisMonth, books: you.booksThisMonth)
        let themTally = BMCompareTally(pages: them.pagesThisMonth, books: them.booksThisMonth)
        let rows = [
            row("Pages", youTally.pages, themTally.pages),
            row("Books", youTally.books, themTally.books),
        ]
        let wins = { (who: BMLeader) in rows.filter { $0.leader == who }.count }
        let leader: BMLeader =
            wins(.you) > wins(.them) ? .you : wins(.them) > wins(.you) ? .them : rows[0].leader

        let daysLeft = daysLeftIn(month, now: now, calendar: calendar)
        let margin = abs(youTally.pages - themTally.pages)
        let pageCount = { (n: Int) in "\(BMNumber.grouped(n)) page\(n == 1 ? "" : "s")" }
        let left = daysLeft == 0 ? "last day" : "\(daysLeft) day\(daysLeft == 1 ? "" : "s") left"

        let headline: String
        if youTally.pages == 0, themTally.pages == 0, youTally.books == 0, themTally.books == 0 {
            headline = "A clean slate — the first page decides it"
        } else if leader == .tie {
            headline = "Dead even · \(left)"
        } else if margin == 0 {
            // level on pages and split on books, so the lead is by a book, not pages
            headline = "\(leader == .you ? "You lead" : "\(themName) leads") on books · \(left)"
        } else {
            headline = "\(leader == .you ? "You lead" : "\(themName) leads") by \(pageCount(margin)) · \(left)"
        }

        return BMMonthRace(rows: rows, leader: leader, daysLeft: daysLeft, headline: headline)
    }

    /// The month's name from its `YYYY-MM` key ("December"); nil when the answer has no month.
    static func monthTitle(_ month: String) -> String? {
        let parts = month.split(separator: "-").map(String.init)
        guard parts.count == 2, let mo = Int(parts[1]), (1...12).contains(mo) else { return nil }
        return BMNumber.month(mo)
    }
}
