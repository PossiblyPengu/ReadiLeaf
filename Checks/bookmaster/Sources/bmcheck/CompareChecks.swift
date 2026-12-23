import Foundation

/// The comparison on Together: the six measures of the year, the month's race and the days it has left, and the
/// figures decoded from the bridge (`BMCompare.swift`).
func runCompareChecks() {
    section("Together: comparing the two readers")

    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC")!
    func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        utc.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    func member(level: Int = 1, booksThisYear: Int = 0, pagesThisYear: Int = 0, booksThisMonth: Int = 0,
                pagesThisMonth: Int = 0, currentStreak: Int = 0, longestStreak: Int = 0,
                booksFinished: Int = 0) -> BMCompareMember {
        BMCompareMember(level: level, booksThisYear: booksThisYear, pagesThisYear: pagesThisYear,
                        booksThisMonth: booksThisMonth, pagesThisMonth: pagesThisMonth,
                        currentStreak: currentStreak, longestStreak: longestStreak, booksFinished: booksFinished)
    }

    // the days the month has left, after today
    let dec10 = day(2026, 12, 10)
    check("days left: after today is all that is left of the month",
          BMChallenge.daysLeftIn("2026-12", now: dec10, calendar: utc) == 21)
    check("days left: the last day is none left",
          BMChallenge.daysLeftIn("2026-12", now: day(2026, 12, 31), calendar: utc) == 0)
    check("days left: a month gone by is none left",
          BMChallenge.daysLeftIn("2026-11", now: dec10, calendar: utc) == 0)
    check("days left: a month not yet started is the whole of it",
          BMChallenge.daysLeftIn("2027-02", now: dec10, calendar: utc) == 28)
    check("days left: a bad month is none",
          BMChallenge.daysLeftIn("soon", now: dec10, calendar: utc) == 0
              && BMChallenge.daysLeftIn("2026-13", now: dec10, calendar: utc) == 0)
    check("a month's name from its key, or none when there is no month",
          BMChallenge.monthTitle("2026-12") == "December" && BMChallenge.monthTitle("2026-01") == "January"
              && BMChallenge.monthTitle("") == nil && BMChallenge.monthTitle("2026-13") == nil)

    // the month's race
    let clean = BMChallenge.month(you: member(), them: member(), themName: "Sam", month: "2026-12",
                                  now: dec10, calendar: utc)
    check("a clean slate says the first page decides it",
          clean.leader == .tie && clean.headline == "A clean slate — the first page decides it"
              && clean.daysLeft == 21 && clean.rows.map(\.label) == ["Pages", "Books"])

    let ahead = BMChallenge.month(you: member(booksThisMonth: 3, pagesThisMonth: 300),
                                  them: member(booksThisMonth: 1, pagesThisMonth: 120),
                                  themName: "Sam", month: "2026-12", now: dec10, calendar: utc)
    check("you lead on pages and books by the pages between you",
          ahead.leader == .you && ahead.rows.map(\.leader) == [.you, .you]
              && ahead.headline == "You lead by 180 pages · 21 days left", ahead.headline)

    let them = BMChallenge.month(you: member(booksThisMonth: 1, pagesThisMonth: 100),
                                 them: member(booksThisMonth: 2, pagesThisMonth: 250),
                                 themName: "Sam", month: "2026-12", now: day(2026, 12, 31), calendar: utc)
    check("Sam leads on pages, and the last day reads as the last day",
          them.leader == .them && them.daysLeft == 0
              && them.headline == "Sam leads by 150 pages · last day", them.headline)

    let split = BMChallenge.month(you: member(booksThisMonth: 1, pagesThisMonth: 200),
                                  them: member(booksThisMonth: 2, pagesThisMonth: 100),
                                  themName: "Sam", month: "2026-12", now: day(2026, 12, 11), calendar: utc)
    check("a split goes to pages, as the web's month race does",
          split.rows.map(\.leader) == [.you, .them] && split.leader == .you
              && split.headline == "You lead by 100 pages · 20 days left", split.headline)

    let onBooks = BMChallenge.month(you: member(booksThisMonth: 1, pagesThisMonth: 100),
                                    them: member(booksThisMonth: 2, pagesThisMonth: 100),
                                    themName: "Sam", month: "2026-12", now: day(2026, 12, 1), calendar: utc)
    check("level on pages and split on books is a lead by a book, not pages",
          onBooks.rows.map(\.leader) == [.tie, .them] && onBooks.leader == .them
              && onBooks.headline == "Sam leads on books · 30 days left", onBooks.headline)

    let dead = BMChallenge.month(you: member(booksThisMonth: 1, pagesThisMonth: 100),
                                 them: member(booksThisMonth: 1, pagesThisMonth: 100),
                                 themName: "Sam", month: "2026-12", now: day(2026, 12, 30), calendar: utc)
    check("dead even on both is nobody's lead, a day left",
          dead.leader == .tie && dead.rows.allSatisfy { $0.leader == .tie }
              && dead.headline == "Dead even · 1 day left", dead.headline)

    // the year's measures
    let you = member(level: 9, booksThisYear: 22, pagesThisYear: 7420, currentStreak: 6, longestStreak: 21,
                     booksFinished: 34)
    let sam = member(level: 6, booksThisYear: 17, pagesThisYear: 5100, currentStreak: 3, longestStreak: 12,
                     booksFinished: 40)
    let rows = BMChallenge.rows(you: you, them: sam)
    check("the comparison rows are the six measures, in the web's order",
          rows.map(\.label) == ["Books this year", "Pages this year", "Current streak", "Longest streak",
                                "Books all time", "Level"])
    check("streaks read in days and counts do not", rows.map(\.suffix) == ["", "", "d", "d", "", ""])
    check("whoever has more leads each row, and the reader ahead of that one is marked",
          rows.map(\.leader) == [.you, .you, .you, .you, .them, .you])
    check("the figures are each reader's own",
          rows[0].you == 22 && rows[0].them == 17 && rows[4].you == 34 && rows[4].them == 40
              && rows[5].you == 9 && rows[5].them == 6)
    let tied = BMChallenge.rows(you: member(level: 4, booksThisYear: 3), them: member(level: 4, booksThisYear: 3))
    check("a tie in a row is nobody's lead", tied[0].leader == .tie && tied[5].leader == .tie)

    // reading the bridge's answer
    func decode<T: Decodable>(_ json: String, as: T.Type = T.self) -> T? {
        try? JSONDecoder().decode(T.self, from: Data(json.utf8))
    }
    let answer: BMCompare? = decode(#"""
    {"year":2026,"month":"2026-12",
     "you":{"level":8,"booksThisYear":22,"pagesThisYear":7420,"booksThisMonth":3,"pagesThisMonth":640,
            "currentStreak":6,"longestStreak":21,"booksFinished":34},
     "them":{"level":6,"booksThisYear":17,"pagesThisYear":5100,"booksThisMonth":1,"pagesThisMonth":260,
             "currentStreak":3,"longestStreak":12,"booksFinished":40}}
    """#)
    check("the comparison decodes both readers and the month they are measured over",
          answer?.year == 2026 && answer?.month == "2026-12" && answer?.you.booksThisMonth == 3
              && answer?.them?.pagesThisMonth == 260 && answer?.them?.level == 6,
          String(describing: answer))
    let solo: BMCompare? = decode(#"{"year":2026,"month":"2026-12","you":{"booksThisYear":5}}"#)
    check("a solo instance has no other reader, and missing figures read as none",
          solo?.them == nil && solo?.you.booksThisYear == 5 && solo?.you.level == 1
              && solo?.you.pagesThisYear == 0, String(describing: solo))
    let lossy: BMCompare? = decode(#"{"month":"2026-12","you":{"booksThisYear":"9"},"them":"Sam"}"#)
    check("a figure sent as text is read, a reader that cannot be read is left out, and the year is this one",
          lossy?.you.booksThisYear == 9 && lossy?.them == nil
              && lossy?.year == Calendar.current.component(.year, from: Date()),
          String(describing: lossy))
    let old: BMTogether? = decode(#"{"partner":{"name":"Sam","online":false},"nudges":[],"sent":[],"notices":[]}"#)
    check("an answer from a bridge without the comparison still decodes", old?.compare == nil)
    check("the other reader's shelf is a destination the tab's path can hold",
          Set<BMDestination>([.partnerShelf]).count == 1)
}
