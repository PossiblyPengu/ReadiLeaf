import Foundation

/// The shapes of the app's one plant — the vine along a book's foot, its arms wrapped round it, along a bar, up a day's shoot,
/// and the leaf it wears everywhere — as numbers. `Design/Botany.swift` draws them; nothing here knows about SwiftUI, so the
/// Linux checks hold the plant to its shape: a stem that thins toward its tip, leaves set by length along it and young
/// where it is still growing, tendrils that curl, and one leaf outline every leaf in the app is drawn from.
enum VineGeometry {
    struct Point: Equatable {
        var x: Double
        var y: Double

        init(_ x: Double, _ y: Double) {
            self.x = x
            self.y = y
        }

        static func + (a: Point, b: Point) -> Point { Point(a.x + b.x, a.y + b.y) }
        static func - (a: Point, b: Point) -> Point { Point(a.x - b.x, a.y - b.y) }
        static func * (a: Point, k: Double) -> Point { Point(a.x * k, a.y * k) }
        var length: Double { (x * x + y * y).squareRoot() }
        func distance(to other: Point) -> Double { (self - other).length }
        /// This direction turned a quarter toward the top of the screen when it runs left to right (y grows down).
        var upward: Point { Point(y, -x) }
        var unit: Point {
            let l = length
            return l > 1e-9 ? Point(x / l, y / l) : Point(1, 0)
        }
    }

    /// One cubic Bézier: where a piece of stem starts, its two pulls, where it ends.
    struct Cubic: Equatable {
        var start: Point
        var control1: Point
        var control2: Point
        var end: Point

        func point(_ t: Double) -> Point {
            let u = 1 - t
            let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
            return Point(a * start.x + b * control1.x + c * control2.x + d * end.x,
                         a * start.y + b * control1.y + c * control2.y + d * end.y)
        }
    }

    /// A stem's line, sampled: the points along it and how far along it each one is. Every place on a stem is asked for
    /// by its share of the *length* — what a stem grown to 40% has covered — never by a curve's own parameter, which runs
    /// fast on the flat and slow round a bend and so bunches leaves.
    struct Track: Equatable {
        let points: [Point]
        /// The length run from the first point to each one: `lengths[0]` is 0, the last the whole length.
        let lengths: [Double]

        init(points: [Point]) {
            var kept: [Point] = []
            for p in points where p.x.isFinite && p.y.isFinite {
                if let last = kept.last, last.distance(to: p) < 1e-6 { continue }
                kept.append(p)
            }
            if kept.isEmpty { kept = [Point(0, 0)] }
            var run: [Double] = [0]
            for i in kept.indices.dropFirst() { run.append(run[i - 1] + kept[i - 1].distance(to: kept[i])) }
            self.points = kept
            lengths = run
        }

        var total: Double { lengths.last ?? 0 }

        /// The point a share of the way along by length, 0…1 (held to the ends).
        func point(at share: Double) -> Point { point(atLength: clampShare(share) * total) }

        /// The share of the way along, by length, at which the track comes nearest `p`.
        func share(nearest p: Point) -> Double {
            guard let i = points.indices.min(by: { points[$0].distance(to: p) < points[$1].distance(to: p) }) else {
                return 0
            }
            return lengths[i] / max(total, 1e-9)
        }

        /// Which way the stem runs there, as a unit direction.
        func tangent(at share: Double) -> Point {
            guard points.count > 1 else { return Point(1, 0) }
            let s = clampShare(share) * total
            let i = segment(containing: s)
            return (points[i + 1] - points[i]).unit
        }

        func point(atLength s: Double) -> Point {
            guard points.count > 1 else { return points[0] }
            let s = min(max(s.isFinite ? s : 0, 0), total)
            let i = segment(containing: s)
            let span = lengths[i + 1] - lengths[i]
            let t = span > 1e-9 ? (s - lengths[i]) / span : 0
            return points[i] + (points[i + 1] - points[i]) * t
        }

        /// The stem from its root to a share of its length: every sampled point before it and the exact point there.
        func grown(to share: Double) -> [Point] {
            let s = clampShare(share) * total
            guard points.count > 1, s > 0 else { return [points[0]] }
            var out: [Point] = []
            for (i, p) in points.enumerated() where lengths[i] < s { out.append(p) }
            out.append(point(atLength: s))
            return out
        }

        /// The index of the segment that holds the length `s`: the last whose start is at or before it.
        private func segment(containing s: Double) -> Int {
            var lo = 0, hi = points.count - 2
            while lo < hi {
                let mid = (lo + hi + 1) / 2
                if lengths[mid] <= s { lo = mid } else { hi = mid - 1 }
            }
            return max(0, min(lo, points.count - 2))
        }

        private func clampShare(_ share: Double) -> Double { min(max(share.isFinite ? share : 0, 0), 1) }
    }

    /// A chain of cubics sampled into one track.
    static func track(_ curves: [Cubic], samplesEach: Int = 28) -> Track {
        guard let first = curves.first else { return Track(points: []) }
        var points = [first.start]
        let n = max(samplesEach, 2)
        for curve in curves {
            for i in 1 ... n { points.append(curve.point(Double(i) / Double(n))) }
        }
        return Track(points: points)
    }

    /// The line a cover's vine runs along the book's bottom edge, at `edge`: from the spine, where it comes round from
    /// behind the book, to near the fore-edge, wandering a little above the edge and a little over it as a creeper does
    /// along a ledge — up to `rise` onto the board and down to the edge, `dip` at most past it.
    static func coverTrack(width: Double, edge: Double, rise: Double, dip: Double) -> Track {
        func p(_ x: Double, _ lift: Double) -> Point { Point(width * x, edge - (lift >= 0 ? rise * lift : dip * lift)) }
        return track([
            Cubic(start: p(0.0, 0.25), control1: p(0.13, 1.0), control2: p(0.25, -2.0), end: p(0.4, 0.2)),
            Cubic(start: p(0.4, 0.2), control1: p(0.55, 1.0), control2: p(0.68, -2.0), end: p(0.8, 0.3)),
            Cubic(start: p(0.8, 0.3), control1: p(0.86, 0.9), control2: p(0.9, 0.0), end: p(0.93, 0.5)),
        ])
    }

    /// An arm a cover's vine puts out to wrap the book (`BookBlock`): from the stem at `at` (a share of it), forward and
    /// down as a shoot branches, over the board's bottom edge at `over` (a share of its own track), back across the foot
    /// — slanting forward as far as this one does — and round the foot's back edge at `round`, up behind the book,
    /// where the book hides it but for its bend. No two are alike.
    struct Arm {
        let at: Double
        let track: Track
        let over: Double
        let round: Double
        /// How thick it is where it leaves the stem.
        let base: Double
        /// Where along its own track it carries a small leaf, if it does.
        let leaf: Double?
    }

    /// Where a cover's vine grows, and how big, on a cover `width` by `height`: the one place for its numbers, so the
    /// checks can hold the whole plant — stem, leaves, arms, the young shoot at its tip, tendrils and bloom — to the
    /// book. It is one stem along the foot of the front board, rooted at the spine and lying on the board just above
    /// its bottom edge, with leaves reaching up over the board and trailing toward the edge by turns, tendrils curling
    /// up to grip the board, and every so often an arm wrapped round the book's foot (`Arm`), across the foot the book
    /// shows (`BookBlock`). All of it keeps to the board's last tenth or so and the foot, past the foot by no more than
    /// an arm's bend.
    struct CoverLayout {
        let width: Double
        let height: Double
        /// The book the vine grows on.
        let block: BookBlock
        /// A thumbnail's vine: fewer leaves, one tendril and two arms.
        let narrow: Bool
        let stemBase: Double
        let stemTip: Double
        /// The rim drawn round the stem; half of it lies outside it.
        let edge: Double
        /// A full-grown leaf's length, before its own variation.
        let leafLength: Double
        /// The line the stem keeps to (on the board just above the book's bottom edge, its lower side on the edge at
        /// the lowest), and how far it wanders up from it and down toward the edge.
        let foot: Double
        let rise: Double
        let dip: Double
        /// An arm: as wide where it leaves the stem (the thickest of them) and at its tip, and the rim round it.
        let armBase: Double
        let armTip: Double
        let armEdge: Double
        /// The most the plant reaches past the front board's bottom edge: the foot, and an arm's bend round its back
        /// edge. The cover is drawn this much taller, and what is under a cover leaves this much room.
        let overhang: Double
        let track: Track
        let nodes: [Double]
        /// Where tendrils leave the stem, each once the tip is a little past it.
        let tendrils: [Double]
        /// The arms wrapped round the book's foot, root to tip, each put out between two leaves.
        let arms: [Arm]

        init(width: Double, height: Double) {
            self.width = width
            self.height = height
            let block = BookBlock(width: width, height: height)
            self.block = block
            narrow = width < 70
            stemBase = max(2.0, width * 0.03)
            stemTip = max(0.8, width * 0.009)
            edge = max(0.7, stemBase * 0.32)
            leafLength = max(6, width * 0.10) * 1.1
            rise = max(1.6, width * 0.026)
            dip = max(0.5, width * 0.009)
            // the stem's lower side comes down to the edge where it wanders lowest
            foot = height - stemBase * 0.25 - dip * 0.6 - 0.4
            armBase = min(2.0, max(1.1, stemBase * 0.5))
            armTip = max(0.55, stemTip * 0.65)
            armEdge = max(0.7, armBase * 0.32)
            let track = VineGeometry.coverTrack(width: width, edge: foot, rise: rise, dip: dip)
            self.track = track
            nodes = narrow ? [0.1, 0.27, 0.44, 0.61, 0.78, 0.92]
                : [0.05, 0.14, 0.23, 0.32, 0.41, 0.5, 0.59, 0.68, 0.77, 0.86, 0.94]
            tendrils = narrow ? [0.52] : [0.28, 0.63]
            let armBase = self.armBase, height = self.height, thin = narrow
            let thick = width * BookBlock.thickness, back = block.depth
            arms = (narrow ? [0.36, 0.7] : [0.19, 0.445, 0.73]).enumerated().map { i, at in
                // no two alike: each reaches its own way, crosses the foot at its own slant and is as thick as it is
                let shape = Self.armShapes[(thin ? i + 1 : i) % Self.armShapes.count]
                let base = armBase * shape.thickness
                let from = track.point(at: at), t = track.tangent(at: at)
                let drop = height - from.y
                // off the stem forward and down, as a shoot branches, and over the board's bottom edge a little ahead
                let out = t * cos(shape.lean) - t.upward * sin(shape.lean)
                let edgeAt = Point(from.x + (drop + base * 3.2) * shape.reach, height)
                // back across the foot to its back edge, slanting forward
                let behind = block.onFoot(along: edgeAt.x + thick * shape.slant, back: 1)
                let across = (behind - edgeAt).unit
                // over the edge it turns from down the board to back along the foot: one bend, not a corner
                let turning = (across + Point(0, 1)).unit
                let reach = edgeAt.x - from.x, span = behind.distance(to: edgeAt)
                // round the back edge as tight as it holds, and up behind the book
                let bend = max(base * 0.9, 0.8)
                let arm = VineGeometry.track([
                    Cubic(start: from, control1: from + out * (reach * 0.5),
                          control2: edgeAt - turning * min(drop * 0.9 + base * 1.2, reach * 0.45), end: edgeAt),
                    Cubic(start: edgeAt, control1: edgeAt + turning * (span * 0.3),
                          control2: behind - across * (span * 0.3), end: behind),
                    Cubic(start: behind, control1: behind + across * bend,
                          control2: behind + Point(across.x * bend * 1.3 + 0.15, -bend * 0.5),
                          end: behind + Point(across.x * bend * 1.5 + 0.3, -(back.y * 0.5 + bend * 2))),
                ], samplesEach: 20)
                let over = arm.share(nearest: edgeAt), round = arm.share(nearest: behind)
                return Arm(at: at, track: arm, over: over, round: round, base: base,
                           leaf: shape.leaf ? over * 0.5 : nil)
            }
            // the foot, and how far the lowest arm's bend hangs past its back edge
            let bends = arms.map { arm in (arm.track.points.map(\.y).max() ?? height) + arm.base * 0.5 }
            overhang = max(back.y, (bends.max() ?? height) - height) + armEdge * 0.5 + 0.25
        }

        /// How the arms differ, one to the next: how far forward each reaches before it goes over the edge, how far
        /// forward it slants across the foot (a share of the book's thickness), how thick it is, how far down it leans
        /// as it leaves the stem, and whether it carries a leaf.
        private static let armShapes: [(reach: Double, slant: Double, thickness: Double, lean: Double, leaf: Bool)] = [
            (1.0, 0.3, 1.0, 0.35, true), (0.75, 0.12, 0.82, 0.6, false), (1.3, 0.45, 0.92, 0.3, true),
        ]

        /// The small leaves the arms of a stem grown to `progress` carry, each where it grows on its arm, the way it
        /// points (forward and up off the arm, onto the board), its length, and whether it is still young.
        func armLeaves(progress: Double) -> [(point: Point, angle: Double, length: Double, young: Bool)] {
            arms(progress: progress).compactMap { arm, grown in
                guard let at = arm.leaf, grown > at else { return nil }
                let t = arm.track.tangent(at: at)
                let axis = t * cos(1.25) + t.upward * sin(1.25)
                let age = min(max((grown - at) / 0.45, 0), 1)
                let size = 0.38 + 0.62 * age
                return (arm.track.point(at: at), atan2(axis.y, axis.x), leafLength * 0.46 * size, age < 0.55)
            }
        }

        /// How far each arm has grown on a stem grown to `progress`, as a share of its own track: put out once the tip
        /// has passed it, and full grown a little further on.
        func arms(progress: Double) -> [(arm: Arm, grown: Double)] {
            let p = min(max(progress.isFinite ? progress : 0, 0), 1)
            return arms.compactMap { arm in
                let grown = min(max((p - arm.at) / (narrow ? 0.16 : 0.12), 0), 1)
                return grown > 0 ? (arm, grown) : nil
            }
        }

        /// No two leaves quite the same size or angle: a vine, not a pattern.
        private static let vary = [1.0, 0.9, 1.08, 0.94, 1.02, 0.88, 1.05, 0.92]

        /// The leaves a stem grown to `progress` wears, each with its length: up over the board and trailing over the
        /// edge by turns (`edgeLeaves`).
        func leaves(progress: Double) -> [(leaf: Leaf, length: Double)] {
            VineGeometry.edgeLeaves(on: track, nodes: nodes, progress: progress).enumerated().map { i, leaf in
                let k = Self.vary[i % Self.vary.count]
                // a trailing leaf varies in size only: turned further it would hang lower
                let turn = leaf.side > 0 ? -(k - 1) * 0.8 : 0
                let turned = Leaf(at: leaf.at, point: leaf.point, angle: leaf.angle + turn, size: leaf.size,
                                  side: leaf.side)
                return (turned, leafLength * leaf.size * (leaf.side > 0 ? k : min(k, 1)))
            }
        }

        /// Where the stem's growing tip is and the way its young leaves point: along the stem, lifted a little so the
        /// lower of the pair keeps to the edge.
        func tip(progress: Double) -> (point: Point, heading: Point) {
            let t = track.tangent(at: progress)
            return (track.point(at: progress), t * cos(0.32) + t.upward * sin(0.32))
        }

        /// The length of the young leaves at the tip.
        var shootLength: Double { leafLength * 0.42 }

        /// Where a tendril leaves the stem at `share` and the way it sets off: up and forward onto the board, curling
        /// over to grip it.
        func tendril(at share: Double) -> [Point] {
            let t = track.tangent(at: share)
            let out = t * cos(1.15) + t.upward * sin(1.15)
            return VineGeometry.tendril(from: track.point(at: share), direction: out, curlSide: 1,
                                        length: width * 0.14, turns: 1.2)
        }

        /// A finished book's bloom: at the stem's end, on the board.
        var bloom: (centre: Point, size: Double) {
            let end = track.point(at: 1), size = max(12, width * 0.12)
            return (Point(min(end.x - size * 0.2, width - size * 0.55), min(end.y - size * 0.25, height - size * 0.5)),
                    size)
        }
    }

    /// The line a bar's vine follows: across `width` at `midY`, inset at both ends, rising and falling by `amplitude`
    /// once every `wavelength` points — enough to be a stem, never a wobble that reads as a fault.
    static func barTrack(width: Double, midY: Double, inset: Double, amplitude: Double, wavelength: Double) -> Track {
        let start = inset, end = max(width - inset, inset + 1)
        let samples = max(Int((end - start) / 2.5), 8)
        let points = (0 ... samples).map { i -> Point in
            let x = start + (end - start) * Double(i) / Double(samples)
            return Point(x, midY + amplitude * sin(2 * Double.pi * (x - start) / max(wavelength, 1)))
        }
        return Track(points: points)
    }

    /// A leaf of a bar's vine, as it is drawn: where its stalk meets the stem, the way its blade points, its length,
    /// how broad it shows (under 1, turned a little from the eye), and whether it has only just opened.
    struct BarLeaf: Equatable {
        let point: Point
        let angle: Double
        let length: Double
        let breadth: Double
        let young: Bool
    }

    /// A flower on a bar's vine at one of its marks: where its heart is, how big it is open, and how far open, 0 a
    /// closed bud still ahead of the tip to 1 full blown.
    struct Blossom: Equatable {
        let centre: Point
        let size: Double
        let open: Double
    }

    /// A bar's vine, laid out (`PTVineBar`, the player's bar): one stem along the middle of a strip `width` by
    /// `height`, rising and falling a little; a leaf at every node it has passed, by turns above it and below, and no
    /// two alike — each a little longer or shorter, leaning a little more or less, now and then one turned half from
    /// the eye — with a small leaflet opposite every third; a tendril curling off between two leaves every third gap;
    /// a bud at each of its `marks` still to come that opens into a blossom once the stem has grown past it (a
    /// quarter of the way; a chapter's start); its young tip and the tendril it feels ahead with; and the seeds of the
    /// way still to go, on the fine thread it will climb. All of it keeps to the strip.
    struct BarLayout: Equatable {
        let width: Double
        let height: Double
        let track: Track
        /// Where the leaves grow, as shares of the track.
        let nodes: [Double]
        /// Where the stem puts out a tendril, as shares.
        let curls: [Double]
        /// Where a bud waits and a blossom opens, as shares: never two nearer than a blossom is wide.
        let marks: [Double]
        /// A full-grown leaf's length, before its own variation.
        let leafLength: Double
        let stemBase: Double
        let stemTip: Double
        /// A full-blown blossom's size.
        let blossomSize: Double
        /// How far on past its node the tip is before a leaf is full grown, as a share.
        let maturity: Double
        /// How far apart the seeds are.
        let seedSpacing: Double

        init(width: Double, height: Double, inset: Double = 3, leafLength: Double = 10, spacing: Double = 16,
             marks: [Double] = [0.25, 0.5, 0.75], blossomSize: Double = 10, stemBase: Double = 3.2,
             stemTip: Double = 1.3, amplitude: Double = 1.0, seedSpacing: Double = 5.2) {
            self.width = width
            self.height = height
            self.leafLength = leafLength
            self.stemBase = stemBase
            self.stemTip = stemTip
            self.blossomSize = blossomSize
            self.seedSpacing = seedSpacing
            let track = VineGeometry.barTrack(width: width, midY: height / 2, inset: inset, amplitude: amplitude,
                                              wavelength: 64)
            self.track = track
            let total = max(track.total, 1)
            let nodes = stride(from: 9.0, to: max(total - 6, 9), by: max(spacing, 4)).map { $0 / total }
            self.nodes = nodes
            // between two leaves, every third gap
            curls = nodes.indices.filter { $0 % 3 == 1 && $0 + 1 < nodes.count }.map { (nodes[$0] + nodes[$0 + 1]) / 2 }
            maturity = min(0.3, 40 / total)
            // clear of both ends, and of each other: a crowd of chapters keeps one blossom to each blossom's room
            var kept: [Double] = []
            for m in marks.filter({ $0.isFinite }).sorted() where m * total > blossomSize && (1 - m) * total > blossomSize {
                if let last = kept.last, (m - last) * total < blossomSize * 1.5 { continue }
                kept.append(m)
            }
            self.marks = kept
        }

        private static func clamp(_ p: Double) -> Double { min(max(p.isFinite ? p : 0, 0), 1) }

        /// Whether the stem has grown all the way.
        func done(_ progress: Double) -> Bool { Self.clamp(progress) >= 0.999 }

        /// The leaves a stem grown to `progress` wears: opened small as the tip passes each node and full grown
        /// `maturity` further on, so those just behind the tip are the young ones.
        func leaves(progress: Double) -> [BarLeaf] {
            let p = Self.clamp(progress)
            var out: [BarLeaf] = []
            for (i, at) in nodes.enumerated() where at <= p {
                let side: Double = i.isMultiple(of: 2) ? 1 : -1
                let age = min(max((p - at) / max(maturity, 1e-6), 0), 1)
                let grown = 0.38 + 0.62 * age
                let length = leafLength * grown * (1 + 0.12 * TrimGeometry.wobble(i, 31)) * (side < 0 ? 0.85 : 1)
                let lean = (side > 0 ? 0.72 : 0.55) + 0.1 * TrimGeometry.wobble(i, 32)
                let breadth = i % 5 == 3 ? 0.62 : 0.88 + 0.1 * TrimGeometry.wobble(i, 33)
                out.append(leaf(at: at, side: side, lean: lean, length: length, breadth: breadth, young: grown < 0.72))
                // every third wears a small leaflet opposite, once it has opened out a little
                if i % 3 == 1, age > 0.3 {
                    out.append(leaf(at: at, side: -side, lean: 0.78, length: length * 0.55 * (0.4 + 0.6 * age),
                                    breadth: 0.8, young: age < 0.6))
                }
            }
            return out
        }

        private func leaf(at: Double, side: Double, lean: Double, length: Double, breadth: Double,
                          young: Bool) -> BarLeaf {
            let t = track.tangent(at: at)
            let axis = t * cos(lean) + t.upward * (side * sin(lean))
            return BarLeaf(point: track.point(at: at), angle: atan2(axis.y, axis.x), length: length, breadth: breadth,
                           young: young)
        }

        /// The tendrils a stem grown to `progress` has put out: each a little after the tip passes it, longer as it
        /// ages, up and down by turns, curling back over the stem.
        func tendrils(progress: Double) -> [[Point]] {
            let p = Self.clamp(progress)
            return curls.enumerated().compactMap { k, at in
                let age = min(max((p - at) / max(maturity, 1e-6) - 0.15, 0), 1)
                guard age > 0 else { return nil }
                let side: Double = k.isMultiple(of: 2) ? 1 : -1
                let t = track.tangent(at: at)
                let out = t * cos(0.75) + t.upward * (side * sin(0.75))
                return VineGeometry.tendril(from: track.point(at: at), direction: out, curlSide: side,
                                            length: leafLength * (0.7 + 0.6 * age), turns: 0.8, samples: 24)
            }
        }

        /// A bud at each mark still to come, and a blossom at each the stem has grown past, opening as it grows on.
        /// It stands on the stem's upper side, on a stalk too short to see.
        func blossoms(progress: Double) -> [Blossom] {
            let p = Self.clamp(progress)
            return marks.map { m in
                let base = track.point(at: m)
                guard p >= m else { return Blossom(centre: base, size: blossomSize * 0.42, open: 0) }
                let open = min(max((p - m) / max(maturity * 0.8, 1e-6), 0), 1)
                let up = track.tangent(at: m).upward
                let size = blossomSize * (0.5 + 0.5 * open)
                return Blossom(centre: base + up * (stemBase * 0.5 + size * 0.22), size: size, open: open)
            }
        }

        /// The share of the way along at `x` across the strip: where a finger on it is, held to the ends.
        func share(atX x: Double) -> Double {
            let a = track.points.first?.x ?? 0, b = track.points.last?.x ?? 1
            return Self.clamp((x - a) / max(b - a, 1e-9))
        }

        /// The growing tip of a stem grown to `progress` and the way it runs there.
        func tip(progress: Double) -> (point: Point, heading: Point) {
            let p = Self.clamp(progress)
            return (track.point(at: p), track.tangent(at: p))
        }

        /// The young tendril the tip feels ahead with: forward and a little up, curling down, as long as the tip has
        /// grown for, up to half a leaf.
        func feeler(progress: Double) -> [Point] {
            let p = Self.clamp(progress)
            let reach = min(p * track.total / 30, 1) * leafLength * 0.75
            guard reach > 1.5, !done(p) else { return [] }
            let (from, t) = tip(progress: p)
            let out = t * cos(0.32) + t.upward * sin(0.32)
            return VineGeometry.tendril(from: from, direction: out, curlSide: 1, length: reach, turns: 0.9, samples: 16)
        }

        /// The seeds of the way still to go, clear of the buds waiting on it; none with no spacing.
        func seeds(progress: Double) -> [Point] {
            let p = Self.clamp(progress)
            guard seedSpacing > 0 else { return [] }
            let buds = marks.filter { $0 > p }.map { track.point(at: $0) }
            return VineGeometry.trail(on: track, from: p, spacing: seedSpacing).filter { s in
                buds.allSatisfy { s.distance(to: $0) > blossomSize * 0.5 }
            }
        }

        /// The thread the stem will climb, from its tip on to the end.
        func thread(progress: Double) -> [Point] {
            let p = Self.clamp(progress)
            guard !done(p) else { return [] }
            let from = p * track.total
            return [track.point(atLength: from)] + zip(track.points, track.lengths).filter { $0.1 > from }.map(\.0)
        }

        /// A finished stem's bloom: at its end.
        var bloom: (centre: Point, size: Double) {
            (track.point(at: 1) - Point(blossomSize * 0.4, 0), blossomSize * 1.55)
        }
    }

    /// The outline of a stem grown to `share` of its track: down one side from the root to the tip and back up the
    /// other, `base` wide at the root and narrowing to `tip` where it is still growing — an older stem is a thicker one.
    static func stemOutline(_ track: Track, to share: Double, base: Double, tip: Double) -> [Point] {
        stemBand(track, to: share, base: base, tip: tip, from: -0.5, to: 0.5)
    }

    /// A band along a stem grown to `share`, from `lo` to `hi` across it as it narrows (-0.5 its lower side, 0.5 its
    /// upper — the side `upward` turns toward, the side the light is on): the lit and the shaded sides of a round
    /// stem. The whole width is `stemOutline`.
    /// With `part`, only that stretch of it (shares of the track), as wide there as the whole stem is.
    static func stemBand(_ track: Track, to share: Double, base: Double, tip: Double, from lo: Double,
                         to hi: Double, part: (from: Double, to: Double)? = nil) -> [Point] {
        let grown = track.grown(to: share)
        guard grown.count > 1 else { return [] }
        var run: [Double] = [0]
        for i in 1 ..< grown.count { run.append(run[i - 1] + grown[i - 1].distance(to: grown[i])) }
        let total = max(run.last ?? 0, 1e-9)
        var line = grown, along = run
        if let part {
            let a = max(part.from, 0) * track.total, b = min(part.to * track.total, total)
            guard b > a + 1e-6 else { return [] }
            line = [track.point(atLength: a)]
            along = [a]
            for (i, p) in grown.enumerated() where run[i] > a + 1e-6 && run[i] < b - 1e-6 {
                line.append(p)
                along.append(run[i])
            }
            line.append(track.point(atLength: b))
            along.append(b)
        }
        var upper: [Point] = [], lower: [Point] = []
        for (i, p) in line.enumerated() {
            let a = line[max(i - 1, 0)], b = line[min(i + 1, line.count - 1)]
            let normal = (b - a).unit.upward
            let width = base + (tip - base) * pow(along[i] / total, 0.85)
            upper.append(p + normal * (width * hi))
            lower.append(p + normal * (width * lo))
        }
        return upper + lower.reversed()
    }

    /// A leaf on a stem: where its stalk meets the stem, the way its blade points (radians, screen-wise: 0 is to the
    /// right, a quarter turn is down), how big it has grown (0…1 of a full leaf), and which side of the stem it is on.
    struct Leaf: Equatable {
        let at: Double
        let point: Point
        let angle: Double
        let size: Double
        /// 1 for the side toward the top of the screen as the stem runs left to right, -1 for the other.
        let side: Double
    }

    /// The leaves a stem grown to `progress` wears: one at each node it has passed, on alternating sides, the first on
    /// `firstSide`. A leaf opens small as the tip passes its node and is full grown once the tip is `maturity` further
    /// on, so the leaves just behind the tip are always the young ones. Each leaf leans forward, `spread` radians off
    /// the stem toward its own side; the ones on the lower side (`-1`) are `lowerScale` the size and lean `lowerSpread`.
    /// A vine with an edge below it wears `edgeLeaves` instead.
    static func leaves(on track: Track, nodes: [Double], progress: Double, maturity: Double = 0.16,
                       spread: Double = 0.95, lowerSpread: Double = 0.7, lowerScale: Double = 0.8,
                       firstSide: Double = 1) -> [Leaf] {
        let progress = min(max(progress.isFinite ? progress : 0, 0), 1)
        var out: [Leaf] = []
        for (i, at) in nodes.enumerated() where at <= progress {
            let side = i.isMultiple(of: 2) ? firstSide : -firstSide
            let age = min(max((progress - at) / max(maturity, 1e-6), 0), 1)
            var size = 0.38 + 0.62 * age
            let tangent = track.tangent(at: at)
            let lean = side > 0 ? spread : lowerSpread
            if side < 0 { size *= lowerScale }
            let axis = tangent * cos(lean) + tangent.upward * (side * sin(lean))
            out.append(Leaf(at: at, point: track.point(at: at), angle: atan2(axis.y, axis.x), size: size, side: side))
        }
        return out
    }

    /// The leaves of a vine growing along an edge: one at each node it has passed, opened and aged as `leaves` does,
    /// by turns reaching up off the edge (`side` 1) and trailing down over it (`side` -1). The ones that reach up lean
    /// alternately `forward` radians off the stem and `upright`, the upright ones `uprightScale` the size; the trailing
    /// ones lie `hang` radians off the stem, `hangScale` the size, so they droop over the edge without hanging far.
    static func edgeLeaves(on track: Track, nodes: [Double], progress: Double, maturity: Double = 0.16,
                           forward: Double = 0.78, upright: Double = 1.3, uprightScale: Double = 0.9,
                           hang: Double = 0.3, hangScale: Double = 0.6) -> [Leaf] {
        let progress = min(max(progress.isFinite ? progress : 0, 0), 1)
        var out: [Leaf] = []
        for (i, at) in nodes.enumerated() where at <= progress {
            let trailing = !i.isMultiple(of: 2)
            let standing = i % 4 == 2
            let age = min(max((progress - at) / max(maturity, 1e-6), 0), 1)
            let size = (0.38 + 0.62 * age) * (trailing ? hangScale : standing ? uprightScale : 1)
            let tangent = track.tangent(at: at)
            let side: Double = trailing ? -1 : 1
            let lean = trailing ? hang : standing ? upright : forward
            let axis = tangent * cos(lean) + tangent.upward * (side * sin(lean))
            out.append(Leaf(at: at, point: track.point(at: at), angle: atan2(axis.y, axis.x), size: size, side: side))
        }
        return out
    }

    /// A tendril: out from `base` along `direction`, then curling toward `curlSide` (1 turns the way the clock's
    /// hands do on screen, -1 the other) tighter and tighter, `turns` times round, over `length` points.
    static func tendril(from base: Point, direction: Point, curlSide: Double, length: Double,
                        turns: Double = 1.4, samples: Int = 36) -> [Point] {
        let n = max(samples, 4)
        let step = max(length, 0) / Double(n)
        // the bend grows along it as the curl tightens: ∫ κ ds over the length is the whole turning
        let sweep = 2 * Double.pi * max(turns, 0)
        let peak = 2.5 * sweep / max(length, 1e-6)
        var heading = atan2(direction.y, direction.x)
        var p = base
        var out = [p]
        for i in 0 ..< n {
            let u = (Double(i) + 0.5) / Double(n)
            heading += curlSide * peak * pow(u, 1.5) * step
            p = p + Point(cos(heading), sin(heading)) * step
            out.append(p)
        }
        return out
    }

    /// The seeds of the way still to go: points along the track from `share` to its end, `spacing` apart by length.
    static func trail(on track: Track, from share: Double, spacing: Double) -> [Point] {
        let start = min(max(share.isFinite ? share : 0, 0), 1) * track.total
        guard spacing > 0.5, track.total - start > spacing else { return [] }
        var out: [Point] = []
        var s = start + spacing
        while s <= track.total - spacing * 0.3 {
            out.append(track.point(atLength: s))
            s += spacing
        }
        return out
    }

    // MARK: - The leaf

    /// The one leaf every leaf in the app is drawn from, lying along +x from its stalk at the origin, `length` long:
    /// a short stalk, then a blade fullest a third of the way along and drawn to a point, its upper half a little
    /// fuller than its lower and its midrib bowed toward it — a leaf, not a lozenge.
    struct LeafOutline: Equatable {
        /// Where the stalk meets the blade.
        let blade: Point
        let tip: Point
        /// The blade's two edges, root to tip: the upper (toward -y) and the lower.
        let upper: Cubic
        let lower: Cubic
        let midrib: Cubic
        /// A few side veins, each from the midrib out toward the edge, ahead of where it starts.
        let veins: [(from: Point, to: Point)]

        static func == (a: LeafOutline, b: LeafOutline) -> Bool {
            a.blade == b.blade && a.tip == b.tip && a.upper == b.upper && a.lower == b.lower && a.midrib == b.midrib
                && a.veins.count == b.veins.count
        }
    }

    static func leafOutline(length: Double) -> LeafOutline {
        let l = max(length, 0)
        let stalk = l * 0.16
        let blade = Point(stalk, 0)
        let tip = Point(l, -l * 0.05)
        let upper = Cubic(start: blade, control1: Point(stalk + l * 0.02, -l * 0.40),
                          control2: Point(stalk + l * 0.56, -l * 0.40), end: tip)
        let lower = Cubic(start: blade, control1: Point(stalk + l * 0.04, l * 0.31),
                          control2: Point(stalk + l * 0.60, l * 0.27), end: tip)
        let midrib = Cubic(start: blade, control1: Point(stalk + l * 0.30, -l * 0.03),
                           control2: Point(stalk + l * 0.60, -l * 0.07), end: Point(l * 0.94, -l * 0.055))
        let veins = [0.28, 0.48, 0.66].flatMap { u -> [(from: Point, to: Point)] in
            let m = midrib.point(u)
            let reach = l * 0.19 * (1.15 - u)
            return [(m, m + Point(reach * 0.95, -reach * 1.05)), (m, m + Point(reach * 0.95, reach * 0.85))]
        }
        return LeafOutline(blade: blade, tip: tip, upper: upper, lower: lower, midrib: midrib, veins: veins)
    }

    /// The widest the leaf's blade reaches either side of its axis, as a share of its length — what a layout leaves
    /// room for.
    static func leafHalfWidths(length: Double) -> (upper: Double, lower: Double) {
        let o = leafOutline(length: length)
        let samples = (0 ... 40).map { Double($0) / 40 }
        let up = samples.map { -o.upper.point($0).y }.max() ?? 0
        let down = samples.map { o.lower.point($0).y }.max() ?? 0
        return (up, down)
    }
}
