import SwiftUI

// The app's one plant, drawn the same wherever it grows: along a cover's foot as far as the book is read (`BookVine`),
// along every bar that says how far something has come (`PTVineBar`), up a day's shoot in the reading chart
// (`PTDayShoot`), at a spine's foot while its book is being read (`PTSprout`), in the white bloom a finished book wears
// (`VineBloom`), as the leaf that leads a section's head (`PTLeafMark`) and the sprig between a jacket's title and author
// (`PTSprig`). The shapes are `VineGeometry` (Linux-checked); the inks are `PlantInk`; the drawing is `PlantPen`, one
// pen for all of them, so a leaf is the same leaf in every one. Each is a `Canvas`: one draw for a whole vine, however
// many leaves it wears, so a wall of covers stays light.

/// The colours a plant is drawn in on each kind of ground.
struct PlantInk {
    /// The deep line round the stem and every leaf, so the plant reads on a pale ground and a dark one alike; nil for
    /// none.
    var edge: Color?
    var stemTop: Color
    var stemBottom: Color
    var leafBase: Color
    var leafTip: Color
    /// A leaf just opened, behind the growing tip: paler and yellower.
    var youngBase: Color
    var youngTip: Color
    /// The midrib and veins.
    var rib: Color
    /// The seeds of the way still to go.
    var seed: Color
    var seedEdge: Color?
    /// The shade on a leaf's lower half, which makes it a leaf turned to the light rather than a flat shape.
    var shade: Double
    /// The one soft shadow the whole plant casts.
    var shadow: Color

    /// Over a cover: any jacket, dark or pale, so a pale plant in a deep outline — the same in both colour schemes,
    /// because a jacket's colour has nothing to do with the scheme.
    static let cover = PlantInk(
        edge: Color(rgb: 0x16401B).opacity(0.62),
        stemTop: Color(rgb: 0xC9EBA0), stemBottom: Color(rgb: 0x6BAA4C),
        leafBase: Color(rgb: 0x3E8A34), leafTip: Color(rgb: 0xA3D774),
        youngBase: Color(rgb: 0x7DC152), youngTip: Color(rgb: 0xD8F2AE),
        rib: Color(rgb: 0xF2FBE6).opacity(0.7),
        seed: .white.opacity(0.8), seedEdge: Color(rgb: 0x16401B).opacity(0.4),
        shade: 0.13, shadow: .black.opacity(0.32))

    /// On the app's own paper and cards: the leaf greens, a lighter outline, and seeds in the page's muted ink.
    static let paper = PlantInk(
        edge: Color(rgb: 0x1F4D22).opacity(0.45),
        stemTop: Color(rgb: 0x8CC96A), stemBottom: Color(rgb: 0x4C8F3D),
        leafBase: Color(rgb: 0x3E8A34), leafTip: Color(rgb: 0x9BD06C),
        youngBase: Color(rgb: 0x6DB548), youngTip: Color(rgb: 0xC6EA96),
        rib: Color(rgb: 0xF2FBE6).opacity(0.65),
        seed: Color.ptMuted.opacity(0.55), seedEdge: nil,
        shade: 0.13, shadow: .black.opacity(0.18))

    /// The paper ink on a card that is always light whatever the scheme (the Year in Books card).
    static let lightPaper: PlantInk = {
        var ink = PlantInk.paper
        ink.seed = Color(rgb: 0x8A8070).opacity(0.55)
        return ink
    }()

    /// On a pour (a hero, the year book's cover): everything on a pour is white.
    static let pour = PlantInk(
        edge: nil,
        stemTop: .white, stemBottom: .white,
        leafBase: .white.opacity(0.94), leafTip: .white.opacity(0.94),
        youngBase: .white.opacity(0.94), youngTip: .white.opacity(0.94),
        rib: Color(rgb: 0x2F6A2C).opacity(0.35),
        seed: .white.opacity(0.45), seedEdge: nil,
        shade: 0, shadow: .black.opacity(0.15))
}

/// The one pen every plant in the app is drawn with.
enum PlantPen {
    typealias Point = VineGeometry.Point

    static func cg(_ p: Point) -> CGPoint { CGPoint(x: p.x, y: p.y) }

    static func line(_ points: [Point], closed: Bool = false) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: cg(first))
        for p in points.dropFirst() { path.addLine(to: cg(p)) }
        if closed { path.closeSubpath() }
        return path
    }

    static func add(_ c: VineGeometry.Cubic, to path: inout Path) {
        path.addCurve(to: cg(c.end), control1: cg(c.control1), control2: cg(c.control2))
    }

    /// The leaf's blade, lying along +x from its stalk at the origin (`VineGeometry.leafOutline`).
    static func blade(_ o: VineGeometry.LeafOutline) -> Path {
        var path = Path()
        path.move(to: cg(o.blade))
        add(o.upper, to: &path)
        path.addCurve(to: cg(o.blade), control1: cg(o.lower.control2), control2: cg(o.lower.control1))
        path.closeSubpath()
        return path
    }

    /// The leaf as one shape, stalk and all, for a mark of type or a piece of paper thrown in celebration.
    static func leafPath(length: Double) -> Path {
        let o = VineGeometry.leafOutline(length: length)
        var path = blade(o)
        path.addRect(CGRect(x: 0, y: -length * 0.035, width: o.blade.x + 0.5, height: length * 0.07))
        return path
    }

    // MARK: Parts

    /// A stem, from its outline (`VineGeometry.stemOutline`): its deep edge, then its body lit from above.
    static func stem(_ context: GraphicsContext, outline: [Point], top: Double, bottom: Double, ink: PlantInk,
                     edge: Double) {
        guard outline.count > 2 else { return }
        let path = line(outline, closed: true)
        if let colour = ink.edge {
            context.stroke(path, with: .color(colour), style: StrokeStyle(lineWidth: edge, lineJoin: .round))
        }
        context.fill(path, with: .linearGradient(Gradient(colors: [ink.stemTop, ink.stemBottom]),
                                                 startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: bottom)))
    }

    /// One leaf, its stalk at `point`, pointing `angle` (radians, screen-wise), `length` long: the stalk, the deep edge,
    /// the blade darker at its foot and paler at its point, the shade on its lower half, the midrib and — on a leaf big
    /// enough to show them — its veins.
    static func leaf(_ context: GraphicsContext, at point: Point, angle: Double, length: Double, young: Bool,
                     ink: PlantInk) {
        guard length > 0.6, angle.isFinite else { return }
        var c = context
        c.translateBy(x: point.x, y: point.y)
        c.rotate(by: .radians(angle))
        let o = VineGeometry.leafOutline(length: length)
        let shape = blade(o)
        var stalk = Path()
        stalk.move(to: .zero)
        stalk.addLine(to: cg(o.blade))
        c.stroke(stalk, with: .color(ink.stemBottom), style: StrokeStyle(lineWidth: max(0.5, length * 0.07), lineCap: .round))
        if let edge = ink.edge {
            c.stroke(shape, with: .color(edge), style: StrokeStyle(lineWidth: max(0.9, length * 0.11), lineJoin: .round))
        }
        let (base, tip) = young ? (ink.youngBase, ink.youngTip) : (ink.leafBase, ink.leafTip)
        c.fill(shape, with: .linearGradient(Gradient(colors: [base, tip]), startPoint: .zero,
                                            endPoint: CGPoint(x: length, y: 0)))
        if ink.shade > 0 {
            var lower = Path()
            lower.move(to: cg(o.blade))
            add(o.lower, to: &lower)
            lower.addCurve(to: cg(o.blade), control1: cg(o.midrib.control2), control2: cg(o.midrib.control1))
            lower.closeSubpath()
            c.fill(lower, with: .color(.black.opacity(ink.shade)))
        }
        var rib = Path()
        rib.move(to: cg(o.midrib.start))
        add(o.midrib, to: &rib)
        c.stroke(rib, with: .color(ink.rib), style: StrokeStyle(lineWidth: max(0.45, length * 0.05), lineCap: .round))
        if length >= 7 {
            var veins = Path()
            for vein in o.veins {
                veins.move(to: cg(vein.from))
                veins.addLine(to: cg(vein.to))
            }
            c.stroke(veins, with: .color(ink.rib.opacity(0.55)),
                     style: StrokeStyle(lineWidth: max(0.35, length * 0.03), lineCap: .round))
        }
    }

    /// A tendril's curl, edged as the stem is.
    static func tendril(_ context: GraphicsContext, _ points: [Point], width: Double, ink: PlantInk) {
        let path = line(points)
        let style = StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
        if let edge = ink.edge {
            context.stroke(path, with: .color(edge), style: StrokeStyle(lineWidth: width + 1.1, lineCap: .round,
                                                                         lineJoin: .round))
        }
        context.stroke(path, with: .color(ink.stemBottom), style: style)
    }

    /// The seeds of the way still to go.
    static func seeds(_ context: GraphicsContext, _ points: [Point], radius: Double, ink: PlantInk) {
        guard !points.isEmpty else { return }
        var dots = Path()
        for p in points {
            dots.addEllipse(in: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2))
        }
        context.fill(dots, with: .color(ink.seed))
        if let edge = ink.seedEdge { context.stroke(dots, with: .color(edge), lineWidth: 0.5) }
    }

    /// The growing tip: two young leaves folded forward, where the reader has got to.
    static func shoot(_ context: GraphicsContext, at point: Point, tangent: Point, length: Double, ink: PlantInk) {
        let a = atan2(tangent.y, tangent.x)
        leaf(context, at: point, angle: a - 0.42, length: length, young: true, ink: ink)
        leaf(context, at: point, angle: a + 0.30, length: length * 0.8, young: true, ink: ink)
    }

    /// The small white flower a finished vine ends in: five petals, each with a faint vein, round a gold heart.
    static func bloom(_ context: GraphicsContext, at centre: Point, size: Double, edged: Bool) {
        var c = context
        c.translateBy(x: centre.x, y: centre.y)
        let w = size * 0.42, h = size * 0.5
        var petal = Path()
        petal.move(to: .zero)
        petal.addCurve(to: CGPoint(x: 0, y: -h), control1: CGPoint(x: -w * 0.58, y: -h * 0.38),
                       control2: CGPoint(x: -w * 0.38, y: -h * 0.94))
        petal.addCurve(to: .zero, control1: CGPoint(x: w * 0.38, y: -h * 0.94), control2: CGPoint(x: w * 0.58, y: -h * 0.38))
        petal.closeSubpath()
        var vein = Path()
        vein.move(to: .zero)
        vein.addLine(to: CGPoint(x: 0, y: -h * 0.7))
        for i in 0 ..< 5 {
            var p = c
            p.rotate(by: .degrees(Double(i) * 72))
            p.fill(petal, with: .linearGradient(Gradient(colors: [Color(rgb: 0xE4ECDD), .white]),
                                                startPoint: .zero, endPoint: CGPoint(x: 0, y: -h)))
            if edged { p.stroke(petal, with: .color(Color(rgb: 0x16401B).opacity(0.3)), lineWidth: 0.5) }
            p.stroke(vein, with: .color(Color(rgb: 0xCBD8C4)), lineWidth: 0.5)
        }
        let r = size * 0.15
        let heart = Path(ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2))
        c.fill(heart, with: .linearGradient(Gradient(colors: [Color(rgb: 0xF0D27D), Color(rgb: 0xB98F2F)]),
                                            startPoint: CGPoint(x: -r, y: -r), endPoint: CGPoint(x: r, y: r)))
        c.stroke(heart, with: .color(Color(rgb: 0xA87F22)), lineWidth: 0.5)
    }

    /// Everything drawn in `draw` as one layer under one soft shadow, so leaves over the stem cast none on it.
    static func shadowed(_ context: GraphicsContext, ink: PlantInk, radius: Double = 1.2, y: Double = 0.8,
                         _ draw: (inout GraphicsContext) -> Void) {
        var c = context
        c.addFilter(.shadow(color: ink.shadow, radius: radius, x: 0.4, y: y))
        c.drawLayer { layer in draw(&layer) }
    }

    // MARK: Whole plants

    /// The vine along a cover's foot (`BookVine`).
    static func coverVine(_ context: GraphicsContext, width w: Double, height h: Double, progress: Double,
                          finished: Bool) {
        let ink = PlantInk.cover
        let narrow = w < 70
        let band = max(narrow ? 10 : 14, w * 0.17)
        let top = h - max(5, w * 0.05) - band
        let track = VineGeometry.coverTrack(width: w, top: top, bandHeight: band)
        let nodes = narrow ? [0.14, 0.38, 0.62, 0.86] : [0.07, 0.19, 0.31, 0.43, 0.55, 0.67, 0.79, 0.90]
        // the leaves are not all one size, nor all at one angle: a vine, not a pattern
        let vary = [1.0, 0.9, 1.08, 0.94, 1.02, 0.88, 1.05, 0.92]
        let leafLength = max(6, w * 0.10) * 1.12
        let p = finished ? 1 : min(max(progress, 0), 1)
        shadowed(context, ink: ink) { c in
            if !finished {
                seeds(c, VineGeometry.trail(on: track, from: p, spacing: max(3.4, w * 0.034)),
                      radius: max(0.75, w * 0.0078), ink: ink)
            }
            // tendrils, under the stem, once the tip is well past where they start
            for at in (narrow ? [0.5] : [0.37, 0.73]) where p >= at + 0.05 {
                let t = track.tangent(at: at)
                let out = t * cos(1.05) + t.upward * sin(1.05)
                tendril(c, VineGeometry.tendril(from: track.point(at: at), direction: out, curlSide: 1,
                                                length: w * 0.17, turns: 1.15),
                        width: max(0.7, w * 0.0075), ink: ink)
            }
            stem(c, outline: VineGeometry.stemOutline(track, to: p, base: max(2.0, w * 0.028), tip: max(0.8, w * 0.009)),
                 top: top, bottom: top + band, ink: ink, edge: max(1.0, w * 0.011) * 2)
            for (i, leafAt) in VineGeometry.leaves(on: track, nodes: nodes, progress: p).enumerated() {
                let k = vary[i % vary.count]
                leaf(c, at: leafAt.point, angle: leafAt.angle + (k - 1) * 0.8, length: leafLength * leafAt.size * k,
                     young: leafAt.size < 0.72, ink: ink)
            }
            if finished {
                let end = track.point(at: 1), size = max(12, w * 0.12)
                bloom(c, at: Point(min(end.x - size * 0.2, w - size * 0.55), end.y), size: size, edged: true)
            } else if p > 0.015 {
                shoot(c, at: track.point(at: p), tangent: track.tangent(at: p), length: leafLength * 0.4, ink: ink)
            }
        }
    }

    /// The vine across a bar (`PTVineBar`), `height` tall with its stem along the middle.
    static func barVine(_ context: GraphicsContext, width: Double, height: Double, fraction: Double, ink: PlantInk) {
        guard width > 12 else { return }
        let track = VineGeometry.barTrack(width: width, midY: height / 2, inset: 3, amplitude: 0.9, wavelength: 62)
        let nodes = stride(from: 9.0, to: max(track.total - 6, 9), by: 19).map { $0 / max(track.total, 1) }
        let f = min(max(fraction.isFinite ? fraction : 0, 0), 1)
        let done = f >= 0.999
        shadowed(context, ink: ink, radius: 0.6, y: 0.5) { c in
            if !done { seeds(c, VineGeometry.trail(on: track, from: f, spacing: 4.6), radius: 0.85, ink: ink) }
            guard f > 0.002 else { return }
            stem(c, outline: VineGeometry.stemOutline(track, to: f, base: 2.6, tip: 1.3),
                 top: height / 2 - 1.5, bottom: height / 2 + 1.5, ink: ink, edge: 1.2)
            for leafAt in VineGeometry.leaves(on: track, nodes: nodes, progress: f,
                                              maturity: min(0.3, 40 / max(track.total, 1)),
                                              spread: 0.85, lowerSpread: 0.85, lowerScale: 1) {
                leaf(c, at: leafAt.point, angle: leafAt.angle, length: 8 * leafAt.size, young: leafAt.size < 0.72, ink: ink)
            }
            if done {
                bloom(c, at: track.point(at: 1) - Point(3, 0), size: 11, edged: ink.edge != nil)
            } else if f > 0.01 {
                shoot(c, at: track.point(at: f), tangent: track.tangent(at: f), length: 3.8, ink: ink)
            }
        }
    }

    /// A day's shoot: up from the ground at the foot of the canvas, `share` of the way to its top, grown `growth` of
    /// the way there, with a pair of leaves at its head and side leaves on a tall one. A day with nothing read is a
    /// seed on the ground.
    static func dayShoot(_ context: GraphicsContext, width: Double, height: Double, share: Double, growth: Double,
                         index: Int, ink: PlantInk) {
        let x = width / 2, ground = height - 1
        let leafLength = min(9.5, width * 0.5)
        let room = height - leafLength - 2
        let full = share > 0 ? max(10, room * min(share, 1)) : 0
        let grownHeight = full * min(max(growth, 0), 1)
        guard grownHeight >= 1 else {
            if share <= 0 {
                context.fill(Path(ellipseIn: CGRect(x: x - 2.2, y: ground - 2.4, width: 4.4, height: 2.6)),
                             with: .color(Color.ptAccent.opacity(0.22)))
            }
            return
        }
        let bow = index.isMultiple(of: 2) ? 1.6 : -1.6
        let curve = VineGeometry.Cubic(start: Point(x, ground), control1: Point(x + bow, ground - grownHeight * 0.35),
                                       control2: Point(x - bow, ground - grownHeight * 0.7),
                                       end: Point(x + bow * 0.3, ground - grownHeight))
        let track = VineGeometry.track([curve], samplesEach: 24)
        let scale = min(1, 0.35 + 0.65 * growth)
        shadowed(context, ink: ink, radius: 0.6, y: 0.5) { c in
            if grownHeight > 26 {
                for leafAt in VineGeometry.leaves(on: track, nodes: grownHeight > 46 ? [0.4, 0.66] : [0.52], progress: 1,
                                                  spread: 0.9, lowerSpread: 0.9, lowerScale: 1,
                                                  firstSide: bow > 0 ? 1 : -1) {
                    leaf(c, at: leafAt.point, angle: leafAt.angle, length: leafLength * 0.72 * scale, young: false, ink: ink)
                }
            }
            stem(c, outline: VineGeometry.stemOutline(track, to: 1, base: 2.6, tip: 1.5), top: ground - grownHeight,
                 bottom: ground, ink: ink, edge: 1.0)
            let top = track.point(at: 1), t = track.tangent(at: 1), a = atan2(t.y, t.x)
            leaf(c, at: top, angle: a - 0.75, length: leafLength * scale, young: false, ink: ink)
            leaf(c, at: top, angle: a + 0.75, length: leafLength * 0.92 * scale, young: false, ink: ink)
        }
    }

    /// A sprout: a short stem up from the foot of the canvas with a pair of leaves — a spine's mark for a book being read.
    static func sprout(_ context: GraphicsContext, size: Double) {
        let ink = PlantInk.cover
        let x = size / 2, foot = size - 0.5
        let curve = VineGeometry.Cubic(start: Point(x, foot), control1: Point(x + size * 0.05, foot - size * 0.2),
                                       control2: Point(x - size * 0.05, foot - size * 0.38),
                                       end: Point(x, foot - size * 0.52))
        let track = VineGeometry.track([curve], samplesEach: 12)
        shadowed(context, ink: ink, radius: 0.6, y: 0.5) { c in
            stem(c, outline: VineGeometry.stemOutline(track, to: 1, base: max(1.4, size * 0.13), tip: max(0.7, size * 0.07)),
                 top: foot - size * 0.52, bottom: foot, ink: ink, edge: 1.0)
            let top = track.point(at: 1), t = track.tangent(at: 1), a = atan2(t.y, t.x)
            leaf(c, at: top, angle: a - 0.85, length: size * 0.46, young: false, ink: ink)
            leaf(c, at: top, angle: a + 0.85, length: size * 0.42, young: false, ink: ink)
        }
    }

    /// A sprig across the middle of a rule, in one colour: a stem out to each side thinning to nothing, a leaf up at
    /// the middle and smaller ones along it, and a bud where the two meet — the fleuron between a title and its author.
    static func sprig(_ context: GraphicsContext, width w: Double, height h: Double, colour: Color, rib: Color) {
        let ink = PlantInk(edge: nil, stemTop: colour, stemBottom: colour, leafBase: colour, leafTip: colour,
                           youngBase: colour, youngTip: colour, rib: rib, seed: colour, seedEdge: nil, shade: 0,
                           shadow: .clear)
        let cx = w / 2, cy = h / 2
        let leafScale = min(1.4, max(0.6, h / 14))
        for side in [-1.0, 1.0] {
            let curve = VineGeometry.Cubic(start: Point(cx + side * 2, cy), control1: Point(cx + side * w * 0.16, cy + h * 0.09),
                                           control2: Point(cx + side * w * 0.3, cy - h * 0.1),
                                           end: Point(cx + side * w * 0.48, cy - h * 0.03))
            let track = VineGeometry.track([curve], samplesEach: 20)
            context.fill(line(VineGeometry.stemOutline(track, to: 1, base: 1.3 * leafScale, tip: 0.2), closed: true),
                         with: .color(colour))
            for (at, length, lift) in [(0.0, 6.2, 0.62), (0.45, 4.4, -0.55), (0.7, 3.4, 0.5)] {
                let t = track.tangent(at: at)
                leaf(context, at: track.point(at: at), angle: atan2(t.y, t.x) - side * lift, length: length * leafScale,
                     young: false, ink: ink)
            }
        }
        let r = 1.5 * leafScale
        context.fill(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)), with: .color(colour))
    }
}

// MARK: - Views

/// How far a book has been read, grown as a vine along the foot of its cover: a stem from the spine that thickens as it
/// ages and thins toward its tip, leaves that open small as the tip passes them and grow on behind it, tendrils
/// curling off it, two young leaves at the tip where the reader is, and a trail of seeds on to the end. A finished book
/// ends in a white bloom. Organic rather than a filled bar, and low enough to leave the cover's title and art alone.
struct BookVine: View {
    let progress: Double
    let width: CGFloat
    let height: CGFloat
    /// Read or heard through: the stem is at its end and wears the bloom.
    var finished = false

    var body: some View {
        let p = progress, done = finished, w = Double(width), h = Double(height)
        Canvas { context, _ in
            PlantPen.coverVine(context, width: w, height: h, progress: p, finished: done)
        }
        .frame(width: width, height: height)
        .accessibilityLabel(finished ? "Finished" : "\(Int((progress * 100).rounded())) percent read")
    }
}

/// How far something has come — a book, a download, a goal, a badge — as a vine growing along the line: leaves as
/// it passes each node, two young ones at its tip, seeds the rest of the way and a bloom when it gets there. It takes
/// the 6 points of a bar in a layout and lets its leaves reach a little above and below it. It grows from nothing the
/// first time it shows and grows on to each new place. On a pour (`onHero`) it is white.
struct PTVineBar: View {
    let fraction: Double
    var onHero = false
    /// The ink, where the ground is neither the app's own paper nor a pour.
    var ink: PlantInk? = nil
    /// Whether it grows from nothing as it shows; a picture made of a view (a card to share) is drawn where it is.
    var grows = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var grown = false

    var body: some View {
        let f = grown || reduceMotion || !grows ? min(max(fraction.isFinite ? fraction : 0, 0), 1) : 0
        Color.clear
            .frame(height: 6)
            .overlay {
                VineBarCanvas(fraction: f, ink: ink ?? (onHero ? .pour : .paper))
                    .frame(height: 20)
                    // a place that changes grows on to the new one rather than snapping to it
                    .ptAnimation(.spring(duration: 0.8, bounce: 0.05), value: f)
            }
            .accessibilityHidden(true)
            .onAppear {
                guard !grown else { return }
                if reduceMotion {
                    grown = true
                } else {
                    withAnimation(.spring(duration: 1.2, bounce: 0.1).delay(0.2)) { grown = true }
                }
            }
    }
}

/// The bar's vine, drawn for each step of a change: the fraction is what animates.
private struct VineBarCanvas: View, Animatable {
    var fraction: Double
    let ink: PlantInk

    var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }

    var body: some View {
        let f = fraction, ink = ink
        Canvas { context, size in
            PlantPen.barVine(context, width: Double(size.width), height: Double(size.height), fraction: f, ink: ink)
        }
        .allowsHitTesting(false)
    }
}

/// One day in the reading chart, as a shoot: as tall as the day's reading against the fortnight's best, grown
/// `growth` of the way (what rises as the chart opens), a seed on the ground for a day with none.
struct PTDayShoot: View, Animatable {
    /// The day's reading as a share of the best day's, 0…1.
    let share: Double
    var growth: Double
    /// Which day: the shoots lean one way and the other in turn.
    let index: Int

    var animatableData: Double {
        get { growth }
        set { growth = newValue }
    }

    var body: some View {
        let share = share, growth = growth, index = index
        Canvas { context, size in
            PlantPen.dayShoot(context, width: Double(size.width), height: Double(size.height), share: share,
                              growth: growth, index: index, ink: .paper)
        }
    }
}

/// The small white flower a finished book wears — at its vine's tip, and at the foot of its bookcase spine.
struct VineBloom: View {
    let size: CGFloat

    var body: some View {
        let s = Double(size)
        Canvas { context, _ in
            PlantPen.shadowed(context, ink: .cover, radius: 0.8, y: 0.6) { c in
                PlantPen.bloom(c, at: VineGeometry.Point(s / 2, s / 2), size: s, edged: true)
            }
        }
        .frame(width: size, height: size)
    }
}

/// The sprout a book being read wears at the foot of its bookcase spine: the bloom's partner, a book still growing.
struct PTSprout: View {
    let size: CGFloat

    var body: some View {
        let s = Double(size)
        Canvas { context, _ in PlantPen.sprout(context, size: s) }
            .frame(width: size, height: size)
    }
}

/// A single leaf as a mark of type, leaning up to the right, in one colour with a pale midrib: the fleuron that leads a
/// section's head. It sits on the text's baseline.
struct PTLeafMark: View {
    var size: CGFloat = 9
    var colour: Color = .ptAccent

    var body: some View {
        let s = Double(size), colour = colour, drop = size * 0.06
        Canvas { context, _ in
            var c = context
            c.translateBy(x: s * 0.1, y: s * 0.92)
            c.rotate(by: .radians(-0.66))
            let length = s * 1.15
            c.fill(PlantPen.leafPath(length: length), with: .color(colour))
            let o = VineGeometry.leafOutline(length: length)
            var rib = Path()
            rib.move(to: PlantPen.cg(o.midrib.start))
            PlantPen.add(o.midrib, to: &rib)
            c.stroke(rib, with: .color(.white.opacity(0.55)), style: StrokeStyle(lineWidth: max(0.5, length * 0.06),
                                                                                 lineCap: .round))
        }
        .frame(width: size, height: size)
        .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - drop }
        .accessibilityHidden(true)
    }
}

/// A sprig across a rule's middle, in one colour — between a jacket's title and its author, under an empty screen's
/// title, on the year book's cover.
struct PTSprig: View {
    var width: CGFloat = 46
    var colour: Color = .ptAccent
    /// The midribs: a breath of the ground's own colour, so each leaf reads as a leaf.
    var rib: Color = .white.opacity(0.4)

    var body: some View {
        let w = Double(width), h = Double(width) * 0.3, colour = colour, rib = rib
        Canvas { context, _ in PlantPen.sprig(context, width: w, height: h, colour: colour, rib: rib) }
            .frame(width: width, height: width * 0.3)
            .accessibilityHidden(true)
    }
}
