import Foundation

/// The plant's trim (`TrimGeometry`): the bough that hangs into a poured card from its top corner and the frond that
/// rises from its bottom one, each kept to its corner's reach; and a card's tooled cornerpieces, along the line in the
/// card's margin, inside its edge, clear of what it holds, the two never meeting however small the card.
func runTrimGeometryChecks() {
    section("Trim: the bough, the frond and a card's cornerpieces")
    typealias P = VineGeometry.Point
    typealias Spray = TrimGeometry.Spray

    func box(_ points: [P]) -> (minX: Double, minY: Double, maxX: Double, maxY: Double) {
        (points.map(\.x).min() ?? 0, points.map(\.y).min() ?? 0, points.map(\.x).max() ?? 0, points.map(\.y).max() ?? 0)
    }
    let sizes: [(Double, Double)] = [(362, 560), (362, 150), (402, 874), (300, 220), (190, 120)]

    // the bough: in over the top-trailing corner, hanging toward the middle, no further than its reach
    for (w, h) in sizes {
        let b = TrimGeometry.bough(width: w, height: h)
        let (across, down) = TrimGeometry.boughReach(width: w, height: h)
        let main = b.stems[0].track
        let longest = b.leaves.map(\.length).max() ?? 0
        let r = box(b.reach)
        check("\(Int(w))×\(Int(h)): the bough comes in from beyond the top-trailing corner",
              main.points[0].x > w && main.points[0].y < 0, "\(main.points[0])")
        check("\(Int(w))×\(Int(h)): it arches in and hangs: its tip lower and further in than its root",
              main.point(at: 1).x < w - across * 0.8 && main.point(at: 1).y > down * 0.5, "\(main.point(at: 1))")
        check("\(Int(w))×\(Int(h)): and stays within its corner's reach, leaves and all",
              r.minX >= w - across - longest && r.maxY <= down + longest * 1.2, "\(r) reach \(across)×\(down)")
        check("\(Int(w))×\(Int(h)): it reaches no further than two thirds across, so the other side is the card's",
              r.minX >= w * 0.25, "\(r.minX)")
        let mainLeaves = b.leaves.prefix(10).map(\.length)
        check("\(Int(w))×\(Int(h)): its leaves are largest where it is oldest", mainLeaves.first! > mainLeaves.last!)
        check("\(Int(w))×\(Int(h)): twigs hang off it, each with its leaves, and a tendril curls near its tip",
              b.stems.count == 3 && b.tendrils.count == 1 && b.leaves.count >= 18, "\(b.stems.count) \(b.leaves.count)")
        check("\(Int(w))×\(Int(h)): its twigs hang down from where they leave it",
              b.stems.dropFirst().allSatisfy { $0.track.point(at: 1).y > $0.track.point(at: 0).y })
        check("\(Int(w))×\(Int(h)): every stem is thicker at its root than at its tip",
              b.stems.allSatisfy { $0.base > $0.tip })
    }
    let small = TrimGeometry.bough(width: 362, height: 150), tall = TrimGeometry.bough(width: 362, height: 560)
    check("a shorter card's bough hangs less far", box(small.reach).maxY < box(tall.reach).maxY)
    check("a card too small for one wears no bough", TrimGeometry.bough(width: 20, height: 10) == Spray())
    check("a bough is the same bough every time it is drawn",
          TrimGeometry.bough(width: 362, height: 560) == TrimGeometry.bough(width: 362, height: 560))

    // the frond: up from beyond the bottom-leading corner, its leaves in pairs
    for (w, h) in sizes {
        let f = TrimGeometry.frond(width: w, height: h)
        let (up, across) = TrimGeometry.frondReach(width: w, height: h)
        let stem = f.stems[0].track, longest = f.leaves.map(\.length).max() ?? 0
        let r = box(f.reach)
        check("\(Int(w))×\(Int(h)): the frond rises from beyond the bottom-leading corner toward the middle",
              stem.points[0].x < 0 && stem.points[0].y > h && stem.point(at: 1).y < h - up * 0.8
                && stem.point(at: 1).x > 0, "\(stem.points[0]) → \(stem.point(at: 1))")
        check("\(Int(w))×\(Int(h)): and keeps to its corner",
              r.maxX <= across + longest && r.minY >= h - up - longest, "\(r)")
        check("\(Int(w))×\(Int(h)): its leaves come in pairs, a leaf at its tip, a bud there",
              f.leaves.count % 2 == 1 && f.buds.count == 1)
        check("\(Int(w))×\(Int(h)): the bough and the frond keep to their own corners",
              box(f.reach).maxX < box(TrimGeometry.bough(width: w, height: h).reach).minX
                || box(f.reach).minY > box(TrimGeometry.bough(width: w, height: h).reach).maxY)
    }
    check("a card too small for one wears no frond", TrimGeometry.frond(width: 30, height: 20) == Spray())

    // a card's cornerpieces
    let cards: [(w: Double, h: Double, r: Double)] = [(362, 64, 20), (362, 44, 16), (362, 220, 22), (362, 90, 14),
                                                      (160, 60, 18), (362, 400, 30), (80, 80, 24)]
    for c in cards {
        let name = "\(Int(c.w))×\(Int(c.h)) r\(Int(c.r))"
        let lead = TrimGeometry.cornerpiece(width: c.w, height: c.h, radius: c.r)
        let inset = TrimGeometry.cornerInset(radius: c.r)
        let bend = c.r - inset
        // the tooled line: the corner's curve and the straight on along each edge, `inset` in from it
        let onLine = lead.stems.flatMap(\.track.points).allSatisfy { p in
            if p.x <= c.r + 1e-9 && p.y <= c.r + 1e-9 { return abs(p.distance(to: P(c.r, c.r)) - bend) < 1e-6 }
            return abs(p.y - inset) < 1e-6 || abs(p.x - inset) < 1e-6
        }
        check("\(name): its stems run along the line \(inset) in from the card's edge", onLine)
        // inside the card's rounded edge, every leaf's stalk and tip and every curl
        func inside(_ p: P, by margin: Double) -> Bool {
            guard p.x >= margin, p.y >= margin, p.x <= c.w - margin, p.y <= c.h - margin else { return false }
            let cx = min(max(p.x, c.r), c.w - c.r), cy = min(max(p.y, c.r), c.h - c.r)
            return P(cx, cy).distance(to: p) <= c.r - margin
        }
        let both = TrimGeometry.cornerpieces(width: c.w, height: c.h, radius: c.r)
        check("\(name): every leaf, curl and bud lies inside the card's edge", both.reach.allSatisfy { inside($0, by: 0.8) },
              "\(both.reach.filter { !inside($0, by: 0.8) }.prefix(3))")
        // clear of what the card holds: the arms' leaves stay in the margin; only the corner's own leaves reach in
        let size = TrimGeometry.cornerLeaf(radius: c.r)
        let armTips = lead.leaves.dropLast(3).map { lead.tip(of: $0) }
        check("\(name): the arms' leaves stay in the card's margin",
              armTips.allSatisfy { min($0.x, $0.y) <= 12 }, "\(armTips.map { min($0.x, $0.y) }.max() ?? 0)")
        let corner = lead.leaves.suffix(3).map { lead.tip(of: $0) }
        check("\(name): the corner's leaves point in, no further than a leaf past the corner's curve",
              corner.allSatisfy { $0.x > inset && $0.y > inset && $0.distance(to: P(0, 0)) < c.r + size * 0.6 },
              "\(corner)")
        // the two corners never meet
        let trail = lead.turned(width: c.w, height: c.h)
        let a = box(lead.reach), b = box(trail.reach)
        check("\(name): the two cornerpieces never meet",
              a.maxX < b.minX || a.maxY < b.minY, "\(a) \(b)")
        let back = trail.turned(width: c.w, height: c.h)
        check("\(name): the bottom-trailing one is the top-leading one turned half round",
              zip(back.reach, lead.reach).allSatisfy { $0.distance(to: $1) < 1e-9 } && back.reach.count == lead.reach.count)
        check("\(name): each arm ends in a curl, and three leaves and a bud mark the corner",
              lead.tendrils.count == 2 && lead.buds.count == 1 && lead.leaves.count >= 5)
    }
    let wide = TrimGeometry.cornerArms(width: 362, height: 220, radius: 22)
    let short = TrimGeometry.cornerArms(width: 362, height: 44, radius: 16)
    check("a cornerpiece's arms run on from its corner as far as the radius asks",
          abs(wide.top - (22 * 1.15 + 4)) < 1e-9 && abs(wide.side - (22 * 1.15 + 4)) < 1e-9, "\(wide)")
    check("on a card too short for them, the arm down the side is cut short", short.side < 6 && short.top > 20,
          "\(short)")
    check("a card too small for any wears none", TrimGeometry.cornerpiece(width: 12, height: 12, radius: 6) == Spray())
}

/// The sprig (`TrimGeometry.sprig`) and the family every ornament belongs to: the same leaf with the same groove cut
/// for its midrib, stems that thin and end in a curl, a bud where stems meet.
func runSprigChecks() {
    section("Trim: the sprig, and one family of ornaments")
    typealias P = VineGeometry.Point
    for (w, h) in [(46.0, 13.8), (44.0, 13.2), (26.0, 7.8), (72.0, 21.6), (120.0, 36.0)] {
        let s = TrimGeometry.sprig(width: w, height: h)
        let name = "\(Int(w))×\(String(format: "%.1f", h))"
        check("\(name): the sprig keeps inside its frame, curls and all",
              s.reach.allSatisfy { $0.x >= 0 && $0.x <= w && $0.y >= -0.5 && $0.y <= h + 0.5 },
              "\(s.reach.filter { !($0.x >= 0 && $0.x <= w && $0.y >= -0.5 && $0.y <= h + 0.5) }.prefix(3))")
        check("\(name): a bud at its middle, a stem out to each side, each ending in a curl",
              s.buds.count == 1 && abs(s.buds[0].point.x - w / 2) < 1e-9 && s.stems.count == 2 && s.tendrils.count == 2)
        // one side is the other's mirror
        let left = s.stems[0].track.points, right = s.stems[1].track.points
        check("\(name): its two sides are one another's mirror",
              left.count == right.count && zip(left, right).allSatisfy { abs($0.x - (w - $1.x)) < 1e-9 && abs($0.y - $1.y) < 1e-9 })
        check("\(name): the stems thin toward their curls", s.stems.allSatisfy { $0.base > $0.tip })
        let up = s.tendrils.map { $0.map(\.y).min()! < $0[0].y }
        check("\(name): each curl turns up from the stem's end", up.allSatisfy { $0 })
        check("\(name): the leaves lean out toward the ends: each side's leaves point its own way",
              s.leaves.prefix(3).allSatisfy { cos($0.angle) < 0 } && s.leaves.suffix(3).allSatisfy { cos($0.angle) > 0 })
    }
    check("a frame too small for one holds no sprig", TrimGeometry.sprig(width: 6, height: 2) == TrimGeometry.Spray())
    // the family: every ornament's curls drawn to its own scale, the same midrib groove by length
    let family = [TrimGeometry.sprig(width: 46, height: 13.8), TrimGeometry.bough(width: 362, height: 560),
                  TrimGeometry.cornerpieces(width: 362, height: 220, radius: 22)]
    check("every ornament with curls draws them as fine as its stems' tips or finer than its roots",
          family.allSatisfy { s in s.tendrils.isEmpty || s.stems.allSatisfy { s.curl <= $0.base + 1e-9 } })
    check("the midrib's groove is the same share of every leaf, and never under a fine line",
          abs(TrimGeometry.midrib(length: 20) - 1.4) < 1e-9 && TrimGeometry.midrib(length: 2) == 0.35)
}
