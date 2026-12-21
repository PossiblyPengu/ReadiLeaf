import Foundation

/// Reading goals shared with BookMaster (`ReadingGoals`, `BMGoal`): the year goal is BookMaster's yearly goal
/// (books, pages or hours), the month goal its monthly books goal, and a pull mirrors them into the phone.
func readingGoalsChecks() {
    section("Reading goals shared with BookMaster")

    let year = 2026
    let hours = BMGoal(id: "h", type: "yearly_hours", target: 100, year: year, current: 2.5)
    let oldBooks = BMGoal(id: "b", type: "yearly_books", target: 20, year: 2025, current: 20)
    let month = BMGoal(id: "m", type: "monthly_books", target: 3, year: year, month: 3, current: 1)
    let otherMonth = BMGoal(id: "m2", type: "monthly_books", target: 5, year: year, month: 4, current: 0)

    check("a year goal maps to BookMaster's yearly kind and back",
          ReadingGoals.type(for: .books) == "yearly_books"
              && ReadingGoals.type(for: .pages) == "yearly_pages"
              && ReadingGoals.type(for: .hours) == "yearly_hours"
              && ReadingGoals.kind(for: "yearly_hours") == .hours
              && ReadingGoals.kind(for: "monthly_books") == nil,
          "\(ReadingGoals.type(for: .hours)) \(String(describing: ReadingGoals.kind(for: "yearly_hours")))")
    check("this year's goal is the one for its year, not one gone by",
          ReadingGoals.yearGoal(in: [oldBooks, hours], year: year)?.id == "h"
              && ReadingGoals.yearGoal(in: [oldBooks], year: year) == nil)
    check("the month goal is the one for its month",
          ReadingGoals.monthGoal(in: [month, otherMonth], year: year, month: 3)?.id == "m"
              && ReadingGoals.monthGoal(in: [otherMonth], year: year, month: 3) == nil)
    check("BookMaster's year goal is Vivarium Reader's year goal",
          ReadingGoals.goal(from: hours) == ReadingYear.Goal(kind: .hours, amount: 100))

    let fromRemote = ReadingGoals.mirrorYear(
        remote: hours, localKind: .books, localAmount: 20, shared: false, year: year)
    check("a goal on BookMaster becomes the year goal here and is shared",
          fromRemote == ReadingGoals.YearMirror(kind: .hours, amount: 100, shared: true, migrate: false),
          "\(fromRemote)")
    let cleared = ReadingGoals.mirrorYear(
        remote: nil, localKind: .pages, localAmount: 5_000, shared: true, year: year)
    check("a goal cleared on BookMaster clears the year goal here",
          cleared == ReadingGoals.YearMirror(kind: .pages, amount: 0, shared: true, migrate: false),
          "\(cleared)")
    let migrate = ReadingGoals.mirrorYear(
        remote: nil, localKind: .hours, localAmount: 50, shared: false, year: year)
    check("a local goal BookMaster has not seen is kept to be sent up",
          migrate == ReadingGoals.YearMirror(kind: .hours, amount: 50, shared: false, migrate: true),
          "\(migrate)")
    let monthFromRemote = ReadingGoals.mirrorMonth(
        remote: month, localAmount: 0, shared: false, year: year, month: 3)
    check("a month goal on BookMaster becomes the month goal here",
          monthFromRemote == ReadingGoals.MonthMirror(amount: 3, shared: true, migrate: false),
          "\(monthFromRemote)")
    let monthCleared = ReadingGoals.mirrorMonth(
        remote: nil, localAmount: 2, shared: true, year: year, month: 3)
    check("a month goal cleared on BookMaster clears here",
          monthCleared == ReadingGoals.MonthMirror(amount: 0, shared: true, migrate: false),
          "\(monthCleared)")

    // The pages BookMaster counts for a sitting, from the same percents: pages of the book when it has a page count.
    check("pages come from the book's pages, as BookMaster works them out",
          ReadingSession.pages(start: 0.2, end: 0.4, totalPages: 400) == 80
              && ReadingSession.pages(start: 0.2, end: 0.4, totalPages: nil) == 20,
          "\(ReadingSession.pages(start: 0.2, end: 0.4, totalPages: 400))")

    let paged = ReadingSession(bookID: UUID(), title: "Dune", end: Date(), minutes: 30,
                               progressStart: 0.2, progressEnd: 0.4, audio: false, pages: 80)
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    let date = calendar.date(from: DateComponents(year: year, month: 3, day: 2))!
    var inYear = paged
    inYear.end = date
    let report = ReadingYear.compute([inYear], year: year, calendar: calendar)
    let pagesGoal = ReadingYear.Goal(kind: .pages, amount: 1_000)
    check("a pages goal counts the year's pages and reads its label",
          report.pagesRead == 80 && pagesGoal.label(report) == "80 of 1,000 pages"
              && abs(pagesGoal.progress(report) - 0.08) < 0.0001 && pagesGoal.aim == "1,000 pages",
          "\(report.pagesRead) pages, \(pagesGoal.label(report))")

    let decoded: BMGoal? = try? JSONDecoder().decode(
        BMGoal.self, from: Data(#"{"id":"g","type":"yearly_hours","target":100,"year":2026,"current":2.5,"progress":null}"#.utf8))
    check("a BookMaster hours goal decodes with its title and figure",
          decoded?.title == "Hours in 2026" && decoded?.figure == "2.5 of 100 hours"
              && decoded?.current == 2.5 && decoded?.met == false && decoded?.type == "yearly_hours",
          "\(String(describing: decoded?.current)) \(String(describing: decoded?.figure))")
    check("a monthly books goal names its month, and one book is one book",
          BMGoal(id: "m", type: "monthly_books", target: 1, year: year, month: 3, current: 1).figure
              == "1 of 1 book")
}
