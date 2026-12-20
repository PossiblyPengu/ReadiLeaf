import Foundation

/// The app's one plant (`VineGeometry`): a stem measured by its length, thinning toward its tip, leaves that open as it
/// passes them and lean forward on alternating sides (or all up off an edge), tendrils that curl, seeds on ahead, one
/// leaf outline, and a cover's vine that keeps all of itself on the board.
func runVineGeometryChecks() {
    section("Vine: the plant's shapes")
    typealias P = VineGeometry.Point
    func near(_ a: Double, _ b: Double, _ tolerance: Double = 1e-6) -> Bool { abs(a - b) <= tolerance }

    // a straight stem, to measure against
    let straight = VineGeometry.Track(points: [P(0, 0), P(30, 0), P(100, 0)])
    check("a stem's length is the sum of its pieces", near(straight.total, 100))
    check("its ends are its first and last points",
          straight.point(at: 0) == P(0, 0) && straight.point(at: 1) == P(100, 0))
    check("a share is a share of the length", near(straight.point(at: 0.5).x, 50) && near(straight.point(at: 0.25).x, 25))
    check("a share past either end is held to it", straight.point(at: 2) == P(100, 0) && straight.point(at: -1) == P(0, 0))
    check("a share that is not a number is the root", straight.point(at: .nan) == P(0, 0))
    check("a point repeated is one point", VineGeometry.Track(points: [P(0, 0), P(0, 0), P(10, 0)]).points.count == 2)
    check("no points at all is a stem of no length", VineGeometry.Track(points: []).total == 0)
    let grown = straight.grown(to: 0.42)
    check("a stem grown to a share ends exactly there", grown.last == straight.point(at: 0.42) && grown.first == P(0, 0))

    // the cover's vine: creeping along the bottom edge, even by length round its bends
    let w = 120.0, h = 180.0, foot = h - 4, rise = 3.6
    let cover = VineGeometry.coverTrack(width: w, foot: foot, rise: rise)
    let marks = (0 ... 10).map { cover.point(at: Double($0) / 10) }
    let steps = zip(marks, marks.dropFirst()).map { $0.distance(to: $1) }
    let even = (steps.max() ?? 0) / max(steps.min() ?? 1, 1e-9)
    check("places along a cover's vine are evenly spaced by length, bends and all", even < 1.08, "\(even)")
    check("the vine keeps to the foot: never below it, never lifted more than its rise",
          cover.points.allSatisfy { $0.y <= foot + 0.01 && $0.y >= foot - rise - 0.01 && $0.x >= 0 && $0.x <= w },
          "\(cover.points.map(\.y).min()!)…\(cover.points.map(\.y).max()!)")
    check("it runs from the hinge, just past the spine, toward the fore-edge",
          cover.points.first!.x > w * 0.06 && cover.points.first!.x < w * 0.1 && cover.points.last!.x > w * 0.9)

    // the stem: thick at its root, thin at its tip
    let outline = VineGeometry.stemOutline(cover, to: 0.6, base: 3, tip: 1)
    let line = cover.grown(to: 0.6)
    check("the outline goes down one side and back up the other", outline.count == line.count * 2)
    check("the root is as wide as asked", near(outline.first!.distance(to: outline.last!), 3, 0.05))
    let tipLeft = outline[line.count - 1], tipRight = outline[line.count]
    check("and the tip as narrow", near(tipLeft.distance(to: tipRight), 1, 0.05))
    check("a stem not yet grown has no outline", VineGeometry.stemOutline(cover, to: 0, base: 3, tip: 1).isEmpty)

    // leaves
    let nodes = [0.1, 0.3, 0.5, 0.7, 0.9]
    check("no leaf before the stem reaches its node", VineGeometry.leaves(on: cover, nodes: nodes, progress: 0.05).isEmpty)
    let some = VineGeometry.leaves(on: cover, nodes: nodes, progress: 0.62)
    check("a leaf at each node the stem has passed", some.map(\.at) == [0.1, 0.3, 0.5])
    check("on alternating sides, the first up", some.map(\.side) == [1, -1, 1])
    check("the ones just behind the tip are young and small", some.last!.size < some.first!.size, "\(some.map(\.size))")
    let full = VineGeometry.leaves(on: straight, nodes: [0.1], progress: 0.9)
    check("one well behind the tip is full grown", near(full[0].size, 1))
    let justOpened = VineGeometry.leaves(on: straight, nodes: [0.5], progress: 0.5)
    check("a leaf just opened is a bud of a leaf, not nothing", justOpened.count == 1 && justOpened[0].size > 0.3)
    let pair = VineGeometry.leaves(on: straight, nodes: [0.1, 0.2], progress: 1, lowerScale: 0.8)
    check("a leaf on the lower side is the smaller", near(pair[1].size, 0.8))
    check("an upper leaf points up and forward on a stem running right",
          sin(pair[0].angle) < 0 && cos(pair[0].angle) > 0, "\(pair[0].angle)")
    check("a lower one down and forward", sin(pair[1].angle) > 0 && cos(pair[1].angle) > 0, "\(pair[1].angle)")
    check("a leaf sits on the stem", pair[0].point == straight.point(at: 0.1))
    check("progress that is not a number grows no leaves", VineGeometry.leaves(on: cover, nodes: nodes, progress: .nan).isEmpty)
    let firstDown = VineGeometry.leaves(on: straight, nodes: [0.1, 0.2], progress: 1, firstSide: -1)
    check("a shoot can start its leaves on the other side", firstDown.map(\.side) == [-1, 1])

    // leaves along an edge: all up off it
    let edgeNodes = [0.1, 0.3, 0.5, 0.7]
    let edgeLeaves = VineGeometry.edgeLeaves(on: straight, nodes: edgeNodes, progress: 1)
    check("a vine along an edge wears every leaf on the side away from it", edgeLeaves.allSatisfy { $0.side == 1 })
    check("each points up off the edge", edgeLeaves.allSatisfy { sin($0.angle) < -0.3 }, "\(edgeLeaves.map(\.angle))")
    check("turned alternately forward and up", cos(edgeLeaves[0].angle) > cos(edgeLeaves[1].angle) + 0.3
          && cos(edgeLeaves[2].angle) > cos(edgeLeaves[1].angle) + 0.3, "\(edgeLeaves.map(\.angle))")
    check("the upright ones the smaller", edgeLeaves[1].size < edgeLeaves[0].size)
    check("and they open and age as any leaf does",
          VineGeometry.edgeLeaves(on: straight, nodes: edgeNodes, progress: 0.32).map(\.at) == [0.1, 0.3]
          && VineGeometry.edgeLeaves(on: straight, nodes: [0.5], progress: 0.5)[0].size > 0.3)

    // the whole cover plant stays on the board, at every size the app draws a cover and every stage of growth
    func leafPoints(at point: P, angle: Double, length: Double) -> [P] {
        let o = VineGeometry.leafOutline(length: length)
        let local = (0 ... 24).flatMap { i -> [P] in
            let t = Double(i) / 24
            return [o.upper.point(t), o.lower.point(t)]
        } + [P(0, 0)]
        return local.map { q in P(point.x + q.x * cos(angle) - q.y * sin(angle), point.y + q.x * sin(angle) + q.y * cos(angle)) }
    }
    var spills: [String] = []
    var tallest = 0.0
    for coverWidth in [44.0, 56, 72, 96, 112, 140, 180] {
        let plan = VineGeometry.CoverLayout(width: coverWidth, height: coverWidth * 1.5)
        let bottom = plan.height, edgeHalf = plan.edge / 2
        func onBoard(_ q: P, pad: Double) -> Bool {
            q.x >= coverWidth * 0.06 - 0.5 && q.x <= coverWidth + 0.01 && q.y <= bottom - pad
        }
        for progress in [0.03, 0.2, 0.37, 0.5, 0.74, 0.9, 1.0] {
            var drawn: [P] = []
            for (leaf, length) in plan.leaves(progress: progress) {
                let pts = leafPoints(at: leaf.point, angle: leaf.angle, length: length)
                if !pts.allSatisfy({ onBoard($0, pad: max(0.9, length * 0.11) / 2) }) {
                    spills.append("leaf w\(Int(coverWidth)) p\(progress) at \(leaf.at)")
                }
                drawn += pts
            }
            let stem = VineGeometry.stemOutline(plan.track, to: progress, base: plan.stemBase, tip: plan.stemTip)
            if !stem.allSatisfy({ onBoard($0, pad: edgeHalf) }) { spills.append("stem w\(Int(coverWidth)) p\(progress)") }
            drawn += stem
            let tip = plan.tip(progress: progress), a = atan2(tip.heading.y, tip.heading.x)
            for (turn, share) in [(-0.42, 1.0), (0.30, 0.8)] {
                let pts = leafPoints(at: tip.point, angle: a + turn, length: plan.shootLength * share)
                if !pts.allSatisfy({ onBoard($0, pad: 0.3) }) { spills.append("shoot w\(Int(coverWidth)) p\(progress)") }
                drawn += pts
            }
            for at in plan.tendrils where progress >= at + 0.05 {
                let curl = plan.tendril(at: at)
                if !curl.allSatisfy({ onBoard($0, pad: 1) }) { spills.append("tendril w\(Int(coverWidth)) p\(progress)") }
                drawn += curl
            }
            tallest = max(tallest, (bottom - (drawn.map(\.y).min() ?? bottom)) / bottom)
        }
        let bloom = plan.bloom
        if bloom.centre.y + bloom.size * 0.5 > bottom || bloom.centre.x + bloom.size * 0.5 > coverWidth {
            spills.append("bloom w\(Int(coverWidth))")
        }
        if !VineGeometry.trail(on: plan.track, from: 0.2, spacing: 4).allSatisfy({ onBoard($0, pad: 1) }) {
            spills.append("seeds w\(Int(coverWidth))")
        }
    }
    check("every part of a cover's vine stays on the front board, clear of its bottom edge", spills.isEmpty,
          spills.prefix(6).joined(separator: ", "))
    check("and keeps low: the whole plant in the cover's last sixth, leaving the title and art alone",
          tallest < 1.0 / 6, "\(tallest)")
    let thumb = VineGeometry.CoverLayout(width: 56, height: 84), tile = VineGeometry.CoverLayout(width: 112, height: 168)
    check("a thumbnail's vine has fewer leaves and one tendril",
          thumb.narrow && thumb.nodes.count < tile.nodes.count && thumb.tendrils.count == 1)
    check("leaves differ a little in size and angle", Set(tile.leaves(progress: 1).map { ($0.length * 100).rounded() }).count > 3)

    // tendrils curl
    let curl = VineGeometry.tendril(from: P(0, 0), direction: P(1, 0), curlSide: 1, length: 20, turns: 1.2, samples: 60)
    let run = zip(curl, curl.dropFirst()).map { $0.distance(to: $1) }.reduce(0, +)
    check("a tendril is as long as asked", near(run, 20, 0.01), "\(run)")
    check("it starts where it is put", curl.first == P(0, 0))
    check("and curls back on itself rather than running off",
          curl.last!.distance(to: P(0, 0)) < 20 * 0.75, "\(curl.last!.distance(to: P(0, 0)))")
    check("clockwise on screen: it bends down from a rightward start", curl[curl.count / 3].y > 0)
    let other = VineGeometry.tendril(from: P(0, 0), direction: P(1, 0), curlSide: -1, length: 20, turns: 1.2, samples: 60)
    check("the other way bends up", other[other.count / 3].y < 0)

    // seeds on ahead
    let seeds = VineGeometry.trail(on: straight, from: 0.4, spacing: 5)
    check("seeds run from the tip to the end", seeds.first!.x > 40 && seeds.last!.x <= 100)
    check("evenly", zip(seeds, seeds.dropFirst()).allSatisfy { near($0.distance(to: $1), 5, 1e-6) })
    check("none once the stem is at its end", VineGeometry.trail(on: straight, from: 1, spacing: 5).isEmpty)
    check("none for a spacing too small to see", VineGeometry.trail(on: straight, from: 0, spacing: 0.1).isEmpty)

    // the bar's vine
    let bar = VineGeometry.barTrack(width: 300, midY: 10, inset: 3, amplitude: 0.9, wavelength: 62)
    check("a bar's vine keeps its inset at both ends", near(bar.points.first!.x, 3) && near(bar.points.last!.x, 297))
    check("and its wave within the amplitude", bar.points.allSatisfy { abs($0.y - 10) <= 0.9 + 1e-9 })
    check("a bar too narrow for its insets still has a stem", VineGeometry.barTrack(width: 2, midY: 10, inset: 3,
                                                                                    amplitude: 1, wavelength: 60).total > 0)

    // the leaf
    let leaf = VineGeometry.leafOutline(length: 10)
    check("a leaf's blade starts after its stalk", leaf.blade.x > 0 && leaf.blade.x < 2.5)
    check("and ends in its point, the leaf's length away", near(leaf.tip.distance(to: P(0, 0)), 10, 0.2))
    let halves = VineGeometry.leafHalfWidths(length: 10)
    check("its upper half a little fuller than its lower", halves.upper > halves.lower, "\(halves)")
    check("a leaf, not a needle or a disc", halves.upper + halves.lower > 3.5 && halves.upper + halves.lower < 7, "\(halves)")
    check("veins in pairs from the midrib", leaf.veins.count == 6)
    check("each vein reaches forward", leaf.veins.allSatisfy { $0.to.x > $0.from.x })
    check("a leaf of no length is a point", VineGeometry.leafOutline(length: 0).tip == P(0, 0))
}
