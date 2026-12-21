import Foundation

/// A library book as the solid it is, not a picture of a cover: the front board square to the eye and the rest of the
/// book behind it — its fore-edge to the right and its foot below — as a book on a ledge stands, leant back a little
/// and turned a little to show its pages, under the light the standing book has (`BookSolid.lightDirection`: above,
/// to the left, in front). Everything is in the front board's own coordinates (its top-leading corner at 0, 0, `width`
/// by `height`), the depth drawn straight back (an oblique view, so the art on the board is never bent), and in the
/// book's own proportions, so a thumbnail is the same book as a tile. The faces past the board are turned from the
/// light, so they are its shade (`light`), and the book throws its shadow down and to the right, away from it
/// (`shadow`). Pure, so the Linux checks hold it to its shape.
struct BookBlock: Equatable {
    typealias Point = VineGeometry.Point

    /// The faces that show.
    enum Face: CaseIterable {
        case front
        /// The fore-edge: the page block's side between the two boards' edges.
        case foreEdge
        /// The foot: the bottom of the page block between the boards' edges, with the spine's foot at its leading end.
        case foot
    }

    let width: Double
    let height: Double
    /// Where the back of the book lies from its front, as drawn: to the right (the fore-edge shows) and down (the foot
    /// shows); the head and the spine's side are turned away.
    let depth: Point

    /// Degrees the book is turned to show its fore-edge, and leant back to show its foot.
    static let turn = 14.0
    static let lean = 19.0
    /// How thick a book is, a share of its width: the standing book's (`BookSolid.thickness`).
    static let thickness = 0.15
    /// How much of the book's thickness each board is, at the least, and how far the boards stand proud of the pages
    /// at the head, the foot and the fore-edge — shares of the width, as the standing book's (`BookSolid.square`).
    static let board = 0.1
    static let square = 0.01
    /// How much of the book's width the spine's roll takes on the front (`SpineEdge.fraction`): as far along the foot
    /// as the case turns round the spine.
    static let spine = 0.06

    init(width: Double, height: Double) {
        self.width = width
        self.height = height
        let t = width * Self.thickness, turn = Self.turn * .pi / 180, lean = Self.lean * .pi / 180
        // the way back through the book, turned and then leant: right by the turn, down by the lean
        depth = Point(min(max(t * sin(turn), 1.4), 6.5), min(max(t * cos(turn) * sin(lean), 1.8), 8.5))
    }

    /// A point on the fore-edge: `y` down it from the head, `back` of the way from the front board (0) to the back (1).
    func onForeEdge(down y: Double, back: Double) -> Point { Point(width + depth.x * back, y + depth.y * back) }

    /// A point on the foot: `x` along it from the spine, `back` of the way from the front board (0) to the back (1).
    func onFoot(along x: Double, back: Double) -> Point { Point(x + depth.x * back, height + depth.y * back) }

    /// The fore-edge's corners: the front board's top-trailing corner, the back's, the back's bottom-trailing, the front's.
    var foreEdge: [Point] {
        [onForeEdge(down: 0, back: 0), onForeEdge(down: 0, back: 1), onForeEdge(down: height, back: 1),
         onForeEdge(down: height, back: 0)]
    }

    /// The foot, as it shows: along the front board's edge from the spine's foot to the fore-edge, back to the back
    /// board's, and round the spine's foot to the front again (`spineFoot(.outside)`), so the spine's roll on the front
    /// runs on down into it.
    var foot: [Point] {
        let round = Array(spineFoot(.outside).reversed().dropLast())
        return [onFoot(along: 0, back: 0), onFoot(along: width, back: 0), onFoot(along: width, back: 1)] + round
    }

    /// The layers at the spine's foot, from the outside in.
    enum SpineLayer {
        /// The case: the boards' edges and, between them, the spine turned round the end of the pages.
        case outside
        /// The case's inside, round the hollow behind the spine.
        case inside
        /// The page block's end, rounded where it is sewn into the spine.
        case pages
    }

    /// How far the spine's roll reaches along the front (the band `SpineEdge` draws); how thick the case is round the
    /// spine's foot; and the hollow between it and the pages.
    var spineRoll: Double { width * Self.spine }
    var caseThickness: Double { max(0.6, spineRoll * 0.17) }
    var hollow: Double { max(0.35, spineRoll * 0.07) }

    /// One of the curves at the spine's foot (`SpineLayer`), from the front round to the back, as drawn. The outside
    /// leaves the front board's bottom-leading corner straight down — the spine's roll on the front, run on — and
    /// turns along the foot's back edge where the back board's edge begins; the case's inside and the pages' end turn
    /// the same way within it, a case's thickness and the hollow further in, between the boards' insides.
    func spineFoot(_ layer: SpineLayer, samples: Int = 14) -> [Point] {
        let (centre, along, down) = spineCurve(layer)
        return (0 ... samples).map { i in
            let phi = Double.pi / 2 * Double(i) / Double(samples)
            return Point(centre.x - along * cos(phi), centre.y + down * sin(phi))
        }
    }

    /// Where along the foot the page block ends, `back` of the way from the front board to the back: on its rounded end.
    func pagesEnd(back: Double) -> Double {
        let (centre, along, _) = spineCurve(.pages)
        let rise = min(max((back - boardShare) / (1 - 2 * boardShare), 0), 1)
        let x = centre.x - along * (1 - rise * rise).squareRoot()
        return x - depth.x * back
    }

    /// A curve at the spine's foot: the corner it turns about (where the back board's edge begins, at the depth of the
    /// layer's own start) and how far it reaches along the front and down toward the back.
    private func spineCurve(_ layer: SpineLayer) -> (centre: Point, along: Double, down: Double) {
        let corner = spineRoll + depth.x, bs = boardShare
        switch layer {
        case .outside: return (Point(corner, height), corner, depth.y)
        case .inside: return (Point(corner, height + depth.y * bs), corner - caseThickness, depth.y * (1 - 2 * bs))
        case .pages:
            return (Point(corner, height + depth.y * bs), corner - caseThickness - hollow, depth.y * (1 - 2 * bs))
        }
    }

    /// The whole book's outline, clockwise on the screen from its top-leading corner: all that it hides of what is
    /// behind it (the hull of the board, the fore-edge and the foot, its spine's foot rounded).
    var outline: [Point] {
        Self.hull([Point(0, 0), Point(width, 0), onForeEdge(down: 0, back: 1), Point(0, height)] + foot)
    }

    /// The convex hull of `points`, clockwise on the screen (y down), from its top-leading point.
    private static func hull(_ points: [Point]) -> [Point] {
        let sorted = points.sorted { $0.x != $1.x ? $0.x < $1.x : $0.y < $1.y }
        guard sorted.count > 2 else { return sorted }
        func turn(_ o: Point, _ a: Point, _ b: Point) -> Double { (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x) }
        var lower: [Point] = [], upper: [Point] = []
        for p in sorted {
            while lower.count >= 2, turn(lower[lower.count - 2], lower[lower.count - 1], p) <= 1e-12 { lower.removeLast() }
            lower.append(p)
        }
        for p in sorted.reversed() {
            while upper.count >= 2, turn(upper[upper.count - 2], upper[upper.count - 1], p) <= 1e-12 { upper.removeLast() }
            upper.append(p)
        }
        var ring = Array(lower.dropLast() + upper.dropLast())
        // clockwise on a y-down screen is a positive signed area there
        var area = 0.0
        for i in ring.indices {
            let a = ring[i], b = ring[(i + 1) % ring.count]
            area += a.x * b.y - b.x * a.y
        }
        if area < 0 { ring.reverse() }
        let start = ring.indices.min { (ring[$0].y, ring[$0].x) < (ring[$1].y, ring[$1].x) } ?? 0
        return Array(ring[start...] + ring[..<start])
    }

    /// Whether `p` is on the book — inside its outline, which is convex.
    func covers(_ p: Point) -> Bool {
        let o = outline
        for i in o.indices {
            let a = o[i], b = o[(i + 1) % o.count]
            // clockwise on a y-down screen: inside is to the right of each edge
            if (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x) < -1e-9 { return false }
        }
        return true
    }

    /// A face's outward normal, turned and leant as the book is, in the viewer's space (x right, y down, z toward the
    /// viewer).
    static func normal(_ face: Face) -> BookSolid.Point3 {
        let a = turn * .pi / 180, b = lean * .pi / 180
        func turned(_ x: Double, _ y: Double, _ z: Double) -> BookSolid.Point3 {
            // on the spine's axis, bringing the fore-edge toward the viewer; then leant back, bringing the foot round
            let x1 = x * cos(a) - z * sin(a), z1 = x * sin(a) + z * cos(a)
            return BookSolid.Point3(x: x1, y: y * cos(b) - z1 * sin(b), z: y * sin(b) + z1 * cos(b))
        }
        switch face {
        case .front: return turned(0, 0, 1)
        case .foreEdge: return turned(1, 0, 0)
        case .foot: return turned(0, 1, 0)
        }
    }

    /// How brightly a face is lit, as a share of the front board's light (`BookSolid.lit`): the board is as its art is
    /// drawn, and the faces turned from the light are that much darker.
    static func light(_ face: Face) -> Double {
        BookSolid.lit(normal: normal(face)) / BookSolid.lit(normal: normal(.front))
    }

    /// The shadow the book throws on what it stands against: the way it falls — down and to the right, away from the
    /// light, as far as the book is thick, and never into the next book along a shelf — and how soft it is.
    var shadow: (offset: Point, blur: Double) {
        let l = BookSolid.lightDirection, t = width * Self.thickness
        let away = Point(-l.x, -l.y).unit
        return (away * min(t * 0.42, 6), min(max(2, t * 0.36), 7))
    }

    /// How far each board is into the book from its outside, and how far the boards stand proud of the pages, as
    /// drawn: never thinner than a line shows.
    var boardShare: Double { min(0.3, max(Self.board, 0.55 / max(depth.length, 1e-9))) }
    var squareSize: Double { max(0.6, width * Self.square) }
}
