import Foundation

/// The app's one plant (`VineGeometry`): a stem measured by its length, thinning toward its tip, leaves that open as it
/// passes them and lean forward on alternating sides (or up and over an edge), tendrils that curl, seeds on ahead, one
/// leaf outline, and a cover's vine along the book's foot, its arms wrapped round it, that keeps to it.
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

    // the cover's vine: along the book's bottom edge, even by length round its bends
    let w = 120.0, h = 180.0, rise = 3.2, dip = 1.0
    let cover = VineGeometry.coverTrack(width: w, edge: h, rise: rise, dip: dip)
    let marks = (0 ... 10).map { cover.point(at: Double($0) / 10) }
    let steps = zip(marks, marks.dropFirst()).map { $0.distance(to: $1) }
    let even = (steps.max() ?? 0) / max(steps.min() ?? 1, 1e-9)
    check("places along a cover's vine are evenly spaced by length, bends and all", even < 1.08, "\(even)")
    let ys = cover.points.map(\.y)
    check("the vine keeps to the edge: up onto the board no more than its rise, over the edge no more than its dip",
          ys.allSatisfy { $0 >= h - rise - 0.01 && $0 <= h + dip + 0.01 }, "\(ys.min()!)…\(ys.max()!)")
    check("and wanders, as a creeper does along a ledge: up onto the board and back down to the edge",
          ys.min()! < h - rise * 0.5 && ys.max()! > h - rise * 0.1, "\(ys.min()!)…\(ys.max()!)")
    check("it grows from the spine itself toward the fore-edge",
          cover.points.first!.x < w * 0.01 && cover.points.last!.x > w * 0.9 && cover.points.allSatisfy { $0.x <= w })

    // the stem: thick at its root, thin at its tip
    let outline = VineGeometry.stemOutline(cover, to: 0.6, base: 3, tip: 1)
    let line = cover.grown(to: 0.6)
    check("the outline goes down one side and back up the other", outline.count == line.count * 2)
    check("the root is as wide as asked", near(outline.first!.distance(to: outline.last!), 3, 0.05))
    let tipLeft = outline[line.count - 1], tipRight = outline[line.count]
    check("and the tip as narrow", near(tipLeft.distance(to: tipRight), 1, 0.05))
    check("a stem not yet grown has no outline", VineGeometry.stemOutline(cover, to: 0, base: 3, tip: 1).isEmpty)
    // a round stem, lit: bands across it
    let lit = VineGeometry.stemBand(straight, to: 1, base: 4, tip: 2, from: 0.1, to: 0.4)
    let litLine = straight.grown(to: 1)
    check("a band runs the stem's length, one edge out and the other back", lit.count == litLine.count * 2)
    check("the lit band is on the stem's upper side, inside it", lit.allSatisfy { $0.y < 0 && $0.y >= -2 - 1e-9 },
          "\(lit.map(\.y))")
    check("as wide as its share of the stem at the root, and narrowing with it toward the tip",
          near(lit.first!.distance(to: lit.last!), 4 * 0.3, 1e-6)
          && near(lit[litLine.count - 1].distance(to: lit[litLine.count]), 2 * 0.3, 1e-6))
    let shaded = VineGeometry.stemBand(straight, to: 1, base: 4, tip: 2, from: -0.5, to: 0)
    check("the shaded band on its lower side", shaded.allSatisfy { $0.y >= -1e-9 && $0.y <= 2 + 1e-9 })
    check("the whole width is the outline",
          VineGeometry.stemBand(cover, to: 0.6, base: 3, tip: 1, from: -0.5, to: 0.5) == outline)
    // a stem drawn in parts: an arm in front of the book and behind it
    let piece = VineGeometry.stemBand(straight, to: 1, base: 4, tip: 2, from: -0.5, to: 0.5, part: (0.25, 0.75))
    check("a part of a stem runs from where it is asked to where it is asked",
          near(piece.first!.x, 25) && near(piece.last!.x, 25) && near(piece[piece.count / 2 - 1].x, 75))
    check("as wide there as the whole stem is", near(piece.first!.distance(to: piece.last!), 4 - 2 * pow(0.25, 0.85), 1e-6))
    check("a part past where the stem has grown to stops there",
          near(VineGeometry.stemBand(straight, to: 0.6, base: 4, tip: 2, from: -0.5, to: 0.5, part: (0.5, 0.9))
              .map(\.x).max()!, 60))
    check("and one wholly past it is nothing",
          VineGeometry.stemBand(straight, to: 0.4, base: 4, tip: 2, from: -0.5, to: 0.5, part: (0.5, 0.9)).isEmpty)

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

    // leaves along an edge: up over the board and trailing over the edge by turns
    let edgeNodes = [0.1, 0.3, 0.5, 0.7]
    let edgeLeaves = VineGeometry.edgeLeaves(on: straight, nodes: edgeNodes, progress: 1)
    check("a vine along an edge wears its leaves up and trailing by turns", edgeLeaves.map(\.side) == [1, -1, 1, -1])
    check("the ones that reach up point up off the edge, the trailing ones down over it",
          edgeLeaves.allSatisfy { $0.side > 0 ? sin($0.angle) < -0.3 : sin($0.angle) > 0.05 }, "\(edgeLeaves.map(\.angle))")
    check("the ones that reach up lean forward, then stand up", cos(edgeLeaves[0].angle) > cos(edgeLeaves[2].angle) + 0.3,
          "\(edgeLeaves.map(\.angle))")
    check("a trailing leaf lies near the stem and is the smaller, so it droops without hanging far",
          cos(edgeLeaves[1].angle) > 0.9 && edgeLeaves[1].size < edgeLeaves[0].size * 0.7)
    check("and they open and age as any leaf does",
          VineGeometry.edgeLeaves(on: straight, nodes: edgeNodes, progress: 0.32).map(\.at) == [0.1, 0.3]
          && VineGeometry.edgeLeaves(on: straight, nodes: [0.5], progress: 0.5)[0].size > 0.3)

    // a library book is a solid: its board square to the eye, its fore-edge and foot behind it, in its own proportions
    let blocks = [40.0, 60, 112, 140, 220].map { BookBlock(width: $0, height: $0 * 1.5) }
    check("a book's depth shows to the right and below — its fore-edge and its foot — in the book's own proportions",
          blocks.allSatisfy { $0.depth.x > 0 && $0.depth.y > $0.depth.x }
          && abs(blocks[2].depth.x / 112 - blocks[3].depth.x / 140) < 1e-9
          && abs(blocks[2].depth.y / 112 - blocks[3].depth.y / 140) < 1e-9)
    check("its faces meet the board along its trailing and bottom edges, and each other at the back corner",
          blocks.allSatisfy { b in
              b.foreEdge[0] == P(b.width, 0) && b.foreEdge[3] == P(b.width, b.height)
                  && b.foot[0] == P(0, b.height) && b.foot[1] == P(b.width, b.height) && b.foreEdge[2] == b.foot[2]
          })
    check("its outline holds the board and both faces, and nothing past them",
          blocks.allSatisfy { b in
              let d = b.depth, w = b.width, h = b.height
              return [P(w / 2, h / 2), P(w / 2 + d.x / 2, h + d.y / 2), P(w + d.x / 2, h / 2 + d.y / 2)].allSatisfy(b.covers)
                  && ![P(w / 2, h + d.y + 0.5), P(w + d.x + 0.5, h / 2), P(-0.5, h / 2), P(d.x * 0.3, h + d.y * 0.9),
                       P(w + d.x * 0.7, d.y * 0.3)].contains(where: b.covers)
          })
    check("the faces turned from the light are in its shade, never black; the board is as its art is drawn",
          abs(BookBlock.light(.front) - 1) < 1e-9 && (0.4 ... 0.8).contains(BookBlock.light(.foreEdge))
          && (0.4 ... 0.85).contains(BookBlock.light(.foot)), "\(BookBlock.light(.foreEdge)) \(BookBlock.light(.foot))")
    check("it throws its shadow down and to the right, away from the light, and never into the next book",
          blocks.allSatisfy { b in
              let s = b.shadow
              return s.offset.x > 0 && s.offset.y > 0 && s.offset.length <= 6 + 1e-9 && (2 ... 7).contains(s.blur)
          })
    check("its boards show as edges at any size, never the whole of its thickness",
          blocks.allSatisfy { $0.boardShare * $0.depth.length >= 0.55 - 1e-9 && $0.boardShare <= 0.3 })
    check("at the spine's foot the case turns round the end of the pages: the spine's roll on the front runs straight on down into it, and it turns along the foot's back edge to where the back board's edge begins",
          blocks.allSatisfy { b in
              let outside = b.spineFoot(.outside), inside = b.spineFoot(.inside), pages = b.spineFoot(.pages)
              let first = outside[1] - outside[0], last = outside[outside.count - 1] - outside[outside.count - 2]
              let ends = outside.first!.distance(to: P(0, b.height)) < 1e-9
                  && outside.last!.distance(to: b.onFoot(along: b.spineRoll, back: 1)) < 1e-9
                  && abs(first.x) < first.y * 0.2 && abs(last.y) < last.x * 0.2
              // layer within layer: at every turn the case's outside, its inside, then the pages, toward the fore-edge,
              // along the foot (a point's place on the foot, not where it lands on the screen)
              func along(_ p: P) -> Double { p.x - (p.y - b.height) / b.depth.y * b.depth.x }
              let nested = zip(zip(outside, inside), pages).dropFirst().dropLast().allSatisfy { pair, page in
                  along(pair.0) < along(pair.1) && along(pair.1) < along(page)
              }
              return ends && nested && b.caseThickness >= 0.6 && b.hollow >= 0.35
          })
    check("and the page block's end is rounded within it: from near the spine at the front board round to the back board",
          blocks.allSatisfy { b in
              let bs = b.boardShare, ends = [bs, 0.3, 0.5, 0.7, 1 - bs].map(b.pagesEnd(back:))
              let pages = b.spineFoot(.pages), mid = pages[pages.count / 2]
              let chord = pages.last! - pages.first!, toMid = mid - pages.first!
              return ends[0] < ends[4] && ends[0] < b.spineRoll * 0.6
                  && abs(ends[4] - (b.spineRoll + bs * b.depth.x)) < 1e-9
                  // bulging toward the spine's corner, not cut straight across
                  && chord.x * toMid.y - chord.y * toMid.x > 0
                  && abs(b.onFoot(along: b.pagesEnd(back: 0.5), back: 0.5).y - (b.height + b.depth.y * 0.5)) < 1e-9
          })
    check("the foot, rounded at the spine, is all on the book and the book's outline still holds it",
          blocks.allSatisfy { b in b.foot.allSatisfy(b.covers) && b.outline.first! == P(0, 0) })
    check("a point on a face is where it says",
          blocks[2].onFoot(along: 0, back: 1) == P(blocks[2].depth.x, 168 + blocks[2].depth.y)
          && blocks[2].onForeEdge(down: 0, back: 1) == blocks[2].foreEdge[1])

    // the whole cover plant keeps to the book's foot, at every size the app draws a cover and every stage of growth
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
        // over the cover, or past its foot by no more than the overhang it is drawn with (the stroke round it included)
        func onBoard(_ q: P, pad: Double) -> Bool {
            q.x >= -0.5 && q.x <= coverWidth + 0.01 && q.y <= bottom + plan.overhang - pad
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
            for (arm, grown) in plan.arms(progress: progress) {
                let band = VineGeometry.stemBand(arm.track, to: grown, base: arm.base, tip: plan.armTip, from: -0.5,
                                                 to: 0.5)
                if !band.allSatisfy({ onBoard($0, pad: plan.armEdge / 2) }) {
                    spills.append("arm w\(Int(coverWidth)) p\(progress) at \(arm.at)")
                }
                drawn += band
            }
            tallest = max(tallest, (bottom - (drawn.map(\.y).min() ?? bottom)) / bottom)
        }
        let bloom = plan.bloom
        if bloom.centre.y + bloom.size * 0.5 > bottom + 0.01 || bloom.centre.x + bloom.size * 0.5 > coverWidth {
            spills.append("bloom w\(Int(coverWidth))")
        }
        if !VineGeometry.trail(on: plan.track, from: 0.2, spacing: 4).allSatisfy({ onBoard($0, pad: 1) }) {
            spills.append("seeds w\(Int(coverWidth))")
        }
    }
    check("every part of a cover's vine keeps to the book: past its foot no further than the overhang drawn for it",
          spills.isEmpty, spills.prefix(6).joined(separator: ", "))
    check("which is the book's foot and, past it, no more than an arm's bend round its back edge",
          [44.0, 56, 112, 168, 220, 400].allSatisfy { w in
              let plan = VineGeometry.CoverLayout(width: w, height: w * 1.5)
              return plan.overhang >= plan.block.depth.y && plan.overhang <= plan.block.depth.y + 3
          })
    check("and keeps low: the whole plant in the cover's last sixth, leaving the title and art alone",
          tallest < 1.0 / 6, "\(tallest)")
    let thumb = VineGeometry.CoverLayout(width: 56, height: 84), tile = VineGeometry.CoverLayout(width: 112, height: 168)
    let stemLine = VineGeometry.stemOutline(tile.track, to: 1, base: tile.stemBase, tip: tile.stemTip)
    check("the stem lies on the board along the foot: down to the edge at its lowest, never over it",
          stemLine.allSatisfy { $0.y <= tile.height + 1e-6 } && stemLine.contains { $0.y > tile.height - 0.8 }
          && tile.track.points.contains { $0.y < tile.foot - tile.rise * 0.5 })
    check("it is one stem, root to tip, unbroken", zip(tile.track.points, tile.track.points.dropFirst()).allSatisfy {
        $0.distance(to: $1) < tile.width * 0.05
    })
    check("a thumbnail's vine has fewer leaves, one tendril and fewer arms",
          thumb.narrow && thumb.nodes.count < tile.nodes.count && thumb.tendrils.count == 1
          && thumb.arms.count == 2 && tile.arms.count == 3)
    // its arms wrap the book's foot
    for (name, plan) in [("a cover", tile), ("a thumbnail", thumb)] {
        check("\(name)'s arms each leave the stem where they grow from",
              plan.arms.allSatisfy { $0.track.points.first!.distance(to: plan.track.point(at: $0.at)) < 1e-6 })
        let block = plan.block, h = plan.height, d = block.depth
        check("\(name)'s arms go over the board's bottom edge where they say, keeping to the board till then",
              plan.arms.allSatisfy { arm in
                  abs(arm.track.point(at: arm.over).y - h) < 1e-6
                      && arm.track.points.filter { arm.track.share(nearest: $0) < arm.over }.allSatisfy { $0.y <= h + 1e-6 }
              })
        check("back across the foot to its back edge, where they round it",
              plan.arms.allSatisfy { arm in
                  let back = arm.track.point(at: arm.round)
                  let across = arm.track.points.filter {
                      let at = arm.track.share(nearest: $0)
                      return at > arm.over && at < arm.round
                  }
                  return abs(back.y - (h + d.y)) < 1e-6 && back.x > d.x && back.x < plan.width + d.x
                      && arm.round > arm.over && !across.isEmpty
                      && across.allSatisfy { $0.y >= h - 1e-6 && $0.y <= h + d.y + 1e-6 && block.covers($0) }
              })
        check("all of it in front of the book till then, over the board and the foot",
              plan.arms.allSatisfy { arm in
                  arm.track.points.filter { arm.track.share(nearest: $0) <= arm.round }.allSatisfy(block.covers)
              })
        check("then up behind the book, where it hides them, but for the bend round its edge",
              plan.arms.allSatisfy { arm in
                  let last = arm.track.points.last!
                  return block.covers(last) && last.y < h + d.y - 0.5
                      && arm.track.points.allSatisfy { block.covers($0) || $0.y <= h + d.y + arm.base * 1.2 }
              })
        check("going only forward, toward the fore-edge",
              plan.arms.allSatisfy { arm in zip(arm.track.points, arm.track.points.dropFirst()).allSatisfy { $1.x >= $0.x - 1e-9 } })
        check("each put out between two leaves", plan.arms.allSatisfy { arm in !plan.nodes.contains { abs($0 - arm.at) < 0.03 } })
        check("no two alike: each crosses the foot at its own slant, and is as thick as it is",
              Set(plan.arms.map { arm in
                  ((arm.track.point(at: arm.round).x - arm.track.point(at: arm.over).x) * 10).rounded()
              }).count == plan.arms.count && Set(plan.arms.map(\.base)).count == plan.arms.count)
        let armLeaves = plan.armLeaves(progress: 1)
        check("some carry a leaf, up off the arm onto the board, where it has grown past it",
              !armLeaves.isEmpty && armLeaves.count < plan.arms.count
              && armLeaves.allSatisfy { leaf in
                  leaf.point.y <= h && leafPoints(at: leaf.point, angle: leaf.angle, length: leaf.length).allSatisfy {
                      $0.y <= h + 0.5 && $0.x >= 0 && $0.x <= plan.width
                  }
              }
              && plan.armLeaves(progress: plan.arms[0].at + 0.001).isEmpty)
        let first = plan.arms[0].at
        check("none before the tip has passed it; growing once it has; full grown a little further on",
              plan.arms(progress: first).isEmpty
              && plan.arms(progress: first + 0.05).first.map { $0.grown > 0 && $0.grown < 1 } == true
              && plan.arms(progress: first + 0.2).first?.grown == 1 && plan.arms(progress: 1).count == plan.arms.count)
    }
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
    runBarLayoutChecks()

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

/// A bar's vine (`VineGeometry.BarLayout`): a strip it keeps to, leaves and flowers and all, at every place; leaves only
/// where it has grown, no two alike, the youngest at the tip; a bud at each mark ahead that blossoms once passed, the
/// marks clear of the ends and of each other; seeds and the thread only ahead; the player's bar under a finger.
private func runBarLayoutChecks() {
    section("Vine: a bar's vine")
    typealias P = VineGeometry.Point
    typealias Bar = VineGeometry.BarLayout
    func near(_ a: Double, _ b: Double, _ tolerance: Double = 1e-6) -> Bool { abs(a - b) <= tolerance }
    func sample(_ c: VineGeometry.Cubic) -> [P] { (0 ... 12).map { c.point(Double($0) / 12) } }
    /// Every point of a leaf's blade, as it is drawn: turned, narrowed by its breadth, at its stalk.
    func blade(_ l: VineGeometry.BarLeaf) -> [P] {
        let o = VineGeometry.leafOutline(length: l.length)
        return (sample(o.upper) + sample(o.lower)).map { q in
            let y = q.y * max(l.breadth, 0.3)
            return l.point + P(q.x * cos(l.angle) - y * sin(l.angle), q.x * sin(l.angle) + y * cos(l.angle))
        }
    }
    /// Everything a bar grown to `p` draws, but its light.
    func everything(_ bar: Bar, _ p: Double) -> [P] {
        var points = bar.leaves(progress: p).flatMap(blade) + bar.tendrils(progress: p).flatMap { $0 }
            + bar.feeler(progress: p) + bar.seeds(progress: p) + bar.track.grown(to: p)
        for b in bar.blossoms(progress: p) + (bar.done(p) ? [VineGeometry.Blossom(centre: bar.bloom.centre,
                                                                                    size: bar.bloom.size, open: 1)] : []) {
            // a blossom's petals reach half its size from its heart; a bud stands up from its sepals
            points += b.open > 0 ? [b.centre + P(0, -b.size * 0.5), b.centre + P(0, b.size * 0.5)]
                : [b.centre + P(0, -b.size * 1.25 * 0.65), b.centre + P(0, b.size * 1.25 * 0.35)]
        }
        return points
    }
    let places = [0, 0.004, 0.1, 0.26, 0.42, 0.5, 0.74, 0.85, 0.999, 1]

    // the bar every screen draws: 28 high round its 6-point slot, its leaves clear of what is above and below
    for width in [96.0, 200, 314, 361] {
        let bar = Bar(width: width, height: 28)
        let mid = 14.0
        for p in places {
            let all = everything(bar, p)
            let up = mid - (all.map(\.y).min() ?? mid), down = (all.map(\.y).max() ?? mid) - mid
            check("\(Int(width)) wide at \(p): it keeps to its strip", all.allSatisfy { $0.y >= 0.5 && $0.y <= 27.5 && $0.x >= -1 && $0.x <= width + 1 },
                  "up \(up) down \(down)")
            check("\(Int(width)) wide at \(p): no higher than a little over the old bar, nor lower", up <= 11.2 && down <= 9.5,
                  "up \(up) down \(down)")
        }
        let leaves = (0 ... 20).map { bar.leaves(progress: Double($0) / 20).count }
        check("\(Int(width)) wide: no leaves before it has grown, more as it grows",
              leaves[0] == 0 && zip(leaves, leaves.dropFirst()).allSatisfy { $0 <= $1 } && leaves[20] > leaves[10], "\(leaves)")
    }
    let bar = Bar(width: 314, height: 28)
    let grown = bar.leaves(progress: 1)
    check("leaves no two alike", Set(grown.map { Int(($0.length * 100).rounded()) }).count >= grown.count - 2,
          "\(grown.map(\.length))")
    check("some turned half from the eye", grown.contains { $0.breadth < 0.7 } && grown.contains { $0.breadth > 0.85 })
    check("above the stem and below it", grown.contains { sin($0.angle) < -0.3 } && grown.contains { sin($0.angle) > 0.3 })
    check("with small leaflets among them", grown.contains { $0.length < bar.leafLength * 0.6 })
    let half = bar.leaves(progress: 0.5)
    let tipX = bar.tip(progress: 0.5).point.x
    check("the leaves just behind the tip are the young ones, those well behind full grown",
          half.filter { tipX - $0.point.x < 4 }.allSatisfy(\.young) && half.filter { tipX - $0.point.x > 60 }.allSatisfy { !$0.young })
    check("leaves only where it has grown", half.allSatisfy { $0.point.x <= tipX + 1e-6 })
    check("tendrils, curling", !bar.tendrils(progress: 1).isEmpty && bar.tendrils(progress: 0).isEmpty)
    check("laid out the same every time", Bar(width: 314, height: 28) == bar && Bar(width: 314, height: 28).leaves(progress: 0.7) == bar.leaves(progress: 0.7))

    // its marks: a bud ahead, a blossom once passed
    check("a quarter, a half and three quarters by default", bar.marks == [0.25, 0.5, 0.75])
    let ahead = bar.blossoms(progress: 0.1)
    check("buds wait at each mark ahead, closed, on the stem's line",
          ahead.count == 3 && ahead.allSatisfy { $0.open == 0 } && near(ahead[0].centre.y, bar.track.point(at: 0.25).y))
    let passing = (0 ... 10).map { bar.blossoms(progress: 0.25 + Double($0) * 0.015)[0].open }
    check("a mark passed blossoms by degrees", passing[0] == 0 && zip(passing, passing.dropFirst()).allSatisfy { $0 <= $1 } && passing[10] == 1,
          "\(passing)")
    let open = bar.blossoms(progress: 0.6)[0]
    check("and stands on the stem's upper side, full size", open.centre.y < bar.track.point(at: 0.25).y && near(open.size, bar.blossomSize))
    let crowd = Bar(width: 300, height: 28, marks: [0.001, 0.3, 0.301, 0.31, 0.5, 0.999])
    check("marks at the very ends, or crowding another, are left out", crowd.marks == [0.3, 0.5], "\(crowd.marks)")
    let chapters = Bar(width: 337, height: 30, marks: (1 ..< 60).map { Double($0) / 60 })
    let gaps = zip(chapters.marks, chapters.marks.dropFirst()).map { ($1 - $0) * chapters.track.total }
    check("a crowd of chapters keeps a blossom's room between each", !chapters.marks.isEmpty && gaps.allSatisfy { $0 >= 9 * 1.5 - 1e-9 },
          "\(gaps.min() ?? 0)")
    check("none when asked for none", Bar(width: 300, height: 28, marks: []).blossoms(progress: 0.5).isEmpty)

    // the way still to go
    let seeds = bar.seeds(progress: 0.1)
    check("seeds only ahead of the tip", !seeds.isEmpty && seeds.allSatisfy { $0.x > bar.tip(progress: 0.1).point.x })
    check("clear of the buds", seeds.allSatisfy { s in bar.blossoms(progress: 0.1).allSatisfy { s.distance(to: $0.centre) > bar.blossomSize * 0.5 } })
    check("none once it is grown, nor with no spacing", bar.seeds(progress: 1).isEmpty
          && Bar(width: 300, height: 28, seedSpacing: 0).seeds(progress: 0.2).isEmpty)
    let thread = bar.thread(progress: 0.3)
    check("the thread runs from the tip to the end", thread.first == bar.tip(progress: 0.3).point && thread.last == bar.track.point(at: 1))
    check("and is gone once it is grown", bar.thread(progress: 1).isEmpty)
    check("the tip feels ahead with a tendril once it has grown a little, and stops at the end",
          bar.feeler(progress: 0).isEmpty && bar.feeler(progress: 1).isEmpty && bar.feeler(progress: 0.4).first == bar.tip(progress: 0.4).point)

    // the player's bar, under a finger
    let player = Bar(width: 337, height: 30, inset: 4, leafLength: 11, spacing: 19, marks: [0.2, 0.45, 0.7], blossomSize: 9,
                     stemBase: 4.6, stemTip: 3, amplitude: 0.7, seedSpacing: 0)
    check("the player's bar keeps to its 30 points, stouter and leafier", places.allSatisfy { p in
        everything(player, p).allSatisfy { $0.y >= 0.5 && $0.y <= 29.5 }
    })
    check("a finger's place is the share under it", [0.1, 0.5, 0.9].allSatisfy { s in
        abs(player.share(atX: player.track.point(at: s).x) - s) < 0.005
    })
    check("held to the ends", player.share(atX: -40) == 0 && player.share(atX: 999) == 1)
    check("a bar too narrow to grow on draws nothing amiss", Bar(width: 8, height: 28).leaves(progress: 1).allSatisfy { $0.length.isFinite })
}
