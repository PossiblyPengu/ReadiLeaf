import SwiftUI

// The app's one plant, drawn the same wherever it is. It comes in two kinds, one family. The living plant grows: along
// a book's foot as far as the book is read (`BookVine`), along every bar that says how far something has come
// (`PTVineBar`), up a day's shoot in the reading chart (`PTDayShoot`), at a spine's foot while its book is being read
// (`PTSprout`), in the white bloom a finished book wears (`VineBloom`) — modelled in the light, its shapes
// `VineGeometry`. The ornaments are its flat marks: the leaf that leads a section's head (`PTLeafMark`), the sprig at a
// rule, between a page's sections and at a list's end (`PTSprig`, `PTSectionBreak`, `PTListEnd`), a card's
// cornerpieces (`PTCardTrim`) and the bough and fern on a pour (`PTPourTrim`) — one colour at one of three weights
// (`PTOrnament`), its shapes `TrimGeometry`. Both are Linux-checked; the inks are `PlantInk`; the drawing is `PlantPen`,
// one pen for all of them, so a leaf is the same leaf in every one and the greens are the app's own. Each is a
// `Canvas`: one draw for a whole vine, however many leaves it wears, so a wall of covers stays light.

/// The colours a plant is drawn in on each kind of ground, and how far the light models it.
struct PlantInk {
    /// The fine dark rim round the stem and every leaf, so the plant keeps its edge on a ground near its own colour;
    /// nil for none.
    var edge: Color?
    /// The stem where it is oldest — woody, at its root — and where it is still growing.
    var stemOld: Color
    var stemYoung: Color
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
    /// How far the plant is modelled by the light from the upper left, where the book's own light is (`BindingLight`,
    /// `BookSolid.lit`): 0 is flat, as on a pour; 1 is a real plant on a real book — the round of the stem, lit along
    /// its upper side and shaded under it, each leaf folded on its midrib with one half to the light and a gloss on it.
    var depth: Double
    /// The tight shadow of what lies against the ground (the stem, its tendrils, the seeds).
    var shadow: Color
    /// The softer shadow, cast further, of what stands off it (the leaves, the young tip, the bloom).
    var liftShadow: Color

    /// Over a cover: any jacket, dark or pale — a living plant in the greens of one, woody at the root, the same in
    /// both colour schemes because a jacket's colour has nothing to do with the scheme.
    static let cover = PlantInk(
        edge: Color(rgb: 0x10300E).opacity(0.5),
        stemOld: Color(rgb: 0x6F6A37), stemYoung: Color(rgb: 0x78B046),
        leafBase: Color(rgb: 0x2C6A28), leafTip: Color(rgb: 0x6AAA42),
        youngBase: Color(rgb: 0x6BB040), youngTip: Color(rgb: 0xB4DA78),
        rib: Color(rgb: 0xDDEFC6).opacity(0.6),
        seed: Color(rgb: 0xEFEBD8), seedEdge: Color(rgb: 0x10300E).opacity(0.3),
        depth: 1, shadow: .black.opacity(0.45), liftShadow: .black.opacity(0.32))

    /// On the app's own paper and cards: the app's own greens — the pour's at a leaf's foot (`ptHeroA`), the lit gem's
    /// at its point, the pour's deep end for its rim — so the plant that grows on paper is the colour of the gem, the
    /// seal and the pour beside it; modelled more gently, with seeds in the page's muted ink.
    static let paper = PlantInk(
        edge: Color(rgb: 0x1C3D1D).opacity(0.35),
        stemOld: Color(rgb: 0x657A38), stemYoung: Color(rgb: 0x5F9A52),
        leafBase: Color(rgb: 0x3F7A3A), leafTip: Color(rgb: 0x8CC27A),
        youngBase: Color(rgb: 0x5F9A52), youngTip: Color(rgb: 0xB8DE88),
        rib: Color(rgb: 0xF2FBE6).opacity(0.6),
        seed: Color.ptMuted.opacity(0.55), seedEdge: nil,
        depth: 0.65, shadow: .black.opacity(0.2), liftShadow: .black.opacity(0.14))

    /// The paper ink on a card that is always light whatever the scheme (the Year in Books card).
    static let lightPaper: PlantInk = {
        var ink = PlantInk.paper
        ink.seed = Color(rgb: 0x8A8070).opacity(0.55)
        return ink
    }()

    /// On a pour (a hero, the year book's cover): everything on a pour is white, and flat.
    static let pour = PlantInk(
        edge: nil,
        stemOld: .white, stemYoung: .white,
        leafBase: .white.opacity(0.94), leafTip: .white.opacity(0.94),
        youngBase: .white.opacity(0.94), youngTip: .white.opacity(0.94),
        rib: Color(rgb: 0x2F6A2C).opacity(0.35),
        seed: .white.opacity(0.45), seedEdge: nil,
        depth: 0, shadow: .black.opacity(0.15), liftShadow: .black.opacity(0.1))

    /// One colour, flat: a mark of type (`PTSprig`).
    static func flat(_ colour: Color, rib: Color) -> PlantInk {
        PlantInk(edge: nil, stemOld: colour, stemYoung: colour, leafBase: colour, leafTip: colour, youngBase: colour,
                 youngTip: colour, rib: rib, seed: colour, seedEdge: nil, depth: 0, shadow: .clear, liftShadow: .clear)
    }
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

    /// Toward the light: up and to the left, where the book's own light is.
    static let light = Point(-0.55, -0.835)

    /// A stem grown to `share` of its track, `base` wide at the root and `tip` at its tip — or, with `part`, that stretch
    /// of it: its fine rim along both sides, its body woody at the root and green toward the tip, and — as deep as the
    /// ink models it — the shade along its lower side and a light along its upper, so it is round.
    static func stem(_ context: GraphicsContext, track: VineGeometry.Track, to share: Double, base: Double, tip: Double,
                     ink: PlantInk, part: (from: Double, to: Double)? = nil) {
        let outline = VineGeometry.stemBand(track, to: share, base: base, tip: tip, from: -0.5, to: 0.5, part: part)
        guard outline.count > 2 else { return }
        let path = line(outline, closed: true)
        if let colour = ink.edge {
            // the sides only, so a stem drawn in parts shows no seam where they meet
            let across = outline.count / 2
            var sides = line(Array(outline[..<across]))
            sides.addPath(line(Array(outline[across...])))
            context.stroke(sides, with: .color(colour),
                           style: StrokeStyle(lineWidth: max(0.7, base * (ink.depth > 0 ? 0.32 : 0.5)), lineCap: .round,
                                              lineJoin: .round))
        }
        let root = track.point(at: 0), end = track.point(at: share)
        context.fill(path, with: .linearGradient(
            Gradient(stops: [.init(color: ink.stemOld, location: 0), .init(color: ink.stemYoung, location: 0.6),
                             .init(color: ink.stemYoung, location: 1)]),
            startPoint: cg(root), endPoint: cg(end.distance(to: root) > 1 ? end : root + Point(1, 0))))
        guard ink.depth > 0 else { return }
        context.fill(line(VineGeometry.stemBand(track, to: share, base: base, tip: tip, from: -0.5, to: -0.04, part: part),
                          closed: true),
                     with: .color(.black.opacity(0.3 * ink.depth)))
        context.fill(line(VineGeometry.stemBand(track, to: share, base: base, tip: tip, from: 0.12, to: 0.36, part: part),
                          closed: true),
                     with: .color(.white.opacity(0.42 * ink.depth)))
    }

    /// One leaf, its stalk at `point`, pointing `angle` (radians, screen-wise), `length` long and `breadth` of its full
    /// width (a leaf turned a little from the eye): the stalk, the fine rim, the blade darker at its foot and paler at
    /// its point, and — as deep as the ink models it — lit on the side toward the light and shaded on the other,
    /// folded on its midrib with the half turned from the light in shade, and a gloss along the lit half; then the
    /// midrib and, on a leaf big enough to show them, its veins.
    static func leaf(_ context: GraphicsContext, at point: Point, angle: Double, length: Double, young: Bool,
                     ink: PlantInk, breadth: Double = 1) {
        guard length > 0.6, angle.isFinite else { return }
        var c = context
        c.translateBy(x: point.x, y: point.y)
        c.rotate(by: .radians(angle))
        if breadth < 1 { c.scaleBy(x: 1, y: max(breadth, 0.3)) }
        let o = VineGeometry.leafOutline(length: length)
        let shape = blade(o)
        var stalk = Path()
        stalk.move(to: .zero)
        stalk.addLine(to: cg(o.blade))
        c.stroke(stalk, with: .color(ink.stemYoung), style: StrokeStyle(lineWidth: max(0.5, length * 0.07), lineCap: .round))
        if let edge = ink.edge {
            c.stroke(shape, with: .color(edge), style: StrokeStyle(lineWidth: max(0.6, length * (ink.depth > 0 ? 0.06 : 0.11)),
                                                                    lineJoin: .round))
        }
        let (base, tip) = young ? (ink.youngBase, ink.youngTip) : (ink.leafBase, ink.leafTip)
        c.fill(shape, with: .linearGradient(Gradient(colors: [base, tip]), startPoint: .zero,
                                            endPoint: CGPoint(x: length, y: 0)))
        if ink.depth > 0 {
            // the light, turned into the leaf's own frame
            let lx = light.x * cos(angle) + light.y * sin(angle), ly = -light.x * sin(angle) + light.y * cos(angle)
            let middle = length * 0.5, reach = length * 0.34
            c.fill(shape, with: .linearGradient(
                Gradient(colors: [.white.opacity(0.24 * ink.depth), .clear, .black.opacity(0.2 * ink.depth)]),
                startPoint: CGPoint(x: middle + lx * reach, y: ly * reach),
                endPoint: CGPoint(x: middle - lx * reach, y: -ly * reach)))
            // folded on its midrib: the half turned from the light is in shade
            let upperLit = ly < 0
            c.fill(half(o, upper: !upperLit), with: .color(.black.opacity(0.1 + 0.12 * ink.depth)))
            // and the lit half catches a gloss along the rib
            let toward: Double = upperLit ? -1 : 1
            let from = o.midrib.point(0.2), to = o.midrib.point(0.78)
            var gloss = Path()
            gloss.move(to: cg(from))
            gloss.addQuadCurve(to: cg(to), control: CGPoint(x: length * 0.5, y: toward * length * 0.25))
            gloss.addQuadCurve(to: cg(from), control: CGPoint(x: length * 0.48, y: toward * length * 0.08))
            gloss.closeSubpath()
            c.fill(gloss, with: .linearGradient(Gradient(colors: [.white.opacity(0.34 * ink.depth), .white.opacity(0.06)]),
                                                startPoint: cg(from), endPoint: cg(to)))
        } else if ink.edge != nil {
            c.fill(half(o, upper: false), with: .color(.black.opacity(0.13)))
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

    /// One half of a leaf's blade, between its edge and the midrib: the upper (toward -y) or the lower.
    static func half(_ o: VineGeometry.LeafOutline, upper: Bool) -> Path {
        var path = Path()
        path.move(to: cg(o.blade))
        add(upper ? o.upper : o.lower, to: &path)
        path.addLine(to: cg(o.midrib.end))
        path.addCurve(to: cg(o.blade), control1: cg(o.midrib.control2), control2: cg(o.midrib.control1))
        path.closeSubpath()
        return path
    }

    /// A tendril's curl, rimmed as the stem is, with a thread of light along it so it is round.
    static func tendril(_ context: GraphicsContext, _ points: [Point], width: Double, ink: PlantInk) {
        let path = line(points)
        if let edge = ink.edge {
            context.stroke(path, with: .color(edge), style: StrokeStyle(lineWidth: width + (ink.depth > 0 ? 0.8 : 1.1),
                                                                         lineCap: .round, lineJoin: .round))
        }
        context.stroke(path, with: .color(ink.stemYoung), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        if ink.depth > 0 {
            context.stroke(path, with: .color(.white.opacity(0.4 * ink.depth)),
                           style: StrokeStyle(lineWidth: width * 0.35, lineCap: .round, lineJoin: .round))
        }
    }

    /// The seeds of the way still to go: round, each lit on its upper left and shaded below as deep as the ink models.
    static func seeds(_ context: GraphicsContext, _ points: [Point], radius: Double, ink: PlantInk) {
        guard !points.isEmpty else { return }
        var dots = Path()
        for p in points {
            dots.addEllipse(in: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2))
        }
        context.fill(dots, with: .color(ink.seed))
        if ink.depth > 0 {
            for p in points {
                let dot = Path(ellipseIn: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2))
                context.fill(dot, with: .radialGradient(
                    Gradient(stops: [.init(color: .white.opacity(0.8 * ink.depth), location: 0),
                                     .init(color: .clear, location: 0.45),
                                     .init(color: .black.opacity(0.3 * ink.depth), location: 1)]),
                    center: CGPoint(x: p.x - radius * 0.38, y: p.y - radius * 0.42), startRadius: 0,
                    endRadius: radius * 1.6))
            }
        }
        if let edge = ink.seedEdge { context.stroke(dots, with: .color(edge), lineWidth: 0.5) }
    }

    /// The growing tip: two young leaves folded forward, where the reader has got to.
    static func shoot(_ context: GraphicsContext, at point: Point, tangent: Point, length: Double, ink: PlantInk) {
        let a = atan2(tangent.y, tangent.x)
        leaf(context, at: point, angle: a - 0.42, length: length, young: true, ink: ink, breadth: 0.8)
        leaf(context, at: point, angle: a + 0.30, length: length * 0.8, young: true, ink: ink, breadth: 0.7)
    }

    /// The small white flower a finished vine ends in: five petals, each with a faint vein, round a gold heart; with
    /// `depth`, each petal lit as it faces the light and cupped, shaded toward the heart, and the heart a lit dome.
    /// Less than fully `open`, its petals are still narrow, as a flower just out of the bud.
    static func bloom(_ context: GraphicsContext, at centre: Point, size: Double, edged: Bool, depth: Double = 0,
                      open: Double = 1) {
        var c = context
        c.translateBy(x: centre.x, y: centre.y)
        let w = size * 0.42 * (0.55 + 0.45 * min(max(open, 0), 1)), h = size * 0.5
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
            let turn = Double(i) * 72 * .pi / 180
            var p = c
            p.rotate(by: .radians(turn))
            p.fill(petal, with: .linearGradient(Gradient(colors: [Color(rgb: 0xE4ECDD), .white]),
                                                startPoint: .zero, endPoint: CGPoint(x: 0, y: -h)))
            if depth > 0 {
                // how squarely this petal (pointing up, turned by `turn`) faces the light
                let facing = sin(turn) * light.x - cos(turn) * light.y
                let lit = (1 - facing) / 2 // 0 toward the light, 1 away from it
                p.fill(petal, with: .color(Color(rgb: 0x4A5A44).opacity(0.22 * depth * lit)))
                p.fill(petal, with: .radialGradient(Gradient(colors: [Color(rgb: 0x5C6B52).opacity(0.32 * depth), .clear]),
                                                    center: .zero, startRadius: 0, endRadius: h * 0.6))
            }
            if edged { p.stroke(petal, with: .color(Color(rgb: 0x16401B).opacity(0.3)), lineWidth: 0.5) }
            p.stroke(vein, with: .color(Color(rgb: 0xCBD8C4)), lineWidth: 0.5)
        }
        let r = size * 0.15
        let heart = Path(ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2))
        if depth > 0 {
            c.fill(heart, with: .radialGradient(
                Gradient(colors: [Color(rgb: 0xFBE9A6), Color(rgb: 0xE2B850), Color(rgb: 0x9A7322)]),
                center: CGPoint(x: r * light.x * 0.45, y: r * light.y * 0.45), startRadius: 0, endRadius: r * 1.5))
        } else {
            c.fill(heart, with: .linearGradient(Gradient(colors: [Color(rgb: 0xF0D27D), Color(rgb: 0xB98F2F)]),
                                                startPoint: CGPoint(x: -r, y: -r), endPoint: CGPoint(x: r, y: r)))
        }
        c.stroke(heart, with: .color(Color(rgb: 0xA87F22)), lineWidth: 0.5)
    }

    /// A closed bud standing up from its two sepals: where a bar's vine will flower once it has grown that far. Pale,
    /// rimmed as the plant is where the ink has a rim; on a pour, white held a little to the light.
    static func bud(_ context: GraphicsContext, at centre: Point, size: Double, ink: PlantInk) {
        var c = context
        c.translateBy(x: centre.x, y: centre.y)
        let h = size * 1.25, w = size * 0.62
        let foot = CGPoint(x: 0, y: h * 0.35)
        var body = Path()
        body.move(to: foot)
        body.addCurve(to: CGPoint(x: 0, y: -h * 0.65), control1: CGPoint(x: -w, y: h * 0.2),
                      control2: CGPoint(x: -w * 0.5, y: -h * 0.55))
        body.addCurve(to: foot, control1: CGPoint(x: w * 0.5, y: -h * 0.55), control2: CGPoint(x: w, y: h * 0.2))
        body.closeSubpath()
        c.fill(body, with: .color(ink.edge == nil ? .white.opacity(0.75) : Color(rgb: 0xF4F1E6)))
        if let edge = ink.edge { c.stroke(body, with: .color(edge), lineWidth: 0.55) }
        var sepals = Path()
        for side in [-1.0, 1.0] {
            sepals.move(to: foot)
            sepals.addQuadCurve(to: CGPoint(x: side * w * 0.9, y: -h * 0.1), control: CGPoint(x: side * w * 1.1, y: h * 0.25))
            sepals.addQuadCurve(to: foot, control: CGPoint(x: side * w * 0.3, y: h * 0.1))
            sepals.closeSubpath()
        }
        c.fill(sepals, with: .color(ink.stemYoung.opacity(0.85)))
    }

    /// Everything drawn in `draw` as one layer under one soft shadow, so leaves over the stem cast none on it. The
    /// shadow falls down and to the right, away from the light.
    static func shadowed(_ context: GraphicsContext, ink: PlantInk, radius: Double = 1.2, y: Double = 0.8,
                         _ draw: (inout GraphicsContext) -> Void) {
        shadowed(context, colour: ink.shadow, radius: radius, x: y * 0.5, y: y, draw)
    }

    static func shadowed(_ context: GraphicsContext, colour: Color, radius: Double, x: Double, y: Double,
                         _ draw: (inout GraphicsContext) -> Void) {
        var c = context
        c.addFilter(.shadow(color: colour, radius: radius, x: x, y: y))
        c.drawLayer { layer in draw(&layer) }
    }

    // MARK: Whole plants

    /// How broad each leaf of a cover vine shows, by turns: leaves turned a little from the eye are narrower.
    private static let breadths = [1.0, 0.8, 0.94, 0.72, 0.9, 0.84, 1.0, 0.76]

    /// The vine along a book's foot (`BookVine`), laid out by `VineGeometry.CoverLayout`. It is a real plant on a real
    /// book (`BookBlock`): one stem on the front board, its arms wrapped round the book — over the board's bottom edge,
    /// back across the foot, passing by degrees into the foot's shade as they turn under, and round the foot's back
    /// edge, where the book itself hides them but for the bend that shows past it, in the book's shade. The stem, its
    /// arms and tendrils and the seeds lie against the book and cast a tight shadow on it; the leaves stand off it and
    /// cast theirs further and softer, down and to the right, away from the light.
    static func coverVine(_ context: GraphicsContext, plan: VineGeometry.CoverLayout, progress: Double, finished: Bool) {
        let ink = PlantInk.cover
        var armInk = ink
        armInk.stemOld = Color(rgb: 0x6C9B3D)
        let w = plan.width, u = max(1, w / 112)
        let p = finished ? 1 : min(max(progress, 0), 1)
        let arms = plan.arms(progress: p)
        let book = line(plan.block.outline, closed: true)
        // behind the book: an arm's bend round the foot's back edge, all of it the book does not hide, in its shade
        var behind = context
        var past = Path(CGRect(x: -w, y: -w, width: w * 3, height: plan.height + w * 2))
        past.addPath(book)
        behind.clip(to: past, style: FillStyle(eoFill: true))
        for (arm, grown) in arms where grown > arm.round - 0.03 {
            let part: (from: Double, to: Double) = (arm.round - 0.03, grown)
            stem(behind, track: arm.track, to: grown, base: arm.base, tip: plan.armTip, ink: armInk, part: part)
            let band = VineGeometry.stemBand(arm.track, to: grown, base: arm.base, tip: plan.armTip, from: -0.5,
                                             to: 0.5, part: part)
            if band.count > 2 { behind.fill(line(band, closed: true), with: .color(.black.opacity(0.5))) }
        }
        // against the board
        shadowed(context, colour: ink.shadow, radius: 0.7 * u, x: 0.45 * u, y: 0.75 * u) { c in
            if !finished {
                seeds(c, VineGeometry.trail(on: plan.track, from: p, spacing: max(3.4, w * 0.034)),
                      radius: max(0.8, w * 0.0082), ink: ink)
            }
            // tendrils and arms, under the stem, so it covers where they leave it
            for at in plan.tendrils where p >= at + 0.05 {
                tendril(c, plan.tendril(at: at), width: max(0.7, w * 0.0075), ink: ink)
            }
            // what of an arm is in front of the book: cut off by the book's own edge where it goes round behind it
            var front = c
            front.clip(to: book)
            for (arm, grown) in arms {
                stem(front, track: arm.track, to: grown, base: arm.base, tip: plan.armTip, ink: armInk,
                     part: (0, min(grown, arm.round + 0.06)))
            }
            stem(c, track: plan.track, to: p, base: plan.stemBase, tip: plan.stemTip, ink: ink)
        }
        // over the board's edge and back across the foot, an arm passes into the foot's shade — by degrees, as it turns
        var turning = context
        turning.clip(to: book)
        let shade = 1 - BookBlock.light(.foot)
        for (arm, grown) in arms {
            let band = VineGeometry.stemBand(arm.track, to: grown, base: arm.base, tip: plan.armTip, from: -0.5,
                                             to: 0.5, part: (0, min(grown, arm.round + 0.06)))
            guard band.count > 2 else { continue }
            turning.fill(line(band, closed: true), with: .linearGradient(
                Gradient(stops: [
                    .init(color: .black.opacity(0), location: 0),
                    .init(color: .black.opacity(shade * 0.8), location: 0.45),
                    .init(color: .black.opacity(shade + 0.1), location: 1),
                ]),
                startPoint: CGPoint(x: 0, y: plan.height - arm.base * 0.8),
                endPoint: CGPoint(x: 0, y: plan.height + plan.block.depth.y)))
        }
        // standing off it
        shadowed(context, colour: ink.liftShadow, radius: 1.5 * u, x: 1.1 * u, y: 1.8 * u) { c in
            for armLeaf in plan.armLeaves(progress: p) {
                leaf(c, at: armLeaf.point, angle: armLeaf.angle, length: armLeaf.length, young: armLeaf.young, ink: ink,
                     breadth: 0.82)
            }
            for (i, (leafAt, length)) in plan.leaves(progress: p).enumerated() {
                let trailing = leafAt.side < 0
                leaf(c, at: leafAt.point, angle: leafAt.angle, length: length, young: leafAt.size < 0.72, ink: ink,
                     breadth: breadths[i % breadths.count] * (trailing ? 0.85 : 1))
            }
            if finished {
                bloom(c, at: plan.bloom.centre, size: plan.bloom.size, edged: true, depth: ink.depth)
            } else if p > 0.015 {
                let tip = plan.tip(progress: p)
                shoot(c, at: tip.point, tangent: tip.heading, length: plan.shootLength, ink: ink)
            }
        }
    }

    /// The vine across a bar (`PTVineBar`, the player's bar), laid out by `VineGeometry.BarLayout`: a soft light
    /// where it is growing; the thread it will climb, with the seeds and the closed buds along it; its tendrils and
    /// stem; then, standing off it and casting their shadow further, its leaves, the blossoms it has opened at the
    /// marks it has passed, and its young tip — or, grown all the way, its bloom. The player's bar brings its own
    /// thread, and its knob is the tip.
    static func barVine(_ context: GraphicsContext, plan: VineGeometry.BarLayout, fraction: Double, ink: PlantInk,
                        thread: (width: Double, colour: Color)? = nil, tip: Bool = true) {
        guard plan.width > 12 else { return }
        let p = min(max(fraction.isFinite ? fraction : 0, 0), 1)
        let done = plan.done(p), head = plan.tip(progress: p)
        if tip, !done, p > 0.01 {
            let r = plan.leafLength * 1.3
            context.fill(Path(ellipseIn: CGRect(x: head.point.x - r, y: head.point.y - r, width: r * 2, height: r * 2)),
                         with: .radialGradient(Gradient(colors: [ink.youngTip.opacity(0.5), ink.youngTip.opacity(0)]),
                                               center: cg(head.point), startRadius: 0, endRadius: r))
        }
        let strand = thread ?? (width: 0.6, colour: ink.seed.opacity(0.4))
        shadowed(context, ink: ink, radius: 0.7, y: 0.9) { c in
            let ahead = plan.thread(progress: p)
            if ahead.count > 1 {
                c.stroke(line(ahead), with: .color(strand.colour),
                         style: StrokeStyle(lineWidth: strand.width, lineCap: .round, lineJoin: .round))
            }
            seeds(c, plan.seeds(progress: p), radius: 0.85, ink: ink)
            for blossom in plan.blossoms(progress: p) where blossom.open == 0 {
                bud(c, at: blossom.centre, size: blossom.size, ink: ink)
            }
            guard p > 0.002 else { return }
            for curl in plan.tendrils(progress: p) { tendril(c, curl, width: 0.95, ink: ink) }
            stem(c, track: plan.track, to: p, base: plan.stemBase, tip: plan.stemTip, ink: ink)
            let feeler = tip ? plan.feeler(progress: p) : []
            if feeler.count > 1 { tendril(c, feeler, width: 0.75, ink: ink) }
        }
        guard p > 0.002 else { return }
        shadowed(context, colour: ink.liftShadow, radius: 1, x: 0.6, y: 1.2) { c in
            for leafAt in plan.leaves(progress: p) {
                leaf(c, at: leafAt.point, angle: leafAt.angle, length: leafAt.length, young: leafAt.young, ink: ink,
                     breadth: leafAt.breadth)
            }
            for blossom in plan.blossoms(progress: p) where blossom.open > 0 {
                bloom(c, at: blossom.centre, size: blossom.size, edged: ink.edge != nil, depth: ink.depth,
                      open: blossom.open)
            }
            if done {
                bloom(c, at: plan.bloom.centre, size: plan.bloom.size, edged: ink.edge != nil, depth: ink.depth)
            } else if tip, p > 0.01 {
                shoot(c, at: head.point, tangent: head.heading, length: plan.leafLength * 0.48, ink: ink)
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
            stem(c, track: track, to: 1, base: 2.6, tip: 1.5, ink: ink)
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
            stem(c, track: track, to: 1, base: max(1.4, size * 0.13), tip: max(0.7, size * 0.07), ink: ink)
            let top = track.point(at: 1), t = track.tangent(at: 1), a = atan2(t.y, t.x)
            leaf(c, at: top, angle: a - 0.85, length: size * 0.46, young: false, ink: ink)
            leaf(c, at: top, angle: a + 0.85, length: size * 0.42, young: false, ink: ink)
        }
    }

    // MARK: Ornaments

    /// An ornament of the plant (`TrimGeometry`) in one colour, flat, as a binder's tool leaves it: its stems, the
    /// curls off them, its leaves with the midrib cut into each (`TrimGeometry.midribGroove`, kept to its own leaf), and
    /// its buds. Every flat mark the plant makes is drawn here, so a sprig, a section's leaf, a card's corner and the
    /// bough on a pour are one family. It draws into a layer of its own: the grooves cut through to whatever is under
    /// it. With `leafAlpha` under 1 each leaf and stem is laid on by itself at that strength, so where leaves overlap
    /// the overlap shows, as in leaves held to the light; `groove` is how deep the midrib is cut, 1 right through.
    static func ornament(_ context: GraphicsContext, _ spray: TrimGeometry.Spray, colour: Color, leafAlpha: Double = 1,
                         groove: Double = 1) {
        context.drawLayer { c in
            let ink = GraphicsContext.Shading.color(colour)
            var body = c
            body.opacity = leafAlpha
            for stem in spray.stems {
                body.fill(line(VineGeometry.stemOutline(stem.track, to: 1, base: stem.base, tip: stem.tip), closed: true),
                          with: ink)
            }
            for points in spray.tendrils {
                body.stroke(line(points), with: ink,
                            style: StrokeStyle(lineWidth: spray.curl, lineCap: .round, lineJoin: .round))
            }
            for bud in spray.buds {
                let r = bud.radius
                body.fill(Path(ellipseIn: CGRect(x: bud.point.x - r, y: bud.point.y - r, width: r * 2, height: r * 2)),
                          with: ink)
            }
            for leaf in spray.leaves {
                var l = c
                l.translateBy(x: leaf.point.x, y: leaf.point.y)
                l.rotate(by: .radians(leaf.angle))
                l.scaleBy(x: 1, y: leaf.breadth)
                if leafAlpha < 1 {
                    l.opacity = leafAlpha
                    l.drawLayer { one in cutLeaf(one, length: leaf.length, ink: ink, groove: groove) }
                } else {
                    cutLeaf(l, length: leaf.length, ink: ink, groove: groove)
                }
            }
        }
    }

    /// One leaf of an ornament, lying along +x from its stalk: filled, then its midrib's groove cut into it and into
    /// nothing outside it.
    private static func cutLeaf(_ context: GraphicsContext, length: Double, ink: GraphicsContext.Shading,
                                groove: Double) {
        var c = context
        let blade = leafPath(length: length)
        c.fill(blade, with: ink)
        c.clip(to: blade)
        c.blendMode = .destinationOut
        c.fill(line(TrimGeometry.midribGroove(length: length), closed: true), with: .color(.black.opacity(groove)))
    }

    /// How strongly each leaf of the pour's trim is laid on, within its weight: overlaps show by this much.
    static let pourLeafAlpha = 0.62

    /// An ornament on a pour (`PTPourTrim`): white leaves held to the light, overlapping where they cross, their
    /// grooves cut a little shy of through, and lifted well off the pour by the soft, deep shadow they cast down and
    /// away from it.
    static func pourOrnament(_ context: GraphicsContext, _ spray: TrimGeometry.Spray, scale: Double) {
        shadowed(context, colour: .black.opacity(0.6), radius: 6 * scale, x: 4 * scale, y: 9 * scale) { c in
            ornament(c, spray, colour: .white, leafAlpha: pourLeafAlpha, groove: 0.75)
        }
    }
}

// MARK: - Views

/// How far a book has been read, as a vine along the book's foot: one stem from the spine, lying on the board just
/// above the bottom edge, thickening as it ages and thinning toward its tip; leaves that reach up over the board and
/// trail toward the edge by turns, opening small as the tip passes them and growing on behind it; tendrils curling up
/// to grip the board; arms it puts out as it goes, reaching over the edge, back across the book's foot and round it;
/// two young leaves at the tip where the reader is, and a trail of seeds on to the fore-edge. A finished book ends in a
/// white bloom. It is a real plant on the book, lit as the book is: round, folded and glossy, lying against the board
/// and casting its shadow on it. Organic rather than a filled bar, and kept to the cover's last tenth or so, so it
/// leaves the title and art alone. It reaches past the front board's bottom edge by the book's foot and an arm's bend
/// round it (`CoverLayout.overhang`), drawn over what is under it; a book read further while its cover is in view
/// grows its vine on to the new place.
struct BookVine: View, Animatable {
    var progress: Double
    let width: CGFloat
    let height: CGFloat
    /// Read or heard through: the stem is at its end and wears the bloom.
    var finished = false

    /// A new place grows the vine on to it, drawn at every step between, rather than redrawing it there.
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let p = progress, done = finished
        let plan = VineGeometry.CoverLayout(width: Double(width), height: Double(height))
        Canvas { context, _ in
            PlantPen.coverVine(context, plan: plan, progress: p, finished: done)
        }
        // taller than the cover by what hangs over its edge, and laid out as the cover alone
        .frame(width: width, height: height + CGFloat(plan.overhang))
        .frame(width: width, height: height, alignment: .top)
        .accessibilityLabel(finished ? "Finished" : "\(Int((progress * 100).rounded())) percent read")
    }
}

/// How far something has come — a book, a download, a goal, a badge — as a vine growing along the line
/// (`VineGeometry.BarLayout`): leaves as it passes each node, no two alike, a tendril curling off now and then, a bud
/// at each quarter that blossoms once it is passed, two young leaves at its tip in a soft light, seeds on a fine
/// thread the rest of the way and a bloom when it gets there. It takes the 6 points of a bar in a layout and lets its
/// leaves and flowers reach above and below it. It grows from nothing the first time it shows and grows on to each
/// new place. On a pour (`onHero`) it is white.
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
                    .frame(height: 28)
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
            PlantPen.barVine(context, plan: VineGeometry.BarLayout(width: Double(size.width), height: Double(size.height)),
                             fraction: f, ink: ink)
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
                PlantPen.bloom(c, at: VineGeometry.Point(s / 2, s / 2), size: s, edged: true, depth: 1)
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

/// How loud a flat ornament of the plant is — one family, three weights, so a mark is never louder or quieter than its
/// kind wherever it is: a **mark** leads something (the leaf before a section's head); a **rule** parts or closes
/// something (the sprig at a rule, between a page's sections, at a list's end); **trim** dresses a surface (a card's
/// corners, the bough on a pour). On paper an ornament is the seal's green; on a pour or a jacket, white. The weight is
/// the ornament's whole layer at once, so where its leaves cross they never darken.
enum PTOrnament {
    case mark, rule, trim

    func opacity(onPour: Bool) -> Double {
        switch self {
        case .mark: return onPour ? 0.92 : 1
        case .rule: return onPour ? 0.64 : 0.72
        case .trim: return onPour ? 0.2 : 0.38
        }
    }

    static func ink(onPour: Bool) -> Color { onPour ? .white : .ptAccent }
}

/// A single leaf as a mark of type, leaning up to the right, its midrib cut in: the fleuron that leads a section's
/// head. It sits on the text's baseline.
struct PTLeafMark: View {
    var size: CGFloat = 9
    var onPour = false

    var body: some View {
        let s = Double(size), drop = size * 0.06, ink = PTOrnament.ink(onPour: onPour)
        Canvas { context, _ in
            var leaf = TrimGeometry.Spray()
            leaf.leaves = [TrimGeometry.Leaf(point: VineGeometry.Point(s * 0.1, s * 0.92), angle: -0.66,
                                             length: s * 1.15)]
            PlantPen.ornament(context, leaf, colour: ink)
        }
        .frame(width: size, height: size)
        .opacity(PTOrnament.mark.opacity(onPour: onPour))
        .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - drop }
        .accessibilityHidden(true)
    }
}

/// The poured surface's trim, in place of the light's old rings: a bough hanging in over its top-trailing corner and
/// a fern rising from its bottom-leading one (`TrimGeometry.boughLimbs`, `frondLimbs`), white at the trim weight,
/// held to the light and lifted off the pour by their own soft shadow — the leaf the whole app grows, on its one loud
/// surface. Each limb sways on its own: the bough about the corner it comes in over, slowly, as a bough does in a
/// breath of air, its shoots swinging from where they leave it and a little quicker; the fern about its foot, the
/// fiddlehead under its arch about its own. All still under Reduce Motion and in Low Power Mode. It hangs in an
/// overlay on a clear base, so it takes exactly the surface's size (a hero is never made taller by it). `floor` is how
/// far above the surface's foot the fern stands: a screen-sized pour with a dock along its foot lifts it clear.
struct PTPourTrim: View {
    var floor: CGFloat = 0

    var body: some View {
        Color.clear
            .overlay {
                GeometryReader { proxy in
                    ZStack(alignment: .topLeading) {
                        bough(proxy.size)
                        fern(width: Double(proxy.size.width), height: max(Double(proxy.size.height - floor), 0))
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// The bough, swinging as one about its corner, its shoots (behind the branch they leave) swinging on it from
    /// their roots.
    private func bough(_ size: CGSize) -> some View {
        let w = Double(size.width), h = Double(size.height)
        let limbs = TrimGeometry.boughLimbs(width: w, height: h)
        let scale = TrimGeometry.boughReach(width: w, height: h).across / 200
        let shoots = Array(limbs.dropFirst().enumerated())
        return ZStack(alignment: .topLeading) {
            ForEach(shoots, id: \.offset) { shoot in
                PourLimb(limb: shoot.element, scale: scale, sway: shoot.offset == 0 ? 3 : -3.5,
                         period: 7 + Double(shoot.offset) * 1.7)
            }
            if let branch = limbs.first {
                PourLimb(limb: branch, scale: scale)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .ptSway(1.4, about: .topTrailing, period: 11)
    }

    /// The fern in a `width` × `height` frame from the surface's top: the fiddlehead under the frond's arch, then the
    /// frond, each swaying about its own foot.
    @ViewBuilder
    private func fern(width w: Double, height h: Double) -> some View {
        let limbs = TrimGeometry.frondLimbs(width: w, height: h)
        let scale = TrimGeometry.frondReach(width: w, height: h).up / 130
        if limbs.count > 1 {
            PourLimb(limb: limbs[1], scale: scale, sway: 2.6, period: 9)
        }
        if let frond = limbs.first {
            PourLimb(limb: frond, scale: scale, sway: -2, period: 13)
        }
    }
}

/// One limb of the pour's trim on a canvas of its own, only as big as the limb and its shadow, set where it grows
/// and swaying `sway` degrees each way about its pivot over `period` seconds — or, at no sway, still on whatever it
/// hangs from.
private struct PourLimb: View {
    let limb: TrimGeometry.Limb
    let scale: Double
    var sway: Double = 0
    var period: Double = 10

    var body: some View {
        let longest = limb.spray.leaves.map(\.length).max() ?? 0
        let box = TrimGeometry.box(of: limb.spray, pad: longest * 0.45 + 16 * scale + 2)
        let canvas = Canvas { context, _ in
            var c = context
            c.translateBy(x: -box.x, y: -box.y)
            PlantPen.pourOrnament(c, limb.spray, scale: scale)
        }
        .frame(width: max(box.width, 1), height: max(box.height, 1))
        .opacity(PTOrnament.trim.opacity(onPour: true) / PlantPen.pourLeafAlpha)
        Group {
            if sway == 0 {
                canvas
            } else {
                canvas.ptSway(sway, about: UnitPoint(x: box.width > 0 ? (limb.pivot.x - box.x) / box.width : 0,
                                                     y: box.height > 0 ? (limb.pivot.y - box.y) / box.height : 0),
                              period: period)
            }
        }
        .offset(x: box.x, y: box.y)
    }
}

/// A card's trim: its two cornerpieces (`TrimGeometry.cornerpieces`), a spray tooled round the top-leading corner and
/// the same turned round the bottom-trailing one, in the seal's green at the trim weight — what a binder tools into a
/// board's corners. In the card's margin, under what it holds.
struct PTCardTrim: View {
    let cornerRadius: CGFloat

    var body: some View {
        let r = Double(cornerRadius), ink = PTOrnament.ink(onPour: false)
        Canvas { context, size in
            PlantPen.ornament(context, TrimGeometry.cornerpieces(width: Double(size.width), height: Double(size.height),
                                                                 radius: r),
                              colour: ink)
        }
        .opacity(PTOrnament.trim.opacity(onPour: false))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A sprig across a rule's middle (`TrimGeometry.sprig`): a bud, a stem out to each side ending in a curl, its leaves
/// leaning out — between a jacket's title and its author, under an empty screen's title, on the year book's cover,
/// between a page's sections (`PTSectionBreak`) and at a list's end (`PTListEnd`). At the rule weight, unless it is
/// asked for another.
struct PTSprig: View {
    var width: CGFloat = 46
    /// White, on a pour or a jacket; the seal's green on paper.
    var onPour = false
    var weight: PTOrnament = .rule

    var body: some View {
        let w = Double(width), h = Double(width) * 0.3, ink = PTOrnament.ink(onPour: onPour)
        Canvas { context, _ in PlantPen.ornament(context, TrimGeometry.sprig(width: w, height: h), colour: ink) }
            .frame(width: width, height: width * 0.3)
            .opacity(weight.opacity(onPour: onPour))
            .accessibilityHidden(true)
    }
}

/// The sprig that parts a page's sections, as a printed book parts its own: centred, at the rule weight, with room
/// above and below. It goes between sections that are not already parted by a card's edge or a list — never after the
/// last.
struct PTSectionBreak: View {
    var body: some View {
        PTSprig(width: 58)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
    }
}

/// The sprig that closes a list, as a tailpiece closes a chapter: smaller than a section's break, with room above it
/// and the list's own bottom room below. Shown only under a list with something in it.
struct PTListEnd: View {
    var body: some View {
        PTSprig(width: 40)
            .frame(maxWidth: .infinity)
            .padding(.top, 14)
            .padding(.bottom, 8)
    }
}
