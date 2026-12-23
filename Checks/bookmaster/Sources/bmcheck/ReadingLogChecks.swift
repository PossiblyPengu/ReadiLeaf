import Foundation

/// Logging reading on a book's BookMaster page: where the field starts, the quick chips and Finish, the
/// write the bridge takes, the receipt the page shows and the timer — worked out away from the screen, as
/// BookMaster's own log form works them out.
func readingLogChecks() {
    section("Logging reading on a book’s page")

    func row(status: String = "reading", percent: Double? = nil, current: Int? = nil,
             format: String? = nil, audio: Int? = nil, listened: Int? = nil,
             pages: Int? = nil) -> BMShelfRow {
        BMShelfRow(userBookId: "ub1", bookId: "b1", title: "Dune", author: "Frank Herbert", status: status,
                   percent: percent, currentPage: current, format: format, audioMinutes: audio,
                   listenedMinutes: listened, totalPages: pages)
    }
    func sitting(_ json: String) -> BMSitting? {
        try? JSONDecoder().decode(BMSitting.self, from: Data(json.utf8))
    }
    let badge = BMAchievement(id: "a1", name: "Bookworm", icon: "🐛")

    // A book with pages goes by the page.
    let dune = BMReadingLog(row(percent: 25, current: 100, format: "ebook", pages: 400))
    check("a book with pages opens at its page, under its page count",
          !dune.timed && !dune.audio && dune.here == 100 && dune.ceiling == 400
              && dune.heading == "On page" && dune.suffix == "of 400",
          "\(dune.here) \(String(describing: dune.ceiling))")
    check("its field spells the page, a stretch and a place",
          dune.spell(100) == "100" && dune.say(25) == "25" && dune.place(45) == "p. 45"
              && dune.stepLabel(10) == "+10" && dune.stepName(10) == "Add 10 pages",
          "\(dune.spell(100)) \(dune.place(45))")
    check("its chips are pages, and Finish is offered while it has not reached the end",
          dune.steps == [10, 25, 50] && dune.offered == [10, 25, 50] && dune.finishOffered)
    check("a chip adds to the bookmark, held to the end of the book",
          dune.adding(50, to: 100) == 150 && dune.adding(50, to: 370) == 400)
    check("the box as it stands is nothing to save",
          dune.plan(draft: nil).usable == false && dune.plan(draft: nil).label == "Log"
              && dune.plan(draft: "").typed == false)
    check("a number behind the bookmark moves it",
          dune.plan(draft: "45").kind == .moved && dune.plan(draft: "45").label == "Move to p. 45"
              && dune.plan(draft: "45").forward == false && dune.plan(draft: "45").ahead == -55)
    check("a number ahead logs the stretch it covers",
          dune.plan(draft: "125").kind == .log && dune.plan(draft: "125").label == "Log +25"
              && dune.plan(draft: "125").forward == true && dune.plan(draft: "125").ahead == 25)
    check("the last page is the finish",
          dune.plan(draft: "400").kind == .finished && dune.plan(draft: "400").finishing
              && dune.plan(draft: "400").label == "Finish Book")
    check("a number past the end is not saved",
          dune.plan(draft: "450").tooFar && !dune.plan(draft: "450").usable
              && dune.plan(draft: "450").label == "Log")
    check("a fraction is no whole page", !dune.plan(draft: "12.5").typed)

    // The writes the bridge takes.
    let pages = dune.steps(dune.plan(draft: "125"), duration: 30)
    check("a stretch is one sitting, its percent from the bookmark to the number",
          pages == [.session(percentStart: 25, percentEnd: 31.25, listenedStart: nil, listenedEnd: nil,
                             duration: 30)],
          "\(pages)")
    let finish = dune.steps(dune.plan(draft: "400"), duration: 30)
    check("the finish logs the sitting first, then marks the book read",
          finish.count == 2 && finish.last == .progress(percent: 100, status: "read", listenedMinutes: nil),
          "\(finish)")
    let back = dune.steps(dune.plan(draft: "45"), duration: 30)
    check("a move behind is the bookmark alone — no sitting",
          back == [.progress(percent: 11.25, status: nil, listenedMinutes: nil)] && back.count == 1,
          "\(back)")
    let moved = dune.kept(125)
    check("the row keeps the page and the percent BookMaster shows",
          moved.currentPage == 125 && moved.percent == 31.3 && moved.listenedMinutes == nil,
          "\(moved)")

    // What the page shows after it.
    let logged = dune.receipt(dune.plan(draft: "125"), session: sitting(
        #"{"id":"s1","session_date":"2026-12-22","pages_start":100,"pages_end":125,"duration_minutes":30}"#),
        badges: [], title: "Dune")
    check("a sitting logged shows what it was and the way back",
          logged.label == "Logged 25 pages" && logged.percent == 31.3 && logged.currentPage == 125
              && logged.status == "reading" && logged.undo?.sessionId == "s1",
          "\(logged)")
    check("…undo takes the sitting out and puts the bookmark back",
          logged.undo?.step == .progress(percent: 25, status: nil, listenedMinutes: nil)
              && logged.undo?.before.currentPage == 100 && logged.undo?.before.percent == 25
              && logged.undo?.status == "reading")
    let awarded = dune.receipt(dune.plan(draft: "125"), session: logged.sitting, badges: [badge], title: "Dune")
    check("a sitting that earned a badge cannot be taken back",
          awarded.undo == nil && awarded.badges.count == 1)
    let corrected = dune.receipt(dune.plan(draft: "45"), session: nil, badges: [], title: "Dune")
    check("a bookmark correction can be taken back too",
          corrected.label == "Moved to p. 45" && corrected.undo?.sessionId == nil
              && corrected.undo?.step == .progress(percent: 25, status: nil, listenedMinutes: nil))
    let done = dune.receipt(dune.plan(draft: "400"), session: logged.sitting, badges: [badge], title: "Dune")
    check("a finish counts a read — the row is read at its last page, and no undo is offered",
          done.label == "Finished “Dune”" && done.percent == 100 && done.currentPage == 400
              && done.status == "read" && done.undo == nil)

    // An audiobook with no length goes by the percent.
    let audio = BMReadingLog(row(percent: 40, current: 40, format: "audio"))
    check("an audiobook without a length opens at its percent, on 100",
          !audio.timed && audio.audio && audio.here == 40 && audio.ceiling == 100
              && audio.heading == "Listened" && audio.suffix == "%")
    check("its chips are percent, a stretch going on from the bookmark",
          audio.steps == [5, 10, 25] && audio.stepLabel(5) == "+5%" && audio.stepName(5) == "Add 5 percent"
              && audio.place(45) == "45%" && audio.say(5) == "5%")
    check("a percent ahead logs the sitting it covers",
          audio.plan(draft: "45").kind == .log && audio.plan(draft: "45").label == "Log +5%"
              && audio.steps(audio.plan(draft: "45")) == [
                  .session(percentStart: 40, percentEnd: 45, listenedStart: nil, listenedEnd: nil, duration: nil),
              ])
    let audioLogged = audio.receipt(audio.plan(draft: "45"), session: logged.sitting, badges: [], title: "Dune")
    check("a percent logged says so", audioLogged.label == "Logged 5%" && audioLogged.percent == 45)

    // An audiobook with a page count keeps its percent, and its page column behind it.
    let counted = BMReadingLog(row(percent: 40, current: 160, format: "audio", pages: 400))
    check("an audiobook with pages goes by the percent and works the page out",
          counted.here == 40 && counted.ceiling == 100 && counted.storedPage(45) == 180
              && counted.kept(45).percent == 45 && counted.kept(45).currentPage == 180)

    // An audiobook with a length goes by the minute.
    let timed = BMReadingLog(row(percent: 64, current: 461, format: "audio", audio: 720, listened: 461))
    check("a timed audiobook opens at its minute, on its length",
          timed.timed && timed.here == 461 && timed.ceiling == 720 && timed.heading == "Listened to"
              && timed.suffix == "of 12:00",
          "\(timed.here) \(String(describing: timed.ceiling))")
    check("its field spells a clock, and its chips are minutes",
          timed.spell(461) == "7:41" && timed.place(720) == "12:00" && timed.say(65) == "1h 5m"
              && timed.stepLabel(15) == "+15m" && timed.stepLabel(60) == "+1h"
              && timed.stepName(60) == "Add 1h" && timed.steps == [15, 30, 60])
    check("minutes are parsed as a clock reads them",
          timed.parse("8:00") == 480 && timed.parse("1h 5m") == 65 && timed.parse("3h42") == 222
              && timed.parse("42m") == 42 && timed.parse("42") == 42
              && timed.parse("3:75") == nil && timed.parse("soon") == nil)
    check("a minute ahead logs the listening, even where the percent hardly moves",
          timed.plan(draft: "8:00").kind == .log && timed.plan(draft: "8:00").label == "Log +19m"
              && timed.plan(draft: "8:00").ahead == 19,
          timed.plan(draft: "8:00").label)
    let minutes = timed.steps(timed.plan(draft: "8:00"), duration: 20)
    check("a timed sitting carries its minutes from and to",
          minutes.count == 1 && minutes[0] == .session(percentStart: 461.0 / 720 * 100,
                                                       percentEnd: 480.0 / 720 * 100,
                                                       listenedStart: 461, listenedEnd: 480, duration: 20),
          "\(minutes)")
    let listened = timed.receipt(timed.plan(draft: "8:00"), session: logged.sitting, badges: [], title: "Dune")
    check("…and the row keeps the minute got to",
          listened.label == "Logged 19m listened" && listened.listenedMinutes == 480
              && listened.undo?.step == .progress(percent: 461.0 / 720 * 100, status: nil, listenedMinutes: 461),
          "\(listened)")
    check("a minute behind corrects the bookmark and its minutes",
          timed.plan(draft: "7:00").kind == .moved && timed.plan(draft: "7:00").label == "Move to 7:00"
              && timed.steps(timed.plan(draft: "7:00")) == [
                  .progress(percent: 420.0 / 720 * 100, status: nil, listenedMinutes: 420),
              ])
    check("the end of a timed audiobook finishes it, the sitting first",
          timed.plan(draft: "12:00").kind == .finished
              && timed.steps(timed.plan(draft: "12:00")).count == 2
              && timed.steps(timed.plan(draft: "12:00")).last == .progress(percent: 100, status: "read",
                                                                           listenedMinutes: nil))

    // A book with no page count still goes by the page, with no end to stop at.
    let bare = BMReadingLog(row(current: 10, format: "ebook"))
    check("a book with no page count has no ceiling to enforce",
          bare.ceiling == nil && bare.suffix == nil && !bare.finishOffered && bare.offered == bare.steps)
    check("its push carries the number itself, and the row keeps it",
          bare.pushPercent(25) == 25 && bare.steps(bare.plan(draft: "25")) == [
              .session(percentStart: 10, percentEnd: 25, listenedStart: nil, listenedEnd: nil, duration: nil),
          ])

    // A finished book starts over, and a re-read keeps the read count.
    let finished = BMReadingLog(row(status: "read", percent: 100, current: 400, format: "ebook", pages: 400))
    check("a finished book offers a re-read, back to page one and Reading",
          finished.canReread && !dune.canReread
              && finished.reread == .progress(percent: 0, status: "reading", listenedMinutes: nil)
              && finished.rereadKept.percent == 0 && finished.rereadKept.currentPage == 0
              && finished.rereadKept.listenedMinutes == nil)

    // The timer counts up, and Done hands its whole minutes in.
    let t0 = Date(timeIntervalSince1970: 1_780_000_000)
    var timer = BMReadingTimer()
    check("a timer at rest counts nothing", timer.state == .idle && timer.clock(at: t0) == "00:00")
    timer.start(at: t0)
    check("a running timer counts up, and a minute is a sitting",
          timer.state == .running && timer.elapsed(at: t0 + 90) == 90 && timer.minutes(at: t0 + 90) == 1
              && timer.clock(at: t0 + 90) == "01:30")
    check("under a minute reads as none", timer.minutes(at: t0 + 59) == 0)
    timer.pause(at: t0 + 90)
    check("a pause keeps what it counted, through as long as it stays paused",
          timer.state == .paused && timer.elapsed(at: t0 + 900) == 90 && timer.minutes(at: t0 + 900) == 1)
    timer.start(at: t0 + 900)
    check("resuming counts on from there",
          timer.elapsed(at: t0 + 930) == 120 && timer.minutes(at: t0 + 930) == 2)
    timer.reset()
    check("put back to nothing", timer.state == .idle && timer.elapsed(at: t0 + 930) == 0)
    check("the timer’s Done ends half an hour on, held to the end of the book",
          dune.defaultEnd() == 130 && BMReadingLog(row(percent: 95, current: 380, format: "ebook",
                                                        pages: 400)).defaultEnd() == 400
              && audio.defaultEnd() == 50 && timed.defaultEnd() == 491)
}
