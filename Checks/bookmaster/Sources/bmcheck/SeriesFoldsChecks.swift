import Foundation

/// The series folded away on the Library page (`SeriesFolds`): one fold per series however it is spelled, a string
/// that is the same for the same set, and Collapse All / Expand All over just the series on show.
func runSeriesFoldsChecks() {
    section("Series folds")

    check("nothing is folded to begin with", SeriesFolds.keys("").isEmpty && !SeriesFolds.isFolded("Dune", in: ""))

    let one = SeriesFolds.toggled("Dune", in: "")
    check("a tap folds a series", SeriesFolds.isFolded("Dune", in: one), one)
    check("and another opens it again", SeriesFolds.toggled("Dune", in: one).isEmpty)
    check("however the series is spelled",
          SeriesFolds.isFolded("dune ", in: one) && SeriesFolds.isFolded("The Dune", in: one)
              && SeriesFolds.isFolded("DUNE", in: one))
    check("another series is not folded by it", !SeriesFolds.isFolded("Kingkiller Chronicle", in: one))
    check("folded by one spelling, opened by another", SeriesFolds.toggled("the dune", in: one).isEmpty)

    let two = SeriesFolds.toggled("The Kingkiller Chronicle", in: one)
    check("two series are two folds",
          SeriesFolds.isFolded("Dune", in: two) && SeriesFolds.isFolded("Kingkiller Chronicle", in: two))
    check("opening one leaves the other",
          !SeriesFolds.isFolded("Dune", in: SeriesFolds.toggled("Dune", in: two))
              && SeriesFolds.isFolded("Kingkiller Chronicle", in: SeriesFolds.toggled("Dune", in: two)))

    // the stored string is the same for the same set, whatever order they were folded in
    let ab = SeriesFolds.toggled("Beta", in: SeriesFolds.toggled("Alpha", in: ""))
    let ba = SeriesFolds.toggled("Alpha", in: SeriesFolds.toggled("Beta", in: ""))
    check("the same folds are the same string", ab == ba && !ab.isEmpty, "\(ab) vs \(ba)")
    check("and read back as they were put", SeriesFolds.keys(ab) == ["alpha", "beta"], "\(SeriesFolds.keys(ab))")
    check("a series with a line break in its name is one key", !SeriesFolds.raw(SeriesFolds.keys(
        SeriesFolds.toggled("Two\nLines", in: ""))).contains("Two\nLines"))
    check("and folds again by that name", SeriesFolds.isFolded("Two\nLines", in: SeriesFolds.toggled("Two\nLines", in: "")))

    check("a nameless series is never folded", SeriesFolds.toggled("  ", in: "") .isEmpty && !SeriesFolds.isFolded("", in: "x"))
    check("a stray blank line in the stored string is no fold", SeriesFolds.keys("\n\ndune\n\n") == ["dune"])

    // Collapse All / Expand All: the series on show, the others untouched
    let onShow = ["Dune", "The Kingkiller Chronicle", "Discworld"]
    let hidden = SeriesFolds.toggled("Elsewhere", in: "")
    let all = SeriesFolds.setting(onShow, folded: true, in: hidden)
    check("collapse all folds each one on show", onShow.allSatisfy { SeriesFolds.isFolded($0, in: all) })
    check("and keeps what was folded off the page", SeriesFolds.isFolded("Elsewhere", in: all))
    check("the page then reads as all folded", SeriesFolds.allFolded(onShow, in: all))
    check("with one open it does not", !SeriesFolds.allFolded(onShow, in: SeriesFolds.toggled("Dune", in: all)))
    let opened = SeriesFolds.setting(onShow, folded: false, in: all)
    check("expand all opens each one on show", onShow.allSatisfy { !SeriesFolds.isFolded($0, in: opened) })
    check("and still keeps what was folded off the page", SeriesFolds.isFolded("Elsewhere", in: opened))
    check("an empty page is never all folded", !SeriesFolds.allFolded([], in: all))
    check("folding the folded changes nothing", SeriesFolds.setting(onShow, folded: true, in: all) == all)
}
