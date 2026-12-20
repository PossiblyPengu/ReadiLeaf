import Foundation

/// The shapes of the app's one plant — the vine that wraps a book's foot, grows along a bar and up a day's shoot,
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

    /// A place a cover's vine goes round behind the book, as shares of its track: at `from` it leaves the board over
    /// the bottom edge, at `under` it is under the book's foot, at `over` it comes back under the foot, and at `to` it
    /// is over the edge on the board again. Between `under` and `over` it is behind the book: hidden but where it hangs
    /// below the edge.
    struct Wrap: Equatable {
        let from: Double
        let under: Double
        let over: Double
        let to: Double
    }

    /// The line a cover's vine runs along a book's foot, wrapping it: from the spine, where it comes round from behind
    /// the book, along the board a little above the edge at `edge`, then over the book's bottom (`bottom`) and under
    /// its foot, `under` below it at the lowest, round behind the book and back under the foot and up over the edge in
    /// front further along, and on to near the fore-edge — twice on a cover, once on a thumbnail. Seen from the front,
    /// the strand going under slants down one way and the strand coming back from behind slants up the other, as a
    /// vine coiled round a thing does; up to `rise` onto the board between.
    static func coverTrack(width: Double, edge: Double, bottom: Double, rise: Double, under: Double,
                           narrow: Bool) -> (track: Track, wraps: [Wrap]) {
        func p(_ x: Double, _ lift: Double) -> Point { Point(width * x, edge - rise * lift) }
        func low(_ x: Double) -> Point { Point(width * x, bottom + under) }
        // a wrap's steps, as shares of the width: as long as the drop from the board to under the foot is deep, so
        // each strand slants across the edge as a coil's does
        let k = (rise + under) / max(width, 1)
        let span = 4.3 * k
        /// Round behind the book, from `x` on the board: down over the edge to the foot, up behind it, along behind,
        /// down behind it to the foot again and up over the edge in front.
        func wrap(at x: Double) -> [Cubic] {
            [Cubic(start: p(x, 0.6), control1: p(x + 0.35 * k, 1.1), control2: low(x + 0.55 * k), end: low(x + 0.9 * k)),
             Cubic(start: low(x + 0.9 * k), control1: low(x + 1.2 * k),
                   control2: Point(width * (x + 1.5 * k), bottom + under * 0.2), end: p(x + 1.8 * k, 1.0)),
             Cubic(start: p(x + 1.8 * k, 1.0), control1: p(x + 2.0 * k, 1.4), control2: p(x + 2.3 * k, 1.4),
                   end: p(x + 2.5 * k, 1.0)),
             Cubic(start: p(x + 2.5 * k, 1.0), control1: Point(width * (x + 2.8 * k), bottom + under * 0.2),
                   control2: low(x + 3.1 * k), end: low(x + 3.4 * k)),
             Cubic(start: low(x + 3.4 * k), control1: low(x + 3.75 * k), control2: p(x + 3.9 * k, 1.2),
                   end: p(x + span, 0.7))]
        }
        let curves: [Cubic]
        let at: [Double]
        if narrow {
            let x = 0.34
            at = [x]
            curves = [Cubic(start: p(0, 0.5), control1: p(x / 3, 1.0), control2: p(x * 2 / 3, -0.2), end: p(x, 0.6))]
                + wrap(at: x)
                + [Cubic(start: p(x + span, 0.7), control1: p(x + span + 0.1, 0.1), control2: p(0.82, 1.2),
                         end: p(0.93, 0.5))]
        } else {
            // two wraps, with the board between shared out evenly
            let run = (0.93 - 2 * span) / 3
            let x1 = run, x2 = 2 * run + span
            at = [x1, x2]
            curves = [Cubic(start: p(0, 0.5), control1: p(x1 / 3, 1.0), control2: p(x1 * 2 / 3, -0.2), end: p(x1, 0.6))]
                + wrap(at: x1)
                + [Cubic(start: p(x1 + span, 0.7), control1: p(x1 + span + run * 0.35, 0.1),
                         control2: p(x2 - run * 0.35, 1.2), end: p(x2, 0.6))]
                + wrap(at: x2)
                + [Cubic(start: p(x2 + span, 0.7), control1: p(x2 + span + run * 0.35, 0.1),
                         control2: p(0.93 - run * 0.3, 1.0), end: p(0.93, 0.5))]
        }
        let track = track(curves)
        /// The share of the track at a point it passes through.
        func share(of q: Point) -> Double {
            guard track.total > 0, let i = track.points.indices.min(by: {
                track.points[$0].distance(to: q) < track.points[$1].distance(to: q)
            }) else { return 0 }
            return track.lengths[i] / track.total
        }
        return (track, at.map { x in
            let under = share(of: low(x + 0.9 * k)), over = share(of: low(x + 3.4 * k))
            // where it crosses the edge on the way down to the foot, and back up from it
            let shares = track.lengths.map { $0 / max(track.total, 1e-9) }
            let from = track.points.indices.last { shares[$0] <= under && track.points[$0].y <= bottom }
            let to = track.points.indices.first { shares[$0] >= over && track.points[$0].y <= bottom }
            return Wrap(from: from.map { shares[$0] } ?? under, under: under, over: over, to: to.map { shares[$0] } ?? over)
        })
    }

    /// Where a cover's vine grows, and how big, on a cover `width` by `height`: the one place for its numbers, so the
    /// checks can hold the whole plant — stem, leaves, the young shoot at its tip, tendrils and bloom — to the book's
    /// foot. It wraps the book's foot, rooted at the spine: along the board just above the edge, leaves reaching up
    /// over the board and trailing down over the edge, tendrils curling up to grip the board, and round behind the
    /// book and back (`coverTrack`). All of it keeps to the cover's last tenth or so, past the edge by no more than
    /// `overhang`. A reader's place is a share of the vine on the board: the ways round the book take none of it.
    struct CoverLayout {
        let width: Double
        let height: Double
        /// A thumbnail's vine: fewer leaves, one tendril, and once round the book.
        let narrow: Bool
        let stemBase: Double
        let stemTip: Double
        /// The rim drawn round the stem; half of it lies outside it.
        let edge: Double
        /// A full-grown leaf's length, before its own variation.
        let leafLength: Double
        /// The line the stem keeps to on the board (a hair above the book's bottom edge, so most of the stem is on the
        /// board), how far it wanders up from it, and how far below the book's bottom it goes where it passes under.
        let foot: Double
        let rise: Double
        let under: Double
        /// The most the plant reaches past the book's bottom edge: where it passes under the book, a leaf hanging over
        /// the edge. The cover is drawn this much taller, and what is under a cover leaves this much room.
        let overhang: Double
        let track: Track
        /// The places it goes round behind the book, in order.
        let wraps: [Wrap]
        /// Where leaves grow, as shares of the track: along the front, clear of where it passes under the book.
        let nodes: [Double]
        /// Where tendrils leave the stem, as shares of the track, each once the tip is a little past it.
        let tendrils: [Double]

        init(width: Double, height: Double) {
            self.width = width
            self.height = height
            narrow = width < 70
            stemBase = max(2.0, width * 0.03)
            stemTip = max(0.8, width * 0.009)
            edge = max(0.7, stemBase * 0.32)
            leafLength = max(6, width * 0.10) * 1.1
            foot = height - stemBase * 0.25
            rise = max(1.6, width * 0.026)
            overhang = min(6, max(4.4, width * 0.052))
            under = max(1.2, overhang - stemBase * 0.5 - edge * 0.5 - 0.15)
            let laid = VineGeometry.coverTrack(width: width, edge: foot, bottom: height, rise: rise, under: under,
                                               narrow: narrow)
            track = laid.track
            wraps = laid.wraps
            // leaves evenly along the vine that shows, none where it passes under the book
            let total = max(laid.track.total, 1e-9), clear = (rise + under) * 1.2 / total
            let hidden = laid.wraps.reduce(0) { $0 + $1.to - $1.from }
            func share(_ progress: Double) -> Double {
                var s = progress * (1 - hidden)
                for w in laid.wraps where s > w.from { s += w.to - w.from }
                return min(s, 1)
            }
            let count = narrow ? 9 : 18
            nodes = (0 ..< count).map { share(0.03 + 0.92 * Double($0) / Double(count - 1)) }
                .filter { s in !laid.wraps.contains { s > $0.from - clear && s < $0.to + clear } }
            func share(atX x: Double) -> Double {
                let i = laid.track.points.firstIndex { $0.x >= width * x } ?? 0
                return laid.track.lengths[i] / total
            }
            tendrils = narrow ? [share(atX: 0.72)] : [share(atX: 0.12), share(atX: 0.5)]
        }

        /// No two leaves quite the same size or angle: a vine, not a pattern.
        private static let vary = [1.0, 0.9, 1.08, 0.94, 1.02, 0.88, 1.05, 0.92]

        /// The share of the track a reader `progress` through the book has grown it to: progress is measured out along
        /// the vine on the board, and a way round the book — over the edge, under the foot, behind and back — is passed
        /// in a step, so the tip is always on the board.
        func share(_ progress: Double) -> Double {
            let p = min(max(progress.isFinite ? progress : 0, 0), 1)
            var s = p * (1 - wraps.reduce(0) { $0 + $1.to - $1.from })
            for w in wraps where s > w.from { s += w.to - w.from }
            return min(s, 1)
        }

        /// The stem grown to `progress`, in parts: those in front of the book and those behind it, root to tip.
        func parts(progress: Double) -> [(from: Double, to: Double, behind: Bool)] {
            let end = share(progress)
            var out: [(from: Double, to: Double, behind: Bool)] = []
            var at = 0.0
            for w in wraps {
                guard at < end else { break }
                out.append((at, min(w.under, end), false))
                if end > w.under { out.append((w.under, min(w.over, end), true)) }
                at = w.over
            }
            if at < end { out.append((at, end, false)) }
            return out.filter { $0.to > $0.from }
        }

        /// The leaves a stem grown to `progress` wears, each with its length: up over the board and trailing over the
        /// edge by turns (`edgeLeaves`).
        func leaves(progress: Double) -> [(leaf: Leaf, length: Double)] {
            VineGeometry.edgeLeaves(on: track, nodes: nodes, progress: share(progress), maturity: 0.14)
                .enumerated().map { i, leaf in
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
            let s = share(progress), t = track.tangent(at: s)
            return (track.point(at: s), t * cos(0.32) + t.upward * sin(0.32))
        }

        /// The length of the young leaves at the tip.
        var shootLength: Double { leafLength * 0.42 }

        /// The tendrils a stem grown to `progress` has put out: each up and forward onto the board from where it leaves
        /// the stem, curling over to grip it, once the tip is a little past.
        func tendrils(progress: Double) -> [[Point]] {
            let s = share(progress)
            return tendrils.filter { s >= $0 + 0.04 }.map { at in
                let t = track.tangent(at: at)
                let out = t * cos(1.15) + t.upward * sin(1.15)
                return VineGeometry.tendril(from: track.point(at: at), direction: out, curlSide: 1,
                                            length: width * 0.14, turns: 1.2)
            }
        }

        /// The seeds of the way still to go from `progress`, on to near the fore-edge: on the board only.
        func seeds(progress: Double) -> [Point] {
            let spacing = max(3.4, width * 0.034), total = max(track.total, 1e-9)
            let start = share(progress) * total
            guard track.total - start > spacing else { return [] }
            var out: [Point] = []
            var s = start + spacing
            while s <= track.total - spacing * 0.3 {
                let at = s / total
                // on the board: none where the way goes round the book, nor at the lip where it goes over the edge
                let lip = spacing * 0.8 / total
                if !wraps.contains(where: { at > $0.from - lip && at < $0.to + lip }) {
                    out.append(track.point(atLength: s))
                }
                s += spacing
            }
            return out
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
