import Foundation

/// The shapes of the app's one plant — the vine that grows along a cover's foot, along a bar, up a day's shoot, and the
/// leaf it wears everywhere — as numbers. `Design/Botany.swift` draws them; nothing here knows about SwiftUI, so the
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

    /// The line a cover's vine follows along its foot: from just past the spine to near the fore-edge, two shallow bends
    /// inside a band `bandHeight` tall whose top is `top`.
    static func coverTrack(width: Double, top: Double, bandHeight: Double) -> Track {
        func p(_ x: Double, _ y: Double) -> Point { Point(width * x, top + bandHeight * y) }
        return track([
            Cubic(start: p(0.09, 0.70), control1: p(0.22, 0.20), control2: p(0.36, 0.95), end: p(0.53, 0.55)),
            Cubic(start: p(0.53, 0.55), control1: p(0.70, 0.18), control2: p(0.81, 0.78), end: p(0.93, 0.34)),
        ])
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
        let line = track.grown(to: share)
        guard line.count > 1 else { return [] }
        var run: [Double] = [0]
        for i in 1 ..< line.count { run.append(run[i - 1] + line[i - 1].distance(to: line[i])) }
        let total = max(run.last ?? 0, 1e-9)
        var left: [Point] = [], right: [Point] = []
        for (i, p) in line.enumerated() {
            let a = line[max(i - 1, 0)], b = line[min(i + 1, line.count - 1)]
            let normal = (b - a).unit.upward
            let width = base + (tip - base) * pow(run[i] / total, 0.85)
            left.append(p + normal * (width / 2))
            right.append(p - normal * (width / 2))
        }
        return left + right.reversed()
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
    /// the stem toward its own side; the ones on the lower side (`-1`) are `lowerScale` the size and lean `lowerSpread`,
    /// so they stay off a cover's bottom edge.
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
