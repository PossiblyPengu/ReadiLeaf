import Foundation

/// The made-up Vivarium link the simulator run uses (`BMFake`, Debug builds only): its shelf, partner and a book's
/// notes, decoded here as the client decodes them — a fixture a real Vivarium would reject fails this instead.
func fakeBookMasterChecks() {
    #if DEBUG
    section("Made-up Vivarium link")

    let shelf = BMFake.shelf
    check("the fake shelf decodes, with the book the seeded library has",
          shelf.count == 10 && shelf.contains { $0.title == "Moby-Dick" && $0.status == "reading" },
          "\(shelf.count) rows")
    check("its up-next ladder is 1, 2, and a finished row has stars",
          shelf.first { $0.upNext == 1 }?.title == "Piranesi" && shelf.first { $0.upNext == 2 }?.title == "The Dispossessed"
              && shelf.first { $0.rating == 4 }?.title == "Emma")
    check("a row carries a position, a format and a shelf set aside",
          shelf.first { $0.percent == 64 }?.format == "audio"
              && shelf.first { $0.percent == 64 }?.audioMinutes == 720
              && shelf.first { $0.percent == 64 }?.listenedMinutes == 461
              && shelf.first { $0.percent == 18 }?.title == "Moby-Dick"
              && shelf.first { $0.percent == 18 }?.currentPage == 76
              && shelf.first { $0.percent == 18 }?.totalPages == 420
              && shelf.first { $0.status == "abandoned" }?.title == "Walden")

    let together = BMFake.together
    check("the fake partner decodes, reading, with a suggestion waiting, one sent and where they are",
          together?.partner?.name == "Sam" && together?.partner?.online == true
              && together?.partner?.reading?.percent == 41 && together?.nudges.count == 1
              && together?.sent.count == 1 && together?.notices.count == 3
              && together?.partner?.apps["kindred"]?.place == "notes",
          "\(together?.nudges.count ?? -1) nudges")
    let compare = together?.compare
    check("the fake comparison decodes: both readers, the year and the month, levels and streaks",
          compare?.year == 2026 && compare?.month == "2026-12"
              && compare?.you.level == 8 && compare?.you.booksThisYear == 22
              && compare?.you.pagesThisYear == 7420 && compare?.you.booksThisMonth == 3
              && compare?.you.pagesThisMonth == 640 && compare?.you.currentStreak == 6
              && compare?.you.longestStreak == 21 && compare?.you.booksFinished == 34
              && compare?.them?.level == 6 && compare?.them?.booksThisYear == 17
              && compare?.them?.pagesThisYear == 5100 && compare?.them?.booksThisMonth == 1
              && compare?.them?.pagesThisMonth == 260 && compare?.them?.currentStreak == 3
              && compare?.them?.longestStreak == 12 && compare?.them?.booksFinished == 40,
          "\(String(describing: compare))")

    let thread = BMFake.thread
    check("the fake thread decodes: one note read, one sealed ahead, the reader's own",
          thread?.you == "debug" && thread?.comments.count == 3
              && thread?.comments.first { $0.id == "c1" }?.content != nil
              && thread?.comments.first { $0.id == "c2" }?.ahead == true
              && thread?.comments.first { $0.id == "c2" }?.content == nil
              && thread?.comments.first { $0.id == "c3" }?.userId == "debug",
          "\(thread?.comments.count ?? -1) notes")

    let chat = BMFake.chat
    check("the fake chat decodes: Sam's, the reader's and one from Kindred, with the reader's last message seen",
          chat?.messages.count == 3 && chat?.partner?.displayName == "Sam"
              && chat?.me.id == "debug" && chat?.messages.first?.userId == "sam"
              && chat?.messages.last?.app == "kindred"
              && chat?.read.theirs == 42 && chat?.complete == true && chat?.typing == 0
              && chat?.questLogRole == "giver",
          "\(chat?.messages.count ?? -1) messages")

    // the native pages' answers, as the client decodes them
    func answer<T: Decodable>(_ path: String, _ query: [String: String] = [:], as: T.Type = T.self) -> T? {
        guard let json = BMFake.answer(path, query: query, shelf: shelf, together: together) else { return nil }
        return try? JSONDecoder().decode(T.self, from: Data(json.utf8))
    }
    let overview: BMOverview? = answer("overview")
    check("the fake overview: a streak, three goals (one met), two badges",
          overview?.stats.currentStreak == 6 && overview?.goals.count == 3
              && overview?.goals.filter(\.met).count == 1 && overview?.recentAchievements.count == 2
              && overview?.booksThisYear == 22)
    let stats: BMStats? = answer("stats")
    check("the fake stats: a level part way, a week of sittings, two on the go",
          stats?.level == 8 && stats?.xpProgress == 0.62 && stats?.recentActivity.count == 7
              && stats?.currentlyReading.count == 2 && stats?.currentlyReading.first?.percent == 18
              && stats?.headline.booksFinished == 34)
    struct Badges: Decodable {
        var achievements: [BMBadge]
        init(from decoder: Decoder) throws { achievements = try decoder.container(keyedBy: BMKey.self).list("achievements") }
    }
    let badges: Badges? = answer("achievements")
    check("the fake badge wall: nine badges in Vivarium's five categories, five earned",
          badges?.achievements.count == 9 && badges?.achievements.filter(\.earned).count == 5
              && badges?.achievements.first { !$0.earned }?.progress == 0.68
              && Set(badges?.achievements.map(BMBadgeWall.category) ?? []) == Set(BMBadgeWall.order))
    if let wall = badges?.achievements {
        let shelves = BMBadgeWall.shelves(wall, show: .all)
        check("…shelved in Vivarium's order, each led by what was earned, newest first, then the closest",
              shelves.map(\.category) == BMBadgeWall.order
                  && shelves.first?.badges.map(\.name) == ["Bookworm", "First Chapter", "Bibliophile"]
                  && shelves.first.map { "\($0.earned) of \($0.total)" } == "2 of 3",
              shelves.map { "\($0.category): \($0.badges.map(\.name))" }.joined(separator: "; "))
        check("…and the XP is the earned badges' (200 + 100 + 50 + 250 + 150)", BMBadgeWall.xp(wall) == 750)
    }
    let theirs: BMTheirShelf? = answer("partner-shelf")
    check("the fake partner shelf: Sam, a year, four books, their totals and their one page",
          theirs?.name == "Sam" && theirs?.books.count == 4 && theirs?.booksThisYear == 17
              && theirs?.books.first?.percent == 41 && theirs?.counts?.total == 4
              && theirs?.counts?.counts["read"] == 2 && theirs?.hasMore == false && theirs?.limit == 24)
    let read: BMTheirShelf? = answer("partner-shelf", ["status": "read"])
    let found: BMTheirShelf? = answer("partner-shelf", ["q": "frank dune"])
    let sorted: BMTheirShelf? = answer("partner-shelf", ["sort": "title"])
    check("…and the fake shelf is filtered, searched and ordered the way the page asks",
          read?.books.map(\.title) == ["Station Eleven", "Emma"] && found?.books.map(\.title) == ["Dune"]
              && sorted?.books.map(\.title) == ["Dune", "Emma", "Station Eleven", "The Overstory"],
          "\(read?.books.map(\.title) ?? []) \(found?.books.map(\.title) ?? [])")
    let wrapped: BMWrapped? = answer("wrapped")
    check("the fake year: twelve months, the shelf, the tastes, its marks and the year before",
          wrapped?.year == 2026 && wrapped?.allMonths.count == 12 && wrapped?.months.count == 12
              && wrapped?.totalMinutes == 6340 && wrapped?.readingDays == 194 && wrapped?.longestStreak == 21
              && wrapped?.averageRating == 4.3 && wrapped?.topGenres.first?.name == "Science fiction"
              && wrapped?.topGenres.first?.count == 9 && wrapped?.topAuthors.first?.count == 4
              && wrapped?.topRated?.title == "The Dispossessed"
              && wrapped?.topRated?.detail == "Ursula K. Le Guin · 5 of 5"
              && wrapped?.longestBook?.detail == "Herman Melville · 610 pages"
              && wrapped?.fastestBook?.detail == "Susanna Clarke · in 3 days"
              && wrapped?.longestSitting?.detail == "142 minutes" && wrapped?.bestDay == "Sunday"
              && wrapped?.books.count == 6 && wrapped?.books.first?.userBookId == "u3"
              && wrapped?.lastFinished?.title == "The Dispossessed"
              && wrapped?.previousYear.booksRead == 18 && wrapped?.previousYear.pagesRead == 5900
              && wrapped?.previousYear.sessions == 151)
    let picks: BMPicks? = answer("recommendations")
    check("the fake picks: authors, subjects and Sam's", picks?.authors.count == 2 && picks?.subjects.count == 2
              && picks?.partnerName == "Sam" && picks?.partnerPicks.count == 2 && picks?.partnerPicks.first?.openLibraryId == nil)
    struct SeriesList: Decodable {
        var series: [BMSeries]
        init(from decoder: Decoder) throws { series = try decoder.container(keyedBy: BMKey.self).list("series") }
    }
    let series: SeriesList? = answer("series")
    check("the fake series list, one with no length given",
          series?.series.count == 2 && series?.series.first?.progressLabel == "1 of 4 read"
              && series?.series.last?.length == 3)
    let run: BMSeriesDetail? = answer("series-detail", ["id": "s1"])
    check("the fake series in order, the next one up the first not finished",
          run?.books.map(\.position) == [1, 2, 3, 4] && run?.next?.title == "The Fall of Hyperion"
              && run?.books[2].key == .book("b8") && run?.books[0].key == .pin("u4"))
    check("…counted from its books, since the answer's series row carries no tally (it read \"0 of 4\")",
          run?.series.read == 0 && run?.read == 1 && run?.progressLabel == "1 of 4 read" && run?.fraction == 0.25,
          run?.progressLabel ?? "nil")
    check("…and a series it has no answer for is not found", BMFake.answer("series-detail", query: ["id": "zz"],
                                                                         shelf: shelf, together: together) == nil)
    let moby: BMBookPage? = answer("book", ["ub": "u1"])
    check("the fake book page: the row, the catalogue, two sittings, a quote, a bookmark, Sam's copy and the thread",
          moby?.book?.userBookId == "u1" && moby?.catalogue?.genres == ["Fiction", "Adventure"]
              && moby?.sittings.count == 2 && moby?.kept.count == 1 && moby?.bookmarks.count == 1
              && moby?.bookmarks.first?.title == "Chapter 3" && moby?.bookmarks.first?.color == "blue"
              && moby?.theirs?.rating == 5
              && moby?.comments.count == 3 && moby?.comments.first { $0.ahead }?.content == nil)
    let dune: BMBookPage? = answer("book", ["book": "cb1"])
    check("a book on Sam's shelf alone: the catalogue and Sam's copy, no row of the reader's",
          dune?.book == nil && dune?.catalogue?.title == "Dune" && dune?.theirs?.percent == 41)
    check("a pin that is not on the shelf is not found", BMFake.answer("book", query: ["ub": "nope"],
                                                                      shelf: shelf, together: together) == nil)
    struct Kept: Decodable {
        var quotes: [BMKept]
        init(from decoder: Decoder) throws { quotes = try decoder.container(keyedBy: BMKey.self).list("quotes") }
    }
    let kept: Kept? = answer("quotes")
    check("the fake quotes: one quote, one note, each with its book",
          kept?.quotes.count == 2 && kept?.quotes.last?.isNote == true && kept?.quotes.first?.title == "Moby-Dick")
    struct Marks: Decodable {
        var bookmarks: [BMBookmark]
        init(from decoder: Decoder) throws { bookmarks = try decoder.container(keyedBy: BMKey.self).list("bookmarks") }
    }
    let marks: Marks? = answer("bookmarks")
    check("the fake bookmarks: a page's place with its note and colour, and an audiobook's moment",
          marks?.bookmarks.count == 2 && marks?.bookmarks.first?.title == "Chapter 3"
              && marks?.bookmarks.first?.note == "Where the whale appears"
              && marks?.bookmarks.first?.momentLabel == "12% through"
              && marks?.bookmarks.last?.isAudio == true && marks?.bookmarks.last?.momentLabel == "37:00")
    #endif
}
