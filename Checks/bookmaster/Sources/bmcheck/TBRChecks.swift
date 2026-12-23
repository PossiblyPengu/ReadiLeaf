import Foundation

/// The TBR Randomizer's pick (`BMTBR` in `BookMasterShelf.swift`): the Want to Read pile it spins through, and
/// the last step that never lands on the book already showing when there is another to choose.
func runTBRChecks() {
    section("TBR Randomizer")

    func row(_ id: String, _ status: String) -> BMShelfRow {
        BMShelfRow(userBookId: id, bookId: "b-" + id, title: "T " + id, author: "A", status: status)
    }

    let rows = [
        row("ub-read", "read"),
        row("ub-tbr-1", "want_to_read"),
        row("ub-reading", "reading"),
        row("ub-tbr-2", "want_to_read"),
        row("ub-dnf", "dnf"),
        row("ub-tbr-3", "want_to_read"),
    ]
    let pile = BMTBR.pile(rows)
    check("the pile is the Want to Read rows, in the shelf's own order, and nothing else",
          pile.map(\.userBookId) == ["ub-tbr-1", "ub-tbr-2", "ub-tbr-3"], "\(pile.map(\.userBookId))")
    check("a shelf with nothing on Want to Read has an empty pile",
          BMTBR.pile(rows.filter { $0.status != "want_to_read" }).isEmpty)
    check("a spin is ten steps, a tenth of a second apart",
          BMTBR.steps == 10 && BMTBR.stepMilliseconds == 100)

    check("any step draws from the whole pile",
          BMTBR.pool(pile, previous: "ub-tbr-2", final: false).map(\.userBookId) == pile.map(\.userBookId))
    let last = BMTBR.pool(pile, previous: "ub-tbr-2", final: true)
    check("the last step leaves out the book already showing",
          last.map(\.userBookId) == ["ub-tbr-1", "ub-tbr-3"], "\(last.map(\.userBookId))")
    check("with no book showing yet, the last step draws from the whole pile",
          BMTBR.pool(pile, previous: nil, final: true).count == pile.count)
    let one = Array(pile.prefix(1))
    check("with one Want to Read book, the last step still lands on it",
          BMTBR.pool(one, previous: "ub-tbr-1", final: true).map(\.userBookId) == ["ub-tbr-1"])
    check("the last step always leaves something to choose, never an empty pool",
          BMTBR.pool(pile, previous: "ub-tbr-1", final: true).count == pile.count - 1)
    check("a book already showing that is not on the pile leaves it all",
          BMTBR.pool(pile, previous: "ub-read", final: true).count == pile.count)

    struct Seeded: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return state
        }
    }
    var generator = Seeded(state: 42)
    var landed = 0
    var seen: Set<String> = []
    for _ in 0..<200 {
        if let pick = BMTBR.pick(pile, previous: nil, final: false, using: &generator) {
            landed += 1
            seen.insert(pick.userBookId)
        }
    }
    check("every step lands on a book on the pile",
          landed == 200 && seen.isSubset(of: Set(pile.map(\.userBookId))), "\(seen)")
    var repeats = 0
    for _ in 0..<200 {
        if let pick = BMTBR.pick(pile, previous: "ub-tbr-2", final: true, using: &generator),
           pick.userBookId == "ub-tbr-2" {
            repeats += 1
        }
    }
    check("the last step never lands on the book already showing when there is another to choose", repeats == 0)
    var solo = 0
    for _ in 0..<20 {
        if BMTBR.pick(one, previous: "ub-tbr-1", final: true, using: &generator)?.userBookId == "ub-tbr-1" {
            solo += 1
        }
    }
    check("with one book on the pile, every step lands on that one, the last step too", solo == 20)
    check("an empty pile picks nothing",
          BMTBR.pick([], previous: nil, final: false, using: &generator) == nil
              && BMTBR.pick([], previous: "x", final: true, using: &generator) == nil)
}
