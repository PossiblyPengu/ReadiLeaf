import Foundation

/// Where the other reader is across the suite (`BMPresence.swift`): the same names and words as every other
/// card in the suite, and where a tap on the line goes from this phone.
func runPresenceChecks() {
    section("Suite presence")

    func beat(_ online: Bool = false, _ place: String? = nil, _ at: Int = 0) -> BMAppPresence {
        BMAppPresence(online: online, place: place, lastSeenAt: at)
    }

    check("the words every app uses: just now, minutes, hours, days",
          BMPresence.ago(1_000_000, now: 1_030_000) == "just now"
              && BMPresence.ago(1_000_000, now: 1_000_000 + 5 * 60_000) == "5m ago"
              && BMPresence.ago(1_000_000, now: 1_000_000 + 3 * 3_600_000) == "3h ago"
              && BMPresence.ago(1_000_000, now: 1_000_000 + 2 * 86_400_000) == "2d ago")
    check("a clock that says they were here later reads as just now, not a negative",
          BMPresence.ago(2_000_000, now: 1_000_000) == "just now")

    let now = 1_800_000_000_000
    let online = BMPresence.whereabouts([
        "bookmaster": beat(false, "library", now - 300_000),
        "quest-log": beat(true, "operations", now - 60_000),
    ])
    check("an app they are in now beats one they have left, however recently",
          online?.app == .questLog && online?.online == true && online?.place == "missions")
    check("…and the line says where: In Quest Log · missions",
          online.map { BMPresence.text($0, now: now) } == "In Quest Log · missions",
          online.map { BMPresence.text($0, now: now) } ?? "nil")
    let recent = BMPresence.whereabouts([
        "kindred": beat(false, "notes", now - 20_000),
        "bookmaster": beat(false, "today", now - 90_000),
    ])
    check("with nobody online, the one heard from last says it: Last seen just now in Kindred",
          recent?.app == .kindred
              && recent.map { BMPresence.text($0, now: now) } == "Last seen just now in Kindred",
          recent.map { BMPresence.text($0, now: now) } ?? "nil")
    let stale = BMPresence.whereabouts(["kindred": beat(false, "notes", now - 5 * 60_000)])
    check("a last seen five minutes ago says so: Last seen 5m ago in Kindred",
          stale.map { BMPresence.text($0, now: now) } == "Last seen 5m ago in Kindred",
          stale.map { BMPresence.text($0, now: now) } ?? "nil")
    let unknown = BMPresence.whereabouts(["pager": beat(true, "inbox", now)])
    check("an app this build does not know is left out", unknown == nil)
    let strange = BMPresence.whereabouts(["kindred": beat(true, "elsewhere", now)])
    check("a screen it does not know still says they are there, not where: In Kindred · looking around",
          strange?.place == nil && strange.map { BMPresence.text($0, now: now) } == "In Kindred · looking around")
    let tie = BMPresence.whereabouts([
        "vivarium": beat(true, "library", now),
        "quest-log": beat(true, "play", now),
    ])
    check("two heard from at the same moment name the one the server lists first", tie?.app == .questLog)

    check("each app has its name and places as the suite words them",
          BMSuiteApp.allCases.map(\.name) == ["BookMaster", "Quest Log", "Kindred", "Vivarium Reader"]
              && BMSuiteApp.bookmaster.places["search"] == "finding a book"
              && BMSuiteApp.questLog.places["operations"] == "missions"
              && BMSuiteApp.kindred.places["today"] == "today’s question"
              && BMSuiteApp.vivarium.places["stats"] == "their stats")

    // where a tap goes
    let ql = BMPresence.link(BMWhereabouts(app: .questLog, online: true, place: "missions",
                                           placeId: "operations", lastSeenAt: now))
    check("Quest Log opens at the tab they are on, on the shared host",
          ql == .web(.questLog, BMWebNav.address("/quest-log/", query: [URLQueryItem(name: "tab", value: "operations")])),
          "\(ql)")
    let qlGone = BMPresence.link(BMWhereabouts(app: .questLog, online: false, place: "missions",
                                               placeId: "operations", lastSeenAt: now))
    check("…and once they have gone, at its front door",
          qlGone == .web(.questLog, BMWebNav.address("/quest-log/")))
    let qlChat = BMPresence.link(BMWhereabouts(app: .questLog, online: true, place: "the chat", placeId: "chat",
                                               lastSeenAt: now))
    check("the chat is not a tab Quest Log reads, so it gets its front door",
          qlChat == .web(.questLog, BMWebNav.address("/quest-log/")))

    let kPlace = BMPresence.link(BMWhereabouts(app: .kindred, online: true, place: "notes", placeId: "notes",
                                               lastSeenAt: now))
    check("Kindred opens at the screen they are on, on the shared host",
          kPlace == .web(.kindred, BMWebNav.address("/kindred/notes")), "\(kPlace)")
    let kAway = BMPresence.link(BMWhereabouts(app: .kindred, online: false, place: "notes", placeId: "notes",
                                              lastSeenAt: now))
    check("…and once they have gone, at its front door",
          kAway == .web(.kindred, BMWebNav.address("/kindred/today")))
    let kOdd = BMPresence.link(BMWhereabouts(app: .kindred, online: true, place: nil, placeId: "nope",
                                             lastSeenAt: now))
    check("a screen Kindred does not know gets its front door too",
          kOdd == .web(.kindred, BMWebNav.address("/kindred/today")))

    let bmLibrary = BMPresence.link(BMWhereabouts(app: .bookmaster, online: true, place: "the library",
                                                  placeId: "library", lastSeenAt: now))
    check("BookMaster opens the chapter they are on: the library is the Shelf", bmLibrary == .chapter(.shelf))
    check("…Together its chapter, and the chat the chat",
          BMPresence.link(BMWhereabouts(app: .bookmaster, online: true, place: "Together", placeId: "together",
                                        lastSeenAt: now)) == .chapter(.together)
              && BMPresence.link(BMWhereabouts(app: .bookmaster, online: true, place: "the chat", placeId: "chat",
                                               lastSeenAt: now)) == .chat)
    check("…and one it does not know, Today",
          BMPresence.link(BMWhereabouts(app: .bookmaster, online: false, place: nil, placeId: "nope",
                                        lastSeenAt: now)) == .chapter(.today))

    check("Vivarium Reader opens the tab they are on: the library, the reader, the BookMaster tab",
          BMPresence.link(BMWhereabouts(app: .vivarium, online: true, place: "the library", placeId: "library",
                                        lastSeenAt: now)) == .tab(.library)
              && BMPresence.link(BMWhereabouts(app: .vivarium, online: true, place: "a book", placeId: "reader",
                                               lastSeenAt: now)) == .tab(.reading)
              && BMPresence.link(BMWhereabouts(app: .vivarium, online: true, place: "the player", placeId: "player",
                                               lastSeenAt: now)) == .tab(.reading)
              && BMPresence.link(BMWhereabouts(app: .vivarium, online: true, place: "the BookMaster tab",
                                               placeId: "bookmaster", lastSeenAt: now)) == .tab(.bookmaster))
    check("…their stats the Progress chapter, settings the sheet, and the chat the chat",
          BMPresence.link(BMWhereabouts(app: .vivarium, online: true, place: "their stats", placeId: "stats",
                                        lastSeenAt: now)) == .chapter(.progress)
              && BMPresence.link(BMWhereabouts(app: .vivarium, online: true, place: "settings", placeId: "settings",
                                               lastSeenAt: now)) == .settings
              && BMPresence.link(BMWhereabouts(app: .vivarium, online: true, place: "the chat", placeId: "chat",
                                               lastSeenAt: now)) == .chat)

    let decoded: BMAppPresence? = try? JSONDecoder().decode(
        BMAppPresence.self, from: Data(#"{"online":1,"place":"notes","last_seen_at":1780000000000}"#.utf8))
    check("a beat is read as every app sends it: online as 0/1, its place and its last-seen key",
          decoded?.online == true && decoded?.place == "notes" && decoded?.lastSeenAt == 1_780_000_000_000,
          String(describing: decoded))
    let partner: BMPartner? = try? JSONDecoder().decode(
        BMPartner.self,
        from: Data(#"{"name":"Sam","online":true,"apps":{"kindred":{"online":true,"place":"notes","last_seen_at":1780000000000}}}"#.utf8))
    let bare: BMPartner? = try? JSONDecoder().decode(
        BMPartner.self, from: Data(#"{"name":"Sam","online":false}"#.utf8))
    check("the partner's apps decode, and one from an older bridge has none",
          partner?.apps["kindred"]?.place == "notes" && bare?.apps.isEmpty == true)
}
