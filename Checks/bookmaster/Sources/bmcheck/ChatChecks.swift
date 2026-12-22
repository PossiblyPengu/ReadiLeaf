import Foundation

// Checks for the chat's pure half: whether the suite's feed says a message waits, the floating button,
// and the shared room's messages, reactions, paging and day-and-burst layout. (The screen and the bridge
// are checked by the build and BookMaster's own tests.)

@MainActor
func runChatChecks() {
    section("Shared chat")

    // ---- the unread notice
    let chatNotice = BMNotice(id: "bookmaster:chat:42", app: "bookmaster", text: "Kristen: hi")
    let other = BMNotice(id: "bookmaster:suggestion:7", app: "bookmaster", text: "A book")
    check("the feed's chat notice is found among the others",
          BMChat.unreadNotice([other, chatNotice])?.id == "bookmaster:chat:42" && BMChat.unreadNotice([other]) == nil
          && BMChat.unreadNotice([]) == nil)

    // ---- the unread dot, and the floating button
    let waiting = BMNotice(id: "bookmaster:chat:42", app: "bookmaster", text: "Kristen: hi")
    let newer = BMNotice(id: "bookmaster:chat:43", app: "bookmaster", text: "Kristen: again")
    check("an unread message shows until it has been opened",
          BMChat.unread([waiting], seen: nil)?.id == "bookmaster:chat:42" && BMChat.unread([waiting], seen: "bookmaster:chat:42") == nil
          && BMChat.unread([], seen: nil) == nil)
    check("…and a newer one brings the dot back", BMChat.unread([newer], seen: "bookmaster:chat:42")?.id == "bookmaster:chat:43")

    check("the button shows for a linked reader who has it on",
          BMChatButton.isShown(linked: true, enabled: true, readerOpen: false, hiders: 0))
    check("…not unlinked, not switched off, not over the reader, not over the chat or a web page",
          !BMChatButton.isShown(linked: false, enabled: true, readerOpen: false, hiders: 0)
          && !BMChatButton.isShown(linked: true, enabled: false, readerOpen: false, hiders: 0)
          && !BMChatButton.isShown(linked: true, enabled: true, readerOpen: true, hiders: 0)
          && !BMChatButton.isShown(linked: true, enabled: true, readerOpen: false, hiders: 1))

    typealias Spot = BMChatButton.Spot
    check("a spot is kept as text and read back",
          Spot(stored: Spot.standard.stored) == Spot.standard && Spot(stored: "l:250") == Spot(trailing: false, y: 0.25)
          && Spot(trailing: true, y: 0.3333).stored == "t:333")
    check("…and anything else is refused",
          Spot(stored: "") == nil && Spot(stored: "t") == nil && Spot(stored: "x:100") == nil && Spot(stored: "t:abc") == nil
          && Spot(stored: "t:1001") == nil && Spot(stored: "t:-1") == nil && Spot(stored: "t:1:2") == nil)
    check("a height outside the band is held to it",
          Spot(trailing: true, y: -3).y == 0 && Spot(trailing: true, y: 7).y == 1 && Spot(trailing: true, y: .nan).y == Spot.standardY
          && Spot.standard.flipped == Spot(trailing: false, y: Spot.standardY))
    // a 400-wide screen whose free band runs 100…700, a 50-point button 10 from the edge
    let rest = Spot(trailing: true, y: 0.5).center(width: 400, top: 100, bottom: 700, size: 50, margin: 10)
    let high = Spot(trailing: false, y: 0).center(width: 400, top: 100, bottom: 700, size: 50, margin: 10)
    let low = Spot(trailing: false, y: 1).center(width: 400, top: 100, bottom: 700, size: 50, margin: 10)
    check("it rests against its edge, wholly inside the band",
          rest.x == 365 && rest.y == 400 && high.x == 35 && high.y == 125 && low.y == 675, "\(rest) \(high) \(low)")
    let landed = Spot.dropped(x: 120, y: 125, width: 400, top: 100, bottom: 700, size: 50)
    let landedLow = Spot.dropped(x: 300, y: 900, width: 400, top: 100, bottom: 700, size: 50)
    check("let go, it goes to the nearer edge and the height it was left at, held inside the band",
          landed == Spot(trailing: false, y: 0) && landedLow == Spot(trailing: true, y: 1), "\(landed) \(landedLow)")
    // ---- whose dot it is
    let mixed = [BMNotice(id: "quest-log:1", app: "quest-log", text: "Something new"), BMNotice(id: "k:1", app: "kindred", text: "A question")]
    check("Quest Log's dots are told apart from the rest",
          BMSuite.dotTone(forApp: "quest-log") == .questLog && BMSuite.dotTone(forApp: "kindred") == .regular
          && BMSuite.dotTone(forApp: "bookmaster") == .regular && BMSuite.dotTone(forApp: "vivarium") == .regular
          && BMSuite.dotTone(forApp: "") == .regular)
    check("a count is Quest Log's only when nothing else waits",
          BMSuite.dotTone(forNotices: [mixed[0]]) == .questLog && BMSuite.dotTone(forNotices: mixed) == .regular
          && BMSuite.dotTone(forNotices: [mixed[1]]) == .regular && BMSuite.dotTone(forNotices: []) == .regular)
    check("a band with no room still places it", Spot.dropped(x: 10, y: 10, width: 400, top: 700, bottom: 100, size: 50).y == Spot.standardY)

    // ---- the shared room
    let reactions = BMChat.reactions(["❤️": ["u1", "u2"], "👍": ["u2"], "🔥": [], "🍕": ["u1"]], mine: "u2")
    check("the five reactions come in Quest Log's order, only the ones given, then any other by name",
          reactions.map(\.emoji) == ["❤️", "👍", "🍕"]
              && reactions.first?.count == 2 && reactions.first?.mine == true
              && reactions[1].mine == true && reactions[2].mine == false
              && BMChat.reactions(nil, mine: "u2").isEmpty
              && BMChat.reactions(["🔥": []], mine: "u2").isEmpty)
    let loved = BMChat.toggled(["❤️": ["u1", "u2"]], emoji: "❤️", user: "u2", on: false)
    let again = BMChat.toggled(loved, emoji: "❤️", user: "u2", on: true)
    let none = BMChat.toggled(["👍": ["u2"]], emoji: "👍", user: "u2", on: false)
    check("a reaction is taken back and given again, and an empty one leaves no chip",
          loved == ["❤️": ["u1"]] && again == ["❤️": ["u1", "u2"]] && none.isEmpty)

    func msg(_ id: Int, _ who: String, _ at: Double) -> BMChatMessage {
        BMChatMessage(id: id, userId: who, name: who, body: "m\(id)", app: "vivarium", at: at)
    }
    let held = [msg(1, "sam", 1), msg(2, "sam", 2), msg(3, "debug", 3)]
    let page = [msg(3, "debug", 3), msg(4, "sam", 4)]
    check("the newest page folds into what is held, keeps older history, and an empty page empties the room",
          BMChat.replaceNewest(held, page: page).map(\.id) == [1, 2, 3, 4]
              && BMChat.replaceNewest(held, page: []).isEmpty
              && BMChat.replaceNewest(Array(1...10).map { msg($0, "sam", Double($0)) },
                                      page: Array(20...22).map { msg($0, "sam", Double($0)) },
                                      pageSize: 3).map(\.id) == [20, 21, 22])
    check("earlier messages go in front, each once and in order",
          BMChat.prependOlder([msg(3, "sam", 3), msg(4, "debug", 4)],
                             older: [msg(1, "sam", 1), msg(2, "debug", 2), msg(3, "sam", 3)]).map(\.id)
              == [1, 2, 3, 4])
    check("a sent message goes where it belongs, and one already there is left as it was",
          BMChat.adding(msg(5, "debug", 5), to: held).map(\.id) == [1, 2, 3, 5]
              && BMChat.adding(msg(2, "sam", 2), to: held) == held)
    check("a message is cut to 2,000 UTF-16 units without splitting a character",
          BMChat.capped("abcd", max: 3) == "abc" && BMChat.capped("a😀b", max: 3) == "a😀"
              && BMChat.capped("a😀b", max: 2) == "a" && BMChat.capped("abc", max: 0) == "")

    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC")!
    let noon = utc.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 12))!
    let ms = { (date: Date) in date.timeIntervalSince1970 * 1000 }
    let thread = [
        msg(1, "sam", ms(noon)),
        msg(2, "sam", ms(noon.addingTimeInterval(60))),
        msg(3, "debug", ms(noon.addingTimeInterval(2 * 3600))),
        msg(4, "sam", ms(noon.addingTimeInterval(24 * 3600))),
    ]
    let laid = BMChat.rows(thread, calendar: utc)
    check("a burst of one speaker opens once and closes once, a new speaker opens its own",
          laid.map(\.head) == [true, false, true, true] && laid.map(\.tail) == [false, true, true, true])
    check("a day begins and a long pause are stamped, a minute apart is not",
          laid.map(\.newDay) == [true, false, false, true]
              && laid.map(\.stamp) == [true, false, true, true])
    check("the day label says Today and Yesterday, and a clock time is said",
          BMChat.dayLabel(noon, now: noon, calendar: utc, locale: Locale(identifier: "en_US")) == "Today"
              && BMChat.dayLabel(noon, now: noon.addingTimeInterval(24 * 3600), calendar: utc,
                                 locale: Locale(identifier: "en_US")) == "Yesterday"
              && !BMChat.clock(noon, calendar: utc, locale: Locale(identifier: "en_US")).isEmpty)

    // ---- Quest Log's locked room
    let giverRow = BMQuestLogChat.openedReaction(id: "m1", role: "giver",
                                                  plaintext: "[\"❤️\",\"👍\",\"🍕\",\"❤️\"]")
    let adventurerRow = BMQuestLogChat.openedReaction(id: "m1", role: "adventurer", plaintext: "[\"👍\"]")
    check("a reaction row keeps only the five the room offers, once",
          giverRow?.emojis == ["❤️", "👍"] && adventurerRow?.emojis == ["👍"]
              && BMQuestLogChat.openedReaction(id: "m1", role: "giver", plaintext: "not json") == nil
              && BMQuestLogChat.openedReaction(id: "m1", role: "giver", plaintext: nil) == nil)
    let openedRows = [giverRow, adventurerRow].compactMap { $0 }
    let reactionRoom = BMQuestLogChat.reactionMap(openedRows)
    check("two roles' reactions become one map, each role once for each emoji",
          reactionRoom["m1"]?["❤️"] == ["giver"] && reactionRoom["m1"]?["👍"] == ["giver", "adventurer"]
              && BMQuestLogChat.myEmojis(reactionRoom, messageID: "m1", role: "giver") == ["❤️", "👍"]
              && BMQuestLogChat.myEmojis(reactionRoom, messageID: "m1", role: "adventurer") == ["👍"]
              && BMQuestLogChat.toggledEmojis(reactionRoom, messageID: "m1", emoji: "👍",
                                              role: "adventurer").isEmpty
              && BMQuestLogChat.toggledEmojis(reactionRoom, messageID: "m1", emoji: "🔥",
                                              role: "adventurer") == ["👍", "🔥"])
    let clearedGiver = BMQuestLogChat.withEmojis(reactionRoom, messageID: "m1", role: "giver", emojis: [])
    let clearedAdventurer = BMQuestLogChat.withEmojis(reactionRoom, messageID: "m1", role: "adventurer", emojis: [])
    check("a role's reactions are replaced whole and the map it came from is left as it was",
          clearedGiver["m1"]?["❤️"] == nil && clearedGiver["m1"]?["👍"] == ["adventurer"]
              && reactionRoom["m1"]?["❤️"] == ["giver"]
              && clearedAdventurer["m1"]?["❤️"] == ["giver"] && clearedAdventurer["m1"]?["👍"] == ["giver"]
              && BMQuestLogChat.withEmojis(clearedGiver, messageID: "m1", role: "adventurer", emojis: []).isEmpty)

    let storedMessages = [
        BMQuestLogMessage(id: "m1", role: "giver", text: "hello", ts: 100),
        BMQuestLogMessage(id: "m2", role: "adventurer", text: "🔒", ts: 200, failed: true),
        BMQuestLogMessage(id: "m3", role: "giver", text: "again", ts: 300),
    ]
    let roomLines = BMQuestLogChat.lines(storedMessages, myRole: .giver, meName: "Ada", partnerName: "Sam",
                                          reactions: ["m1": ["❤️": ["adventurer"]]])
    check("the room's messages are mine or theirs, with reactions, and only mine to delete",
          roomLines.map(\.mine) == [true, false, true]
              && roomLines[0].name == "Ada" && roomLines[1].name == "Sam" && roomLines[1].failed
              && roomLines[0].reactions.count == 1 && roomLines[0].reactions.first?.mine == false
              && roomLines.map(\.canDelete) == [true, false, true])
    check("a message's words come out of Quest Log's wrapping, or as they are",
          BMQuestLogChat.unpacked("{\"text\":\"hello\"}") == "hello"
              && BMQuestLogChat.unpacked("hello") == "hello"
              && BMQuestLogChat.unpacked("{\"icon\":\"⚔️\"}") == "")

    let rowA = BMQuestLogReactionRow(id: "m1", role: "giver", ciphertext: "a", iv: "b", ts: 1)
    let rowB = BMQuestLogReactionRow(id: "m1", role: "giver", ciphertext: "a", iv: "b", ts: 2)
    check("a reaction row rewritten is told apart by its signature",
          BMQuestLogChat.reactionSignature([rowA]) != BMQuestLogChat.reactionSignature([rowB])
              && BMQuestLogChat.reactionSignature([rowA]) == BMQuestLogChat.reactionSignature([rowA]))

    check("Seen only when the other role has read up to my last message",
          BMQuestLogChat.seen(lastMineTs: 100, theirRead: 100)
              && BMQuestLogChat.seen(lastMineTs: 90, theirRead: 100)
              && !BMQuestLogChat.seen(lastMineTs: 110, theirRead: 100)
              && !BMQuestLogChat.seen(lastMineTs: 100, theirRead: 0))
    let beat = BMQuestBeat(typing: 10_000)
    check("typing lapses at Quest Log's own six-second window",
          BMQuestLogChat.typing(beat, now: 15_999) && !BMQuestLogChat.typing(beat, now: 16_000)
              && !BMQuestLogChat.typing(beat, now: 0) && !BMQuestLogChat.typing(nil, now: 10_001)
              && !BMQuestLogChat.typing(BMQuestBeat(typing: 0), now: 10_001))
    let newID = BMQuestLogChat.newMessageID()
    let otherID = BMQuestLogChat.newMessageID()
    check("a message id is Quest Log's own shape, and two never match",
          newID.range(of: "^[A-Za-z0-9_-]{6,40}$", options: .regularExpression) != nil
              && newID.hasPrefix("m") && newID != otherID)

    let entryData = Data("""
    [{"id":"m1","role":"giver","ciphertext":"abc","iv":"xyz","ts":100},{"oops":true},\
    {"id":"m2","role":"adventurer","ciphertext":"def","iv":"uvw","ts":200}]
    """.utf8)
    let readEntries = BMQuestLogChat.entries(from: entryData)
    check("a message the server stored is read, and one this build cannot read is left out",
          readEntries.map(\.id) == ["m1", "m2"] && readEntries.last?.ts == 200
              && BMQuestLogChat.entries(from: Data("not json".utf8)).isEmpty)
    let reactionData = Data("""
    [{"id":"m1","role":"giver","ciphertext":"abc","iv":"xyz","ts":100},{"bad":1}]
    """.utf8)
    check("a reaction row is read, and one this build cannot read is left out",
          BMQuestLogChat.reactions(from: reactionData).count == 1
              && BMQuestLogChat.reactions(from: Data("{}".utf8)).isEmpty)

    let beatData = Data("""
    {"now":5000,"giver":{"lastActive":1,"typing":4000,"lastRead":90,"currentTab":"chat"},"adventurer":{"lastActive":2}}
    """.utf8)
    if let beats = try? JSONDecoder().decode(BMQuestHeartbeat.self, from: beatData) {
        check("Quest Log's heartbeat is read, with each role's last read and typing",
              beats.now == 5000 && beats.beat(.giver)?.lastRead == 90
                  && beats.beat(.adventurer)?.lastRead == 0 && beats.beat(nil) == nil
                  && BMQuestLogChat.typing(beats.beat(.giver), now: beats.now)
                  && beats.beat(.giver)?.currentTab == "chat")
    } else { check("Quest Log's heartbeat decodes", false) }

    check("Quest Log's crypto matches Quest Log's own answers", BMQuestLogCrypto.selfTest())
}
