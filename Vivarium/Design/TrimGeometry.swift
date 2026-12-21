import Foundation

/// The plant's ornaments, as numbers — every flat mark the plant makes, as against the living plant that grows
/// (`VineGeometry`): the sprig at a rule, between a page's sections and at a list's end; the bough that hangs into a
/// poured card from its top corner and the fern that rises from its bottom one, each in limbs that sway on their own;
/// and the tooled cornerpieces a card wears. They are one family, drawn by one pen (`PlantPen.ornament`): every leaf
/// the app's one leaf (`VineGeometry.leafOutline`), however broad or turned, its midrib's groove cut into it; stems
/// that thin as they go and end in a curl; a bud where stems meet. Nothing here knows about SwiftUI, so the Linux
/// checks hold each to its place — a sprig inside its rule, a bough inside its corner's reach, a cornerpiece in the
/// card's margin, clear of what the card holds.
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
    /// is down), how long it is, stalk and all, and how broad against the one leaf's own breadth: under 1 a narrower
    /// leaf, or one turned partly edge-on; below 0 the leaf seen from its other face (its fuller half on the other
    /// side of its midrib).
    struct Leaf: Equatable {
        let point: Point
        let angle: Double
        let length: Double
        var breadth: Double = 1
    }

    /// A spray of the plant: its stems (the first is the main one), the leaves along them, the tendrils curling off
    /// them and how wide they are drawn, and the buds.
    struct Spray: Equatable {
        var stems: [Stem] = []
        var leaves: [Leaf] = []
        var tendrils: [[Point]] = []
        var curl: Double = 1
        var buds: [(point: Point, radius: Double)] = []

        static func == (a: Spray, b: Spray) -> Bool {
            a.stems == b.stems && a.leaves == b.leaves && a.tendrils == b.tendrils && a.curl == b.curl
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
            out.leaves = leaves.map {
                Leaf(point: t($0.point), angle: $0.angle + Double.pi, length: $0.length, breadth: $0.breadth)
            }
            out.tendrils = tendrils.map { $0.map(t) }
            out.curl = curl
            out.buds = buds.map { (t($0.point), $0.radius) }
            return out
        }

        /// This spray and `other` as one: what each limb of a bough adds up to.
        func adding(_ other: Spray) -> Spray {
            var out = self
            out.stems += other.stems
            out.leaves += other.leaves
            out.tendrils += other.tendrils
            out.buds += other.buds
            out.curl = max(curl, other.curl)
            return out
        }
    }

    /// A part of a spray that sways on its own: the spray, and the point it swings about — a bough's branch about the
    /// corner it comes in over, a shoot about where it leaves the branch.
    struct Limb: Equatable {
        let spray: Spray
        let pivot: Point
    }

    /// A fixed wobble in -1 … 1 for the `i`th of something and a `salt` naming what is being varied: so a spray's
    /// leaves differ as a plant's do, but are the same leaves every time it is drawn.
    static func wobble(_ i: Int, _ salt: Int) -> Double {
        var x = UInt64(truncatingIfNeeded: i) &* 0x9E37_79B9_7F4A_7C15
            &+ UInt64(truncatingIfNeeded: salt) &* 0xD1B5_4A32_D192_ED03
        x = (x ^ (x >> 30)) &* 0xBF58_476D_1CE4_E5B9
        x = (x ^ (x >> 27)) &* 0x94D0_49BB_1331_11EB
        x ^= x >> 31
        return Double(x >> 11) / Double(UInt64(1) << 53) * 2 - 1
    }

    /// How wide a leaf's midrib is cut into it, by its length: the same groove in every leaf, never under a fine line.
    static func midrib(length: Double) -> Double { max(0.35, length * 0.07) }

    /// The midrib's groove as an outline in the leaf's own frame (`VineGeometry.leafOutline`): `midrib(length:)` wide
    /// where the stalk meets the blade, narrowing along the midrib's bow to a hairline short of the tip — a groove cut
    /// in, not a rule across, so a leaf never reads as two halves.
    static func midribGroove(length: Double) -> [Point] {
        let o = VineGeometry.leafOutline(length: length)
        let w = midrib(length: length)
        return VineGeometry.stemOutline(VineGeometry.track([o.midrib], samplesEach: 12), to: 1, base: w,
                                        tip: min(w, 0.15))
    }

    /// The box that holds all of `spray`, out by `pad` all round: every point of its reach, so `pad` must cover a
    /// leaf's half-breadth and whatever is drawn round it (a shadow).
    static func box(of spray: Spray, pad: Double) -> (x: Double, y: Double, width: Double, height: Double) {
        let points = spray.reach
        guard let first = points.first else { return (0, 0, 0, 0) }
        var lo = first, hi = first
        for p in points.dropFirst() {
            lo = Point(min(lo.x, p.x), min(lo.y, p.y))
            hi = Point(max(hi.x, p.x), max(hi.y, p.y))
        }
        return (lo.x - pad, lo.y - pad, hi.x - lo.x + pad * 2, hi.y - lo.y + pad * 2)
    }

    // MARK: - The sprig

    /// The sprig across a rule's middle, in a `width` × `height` frame: from a bud at the middle, a stem out to each side
    /// that dips and rises and thins as it goes, ending in a curl; a leaf up at the middle and smaller ones along it by
    /// turns, all leaning out toward the ends — the fleuron between a title and its author, under an empty screen's
    /// title, between a page's sections and at a list's end. The two sides are one another's mirror.
    static func sprig(width w: Double, height h: Double) -> Spray {
        guard w > 8, h > 2 else { return Spray() }
        let cx = w / 2, cy = h / 2
        let scale = min(1.4, max(0.6, h / 14))
        var spray = Spray()
        spray.curl = max(0.6, 0.8 * scale)
        for side in [-1.0, 1.0] {
            let track = VineGeometry.track([
                Cubic(start: Point(cx + side * 2, cy), control1: Point(cx + side * w * 0.15, cy + h * 0.09),
                      control2: Point(cx + side * w * 0.27, cy - h * 0.1), end: Point(cx + side * w * 0.41, cy - h * 0.03)),
            ], samplesEach: 20)
            spray.stems.append(Stem(track: track, base: 1.3 * scale, tip: 0.35 * scale))
            for (at, length, lift) in [(0.0, 6.2, 0.62), (0.45, 4.4, -0.55), (0.72, 3.4, 0.5)] {
                let t = track.tangent(at: at)
                spray.leaves.append(Leaf(point: track.point(at: at), angle: atan2(t.y, t.x) - side * lift,
                                         length: length * scale))
            }
            // the stem's end curls up and back toward the middle
            let end = track.point(at: 1), t = track.tangent(at: 1)
            spray.tendrils.append(VineGeometry.tendril(from: end, direction: t, curlSide: -side,
                                                       length: min(w * 0.12, h * 0.55), turns: 0.8, samples: 18))
        }
        spray.buds.append((Point(cx, cy), 1.5 * scale))
        return spray
    }

    // MARK: - The pour's bough and frond

    /// A leaf off a stem at `share` of `track`, `side` 1 toward the top of the screen as the stem runs left to right
    /// (-1 the other), leaning `lean` radians off the stem and then pulled `droop` of the way toward hanging straight
    /// down, as leaves on a bough hang.
    static func leaf(on track: Track, at share: Double, side: Double, lean: Double, droop: Double,
                     length: Double, breadth: Double = 1) -> Leaf {
        let t = track.tangent(at: share)
        var axis = t * cos(lean) + t.upward * (side * sin(lean))
        axis = (axis.unit * (1 - droop) + Point(0, 1) * droop).unit
        return Leaf(point: track.point(at: share), angle: atan2(axis.y, axis.x), length: length, breadth: breadth)
    }

    /// How far a bough reaches into a `width` × `height` card from its corner, across and down.
    static func boughReach(width w: Double, height h: Double) -> (across: Double, down: Double) {
        let across = min(max(w, 0) * 0.68, 250)
        return (across, min(max(h, 0) * 0.6, across * 0.8))
    }

    /// A bough hanging into a `width` × `height` card from beyond its top-trailing corner, in the limbs that sway on
    /// their own: first the branch, coming in over the corner and arching down toward the middle, its leaves by turns
    /// along it — largest along its middle, where it is oldest, smaller toward its root and smallest at its tip, no two
    /// alike, a few turned edge-on — ending in two young leaves folded at its tip, a bud and a curl; then two shoots
    /// off its underside, each swinging from where it leaves the branch, leafy from its root to its tip. It stays
    /// within `boughReach` of the corner, so it never reaches what a card holds at its other side.
    static func boughLimbs(width w: Double, height h: Double) -> [Limb] {
        let (across, down) = boughReach(width: w, height: h)
        guard across > 20, down > 12 else { return [] }
        let scale = across / 200
        let main = VineGeometry.track([
            Cubic(start: Point(w + 8, -8), control1: Point(w - across * 0.4, down * 0.02),
                  control2: Point(w - across * 0.6, down * 0.42), end: Point(w - across * 0.44, down * 0.97)),
        ], samplesEach: 48)
        var branch = Spray()
        branch.curl = max(0.8, scale)
        branch.stems.append(Stem(track: main, base: 3.4 * scale + 0.6, tip: 0.5))

        // the branch's leaves: one at each node, by turns; above it they reach out and up a little, below it they
        // hang
        let nodes = (0 ..< 13).map { 0.08 + Double($0) * 0.064 }
        for (i, at) in nodes.enumerated() {
            let below = i.isMultiple(of: 2)
            let side: Double = below ? 1 : -1
            let grown = 0.8 + 0.32 * sin(Double.pi * at) - 0.36 * at
            let edgeOn = i % 5 == 3
            branch.leaves.append(leaf(on: main, at: at + 0.012 * wobble(i, 4), side: side,
                                      lean: (below ? 0.7 : 0.85) + 0.2 * wobble(i, 2),
                                      droop: (below ? 0.55 : 0.4) + 0.12 * wobble(i, 3),
                                      length: 33 * scale * grown * (1 + 0.13 * wobble(i, 1)),
                                      breadth: side * (edgeOn ? 0.56 : 0.88 + 0.1 * wobble(i, 5))))
        }
        // its tip: two young leaves still folded, a bud between them, and a curl reaching on from just behind
        let end = main.point(at: 1), endAngle = atan2(main.tangent(at: 1).y, main.tangent(at: 1).x)
        branch.leaves.append(Leaf(point: end, angle: endAngle - 0.38, length: 15 * scale, breadth: 0.62))
        branch.leaves.append(Leaf(point: end, angle: endAngle + 0.46, length: 11 * scale, breadth: -0.55))
        branch.buds.append((end, 1.3 * scale + 0.3))
        let behind = main.tangent(at: 0.93)
        branch.tendrils.append(VineGeometry.tendril(from: main.point(at: 0.93), direction: behind + behind.upward * -0.5,
                                                    curlSide: -1, length: 24 * scale, turns: 1.2))

        var limbs = [Limb(spray: branch, pivot: Point(w, 0))]
        // the shoots, splaying from the branch as it turns down — one in toward the middle, one out toward the
        // edge — each arching off and then hanging, leafy all along
        for (k, (at, reach, heading)) in [(0.26, 0.26, Point(-0.9, 0.45)), (0.55, 0.2, Point(0.42, 0.9))].enumerated() {
            let root = main.point(at: at)
            let length = min(across, down * 1.25) * reach
            let away = heading.unit
            let tipPoint = root + away * length + Point(0, length * 0.25)
            let shoot = VineGeometry.track([
                Cubic(start: root, control1: root + away * (length * 0.45),
                      control2: tipPoint + Point(-away.x * length * 0.1, -length * 0.3), end: tipPoint),
            ], samplesEach: 28)
            var spray = Spray()
            spray.curl = branch.curl
            spray.stems.append(Stem(track: shoot, base: 1.9 * scale + 0.4, tip: 0.45))
            for (j, u) in [0.1, 0.32, 0.54, 0.75].enumerated() {
                let n = 20 + k * 8 + j
                let side: Double = j.isMultiple(of: 2) ? 1 : -1
                spray.leaves.append(leaf(on: shoot, at: u, side: side, lean: 0.85 + 0.2 * wobble(n, 2),
                                         droop: 0.36 + 0.12 * wobble(n, 3),
                                         length: (27 - 8 * u) * scale * (1 + 0.12 * wobble(n, 1)),
                                         breadth: side * (j == 2 ? 0.6 : 0.86 + 0.1 * wobble(n, 5))))
            }
            spray.leaves.append(leaf(on: shoot, at: 1, side: 1, lean: 0.12, droop: 0.22,
                                     length: (17 - 2.5 * Double(k)) * scale, breadth: 0.8))
            limbs.append(Limb(spray: spray, pivot: root))
        }
        return limbs
    }

    /// The bough as one spray: every limb of `boughLimbs` together.
    static func bough(width w: Double, height h: Double) -> Spray {
        boughLimbs(width: w, height: h).reduce(Spray()) { $0.adding($1.spray) }
    }

    /// How far a frond rises from a card's bottom-leading corner, up and across.
    static func frondReach(width w: Double, height h: Double) -> (up: Double, across: Double) {
        let up = min(max(h, 0) * 0.48, max(w, 0) * 0.44, 170)
        return (up, up * 0.74)
    }

    /// A fern rising into a `width` × `height` card from beyond its bottom-leading corner, in the limbs that sway on
    /// their own: first the frond, its stalk arching up and over toward the middle, its leaflets in pairs (each a
    /// little ahead of its partner) — short at its foot, longest a third of the way up, tapering to a single leaflet at
    /// its tip, all swept toward it; then a young frond beside its foot, still curled into a fiddlehead under the arch,
    /// its first leaflets just showing. It keeps within `frondReach` of its corner.
    static func frondLimbs(width w: Double, height h: Double) -> [Limb] {
        let (up, across) = frondReach(width: w, height: h)
        guard up > 24 else { return [] }
        let scale = up / 130
        let foot = Point(-8, h + 8)
        let rachis = VineGeometry.track([
            Cubic(start: foot, control1: Point(across * 0.04, h - up * 0.58),
                  control2: Point(across * 0.44, h - up * 1.02), end: Point(across * 0.96, h - up * 0.84)),
        ], samplesEach: 48)
        var frond = Spray()
        frond.curl = max(0.7, 0.9 * scale)
        frond.stems.append(Stem(track: rachis, base: 2.3 * scale + 0.5, tip: 0.35))
        let pairs = 13
        for i in 0 ..< pairs {
            let at = 0.15 + 0.8 * Double(i) / Double(pairs - 1)
            let grown = at < 0.34 ? 0.5 + 0.5 * (at - 0.15) / 0.19 : 1 - 0.84 * pow((at - 0.34) / 0.61, 1.25)
            for side in [1.0, -1.0] {
                let n = i * 2 + (side > 0 ? 0 : 1)
                frond.leaves.append(leaf(on: rachis, at: min(at + (side > 0 ? 0 : 0.018), 0.99), side: side,
                                         lean: 1.08 - 0.42 * at + 0.06 * wobble(n, 2), droop: 0.04,
                                         length: 31 * scale * grown * (1 + 0.06 * wobble(n, 1)),
                                         breadth: side * (0.4 + 0.04 * wobble(n, 5))))
            }
        }
        frond.leaves.append(leaf(on: rachis, at: 1, side: 1, lean: 0, droop: 0, length: 8 * scale, breadth: 0.45))

        // the fiddlehead: a short stalk up under the arch, rolled into a coil at its top
        let root = Point(across * 0.36, h + 8)
        let stalk = VineGeometry.track([
            Cubic(start: root, control1: root + Point(across * 0.02, -up * 0.2),
                  control2: Point(across * 0.5, h - up * 0.32), end: Point(across * 0.44, h - up * 0.42)),
        ], samplesEach: 24)
        let coil = crozier(from: stalk.point(at: 1), direction: stalk.tangent(at: 1), side: -1, radius: up * 0.075,
                           turns: 1.6)
        var young = Spray()
        young.curl = frond.curl
        young.stems.append(Stem(track: Track(points: stalk.points + coil.dropFirst()), base: 2.3 * scale + 0.5,
                                tip: 1.2 * scale + 0.4))
        for (j, u) in [0.66, 0.8, 0.92].enumerated() {
            let side: Double = j.isMultiple(of: 2) ? 1 : -1
            young.leaves.append(leaf(on: stalk, at: u, side: side, lean: 0.7, droop: 0, length: (7 - 1.5 * Double(j)) * scale,
                                     breadth: side * 0.5))
        }
        return [Limb(spray: frond, pivot: foot), Limb(spray: young, pivot: root)]
    }

    /// A fiddlehead's coil: on from `base` along `direction`, rolling toward `side` (1 the way the clock's hands go on
    /// screen, -1 the other) `turns` times round, from `radius` in to a little over a quarter of it — a coil wound
    /// tight, where a tendril's curl only tightens at its very end.
    static func crozier(from base: Point, direction: Point, side: Double, radius: Double, turns: Double,
                        samples: Int = 40) -> [Point] {
        let d = direction.unit
        let inward = side > 0 ? Point(-d.y, d.x) : Point(d.y, -d.x)
        let centre = base + inward * radius
        let start = inward * -1
        let sweep = 2 * Double.pi * max(turns, 0)
        return (0 ... max(samples, 4)).map { i in
            let u = Double(i) / Double(max(samples, 4))
            let a = side * sweep * u
            let r = radius * (1 - 0.72 * u)
            return centre + Point(start.x * cos(a) - start.y * sin(a), start.x * sin(a) + start.y * cos(a)) * r
        }
    }

    /// The fern as one spray: every limb of `frondLimbs` together.
    static func frond(width w: Double, height h: Double) -> Spray {
        frondLimbs(width: w, height: h).reduce(Spray()) { $0.adding($1.spray) }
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
        spray.curl = max(0.8, size * 0.15)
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
                     tendrils: lead.tendrils + trail.tendrils, curl: lead.curl, buds: lead.buds + trail.buds)
    }
}
