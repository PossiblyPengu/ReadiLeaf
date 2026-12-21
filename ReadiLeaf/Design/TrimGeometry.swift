import Foundation

/// The plant's trim, as numbers: the bough that hangs into a poured card from its top corner and the frond that rises
/// from its bottom one (the pour's light, in place of rings), and the tooled cornerpieces a card wears, a laurel spray
/// turned round its corner as a binder tools a book's board. `Design/Botany.swift` draws them with the plant's own pen,
/// so every leaf is the app's one leaf (`VineGeometry.leafOutline`); nothing here knows about SwiftUI, so the Linux
/// checks hold each to its place — a bough inside its corner's reach, a cornerpiece in the card's margin, clear of what
/// the card holds.
enum TrimGeometry {
    typealias Point = VineGeometry.Point
    typealias Track = VineGeometry.Track
    typealias Cubic = VineGeometry.Cubic

    /// One stem of a spray: its line, and how wide it is at its root and at its tip.
    struct Stem: Equatable {
        let track: Track
        let base: Double
        let tip: Double
    }

    /// One leaf: where its stalk is, the way its blade points (radians, screen-wise: 0 is to the right, a quarter turn
    /// is down) and how long it is, stalk and all.
    struct Leaf: Equatable {
        let point: Point
        let angle: Double
        let length: Double
    }

    /// A spray of the plant: its stems (the first is the main one), the leaves along them, the tendrils curling off
    /// them, and the buds.
    struct Spray: Equatable {
        var stems: [Stem] = []
        var leaves: [Leaf] = []
        var tendrils: [[Point]] = []
        var buds: [(point: Point, radius: Double)] = []

        static func == (a: Spray, b: Spray) -> Bool {
            a.stems == b.stems && a.leaves == b.leaves && a.tendrils == b.tendrils
                && a.buds.map(\.point) == b.buds.map(\.point) && a.buds.map(\.radius) == b.buds.map(\.radius)
        }

        /// Every point a stem's line passes through and every leaf's stalk and tip: what a check holds to a place.
        var reach: [Point] {
            stems.flatMap(\.track.points) + leaves.flatMap { [$0.point, tip(of: $0)] } + tendrils.flatMap { $0 }
                + buds.map(\.point)
        }

        /// Where a leaf's tip is.
        func tip(of leaf: Leaf) -> Point { leaf.point + Point(cos(leaf.angle), sin(leaf.angle)) * leaf.length }

        /// The spray turned half round the middle of a `width` × `height` card: a top-leading cornerpiece made the
        /// bottom-trailing one.
        func turned(width w: Double, height h: Double) -> Spray {
            func t(_ p: Point) -> Point { Point(w - p.x, h - p.y) }
            var out = Spray()
            out.stems = stems.map { Stem(track: Track(points: $0.track.points.map(t)), base: $0.base, tip: $0.tip) }
            out.leaves = leaves.map { Leaf(point: t($0.point), angle: $0.angle + Double.pi, length: $0.length) }
            out.tendrils = tendrils.map { $0.map(t) }
            out.buds = buds.map { (t($0.point), $0.radius) }
            return out
        }
    }

    // MARK: - The pour's bough and frond

    /// A leaf off a stem at `share` of `track`, `side` 1 toward the top of the screen as the stem runs left to right
    /// (-1 the other), leaning `lean` radians off the stem and then pulled `droop` of the way toward hanging straight
    /// down, as leaves on a bough hang.
    static func leaf(on track: Track, at share: Double, side: Double, lean: Double, droop: Double,
                     length: Double) -> Leaf {
        let t = track.tangent(at: share)
        var axis = t * cos(lean) + t.upward * (side * sin(lean))
        axis = (axis.unit * (1 - droop) + Point(0, 1) * droop).unit
        return Leaf(point: track.point(at: share), angle: atan2(axis.y, axis.x), length: length)
    }

    /// How far a bough reaches into a `width` × `height` card from its corner, across and down.
    static func boughReach(width w: Double, height h: Double) -> (across: Double, down: Double) {
        let across = min(max(w, 0) * 0.68, 250)
        return (across, min(max(h, 0) * 0.6, across * 0.8))
    }

    /// A bough hanging into a `width` × `height` card from beyond its top-trailing corner: a branch that comes in over
    /// the corner and arches down toward the middle, two twigs hanging off its underside, leaves hanging all along it
    /// by turns, two young ones at its tip and a tendril curling off near it. It stays within `boughReach` of the
    /// corner, so it never reaches what a card holds at its other side.
    static func bough(width w: Double, height h: Double) -> Spray {
        let (across, down) = boughReach(width: w, height: h)
        guard across > 20, down > 12 else { return Spray() }
        let main = VineGeometry.track([
            Cubic(start: Point(w + 6, -6), control1: Point(w - across * 0.36, down * 0.02),
                  control2: Point(w - across * 0.8, down * 0.3), end: Point(w - across * 0.94, down * 0.78)),
        ], samplesEach: 40)
        let scale = across / 200
        var spray = Spray()
        spray.stems.append(Stem(track: main, base: 3.2 * scale + 0.6, tip: 0.5))

        // the leaves along the main stem, the largest where it is oldest, by turns above and below it
        let nodes = [0.14, 0.24, 0.34, 0.43, 0.52, 0.6, 0.68, 0.75, 0.82, 0.88]
        for (i, at) in nodes.enumerated() {
            let side: Double = i.isMultiple(of: 2) ? -1 : 1
            let length = (30 - 13 * at) * scale * (side > 0 ? 0.85 : 1)
            spray.leaves.append(leaf(on: main, at: at, side: side, lean: side > 0 ? 0.95 : 0.7,
                                     droop: side > 0 ? 0.2 : 0.45, length: length))
        }
        // two twigs off its underside, hanging, each with its own leaves and a leaf at its tip
        for (at, reach, turn) in [(0.26, 0.36, 0.5), (0.55, 0.28, 0.3)] {
            let root = main.point(at: at), t = main.tangent(at: at)
            let fall = (t * 0.45 + Point(0, 1)).unit
            let length = across * reach
            let end = root + (t * turn + fall).unit * length
            let twig = VineGeometry.track([
                Cubic(start: root, control1: root + t * (length * 0.3), control2: end + Point(0, -length * 0.25),
                      end: end),
            ], samplesEach: 24)
            spray.stems.append(Stem(track: twig, base: 1.6 * scale + 0.4, tip: 0.4))
            for (j, s) in [0.3, 0.55, 0.78].enumerated() {
                let side: Double = j.isMultiple(of: 2) ? 1 : -1
                spray.leaves.append(leaf(on: twig, at: s, side: side, lean: 0.8, droop: 0.3,
                                         length: (22 - 8 * s) * scale))
            }
            spray.leaves.append(leaf(on: twig, at: 1, side: 1, lean: 0, droop: 0.2, length: 15 * scale))
        }
        // two young leaves at the tip, and a tendril reaching on from just behind it
        let tipAngle = atan2(main.tangent(at: 1).y, main.tangent(at: 1).x)
        let tip = main.point(at: 1)
        spray.leaves.append(Leaf(point: tip, angle: tipAngle - 0.42, length: 14 * scale))
        spray.leaves.append(Leaf(point: tip, angle: tipAngle + 0.5, length: 11 * scale))
        spray.tendrils.append(VineGeometry.tendril(from: main.point(at: 0.92), direction: main.tangent(at: 0.92).upward
                                                       * -0.4 + main.tangent(at: 0.92),
                                                   curlSide: -1, length: 30 * scale, turns: 1.3))
        return spray
    }

    /// How far a frond rises from a card's bottom-leading corner, up and across.
    static func frondReach(width w: Double, height h: Double) -> (up: Double, across: Double) {
        let up = min(max(h, 0) * 0.45, max(w, 0) * 0.36, 140)
        return (up, up * 0.62)
    }

    /// A frond rising into a `width` × `height` card from beyond its bottom-leading corner, bending toward the middle:
    /// a stem with its leaves in pairs, smaller toward its tip, and a bud at its tip — the bough's partner, kept
    /// within `frondReach` of its corner.
    static func frond(width w: Double, height h: Double) -> Spray {
        let (up, across) = frondReach(width: w, height: h)
        guard up > 16 else { return Spray() }
        let stem = VineGeometry.track([
            Cubic(start: Point(-6, h + 6), control1: Point(across * 0.1, h - up * 0.45),
                  control2: Point(across * 0.45, h - up * 0.82), end: Point(across * 0.92, h - up * 0.96)),
        ], samplesEach: 36)
        let scale = up / 110
        var spray = Spray()
        spray.stems.append(Stem(track: stem, base: 2.4 * scale + 0.5, tip: 0.45))
        for at in [0.22, 0.38, 0.53, 0.66, 0.78, 0.88] {
            let length = (24 - 13 * at) * scale
            for side in [1.0, -1.0] {
                spray.leaves.append(leaf(on: stem, at: at, side: side, lean: 0.85, droop: 0, length: length))
            }
        }
        spray.leaves.append(leaf(on: stem, at: 1, side: 1, lean: 0, droop: 0, length: 8 * scale))
        spray.buds.append((stem.point(at: 0.96), 1.6 * scale + 0.4))
        return spray
    }

    // MARK: - A card's cornerpieces

    /// How far in from a card's edge its cornerpieces lie: the line they are tooled along.
    static func cornerInset(radius r: Double) -> Double { min(max(r * 0.24, 4), 6) }

    /// How far each arm of a cornerpiece runs on from the corner's curve, along the top edge and down the side, for a
    /// `width` × `height` card rounded `radius`: a fixed share of the radius, cut short on a card too small to hold it,
    /// so the arms of the two corners never meet.
    static func cornerArms(width w: Double, height h: Double, radius r: Double) -> (top: Double, side: Double) {
        let arm = r * 1.15 + 4
        return (max(0, min(arm, (w - 2 * r) * 0.3)), max(0, min(arm, (h - 2 * r) * 0.42)))
    }

    /// How long a cornerpiece's leaves are, for a card rounded `radius`.
    static func cornerLeaf(radius r: Double) -> Double { min(max(r * 0.36, 4.5), 7.5) }

    /// The top-leading cornerpiece of a `width` × `height` card rounded `radius`: a spray tooled along the line
    /// `cornerInset` in from the edge — from the middle of the corner's curve out along the top edge and down the side,
    /// thinning as it goes and ending in a curl, leaves along both arms leaning toward their ends (the larger ones on
    /// the card's side, small ones in the margin), and three leaves at the corner pointing in. The bottom-trailing one
    /// is this `turned`.
    static func cornerpiece(width w: Double, height h: Double, radius r: Double) -> Spray {
        let inset = cornerInset(radius: r)
        let bend = max(r - inset, 2)
        let (top, side) = cornerArms(width: w, height: h, radius: r)
        guard w > 2 * inset + 8, h > 2 * inset + 8 else { return Spray() }
        // the corner's curve, from its middle out to each edge
        func arc(toward end: Double) -> [Point] {
            let middle = 1.25 * Double.pi
            return (0 ... 10).map { i in
                let a = middle + (end - middle) * Double(i) / 10
                return Point(r + bend * cos(a), r + bend * sin(a))
            }
        }
        let topLine = Track(points: arc(toward: 1.5 * Double.pi) + (top > 0.5 ? [Point(r + top, inset)] : []))
        let sideLine = Track(points: arc(toward: Double.pi) + (side > 0.5 ? [Point(inset, r + side)] : []))
        let size = cornerLeaf(radius: r)
        var spray = Spray()
        for (line, inward) in [(topLine, -1.0), (sideLine, 1.0)] {
            spray.stems.append(Stem(track: line, base: max(1, size * 0.2), tip: 0.45))
            // a leaf goes only where its arm runs on far enough to carry it
            let room = line.total
            for (at, toCard) in [(0.34, true), (0.52, false), (0.7, true)] where room * (1 - at) > size * 0.45 {
                let length = size * (toCard ? 1.15 - 0.35 * at : 0.62)
                // toward the card the leaf may lean as it will; toward the edge it lies close, in the margin left
                spray.leaves.append(leaf(on: line, at: at, side: toCard ? inward : -inward, lean: toCard ? 0.7 : 0.38,
                                         droop: 0, length: length))
            }
            // the arm's end curls in toward the card, as a tooled scroll does
            let end = line.point(at: 1), t = line.tangent(at: 1)
            spray.tendrils.append(VineGeometry.tendril(from: end, direction: t, curlSide: -inward,
                                                       length: size * 1.3, turns: 0.85, samples: 20))
        }
        // at the corner: a leaf pointing in along the diagonal and one either side of it
        let apex = topLine.point(at: 0)
        let diagonal = Double.pi / 4
        spray.leaves.append(Leaf(point: apex, angle: diagonal, length: size * 1.15))
        for turn in [-1.0, 1.0] {
            spray.leaves.append(Leaf(point: apex, angle: diagonal + turn * 0.8, length: size * 0.8))
        }
        spray.buds.append((apex, max(0.8, size * 0.17)))
        return spray
    }

    /// Both a card's cornerpieces: the top-leading one and, turned half round, the bottom-trailing.
    static func cornerpieces(width w: Double, height h: Double, radius r: Double) -> Spray {
        let lead = cornerpiece(width: w, height: h, radius: r)
        let trail = lead.turned(width: w, height: h)
        return Spray(stems: lead.stems + trail.stems, leaves: lead.leaves + trail.leaves,
                     tendrils: lead.tendrils + trail.tendrils, buds: lead.buds + trail.buds)
    }
}
