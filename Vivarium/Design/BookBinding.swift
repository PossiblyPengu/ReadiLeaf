import SwiftUI

/// A cover is a book, not a picture — the same book BookMaster draws (`.book` in its src/styles/app.css).
///
/// The corners of a bound book are nearly square, a hair softer at the fore-edge than at the spine, so the shape is
/// the book's and never the call site's. **The art is the front board and nothing else**: all of it shows, with
/// nothing laid across it but a breath of light from the top leading corner. The rest of the book is built round
/// it — at the leading edge the spine, a band of the book's width the art keeps clear of, in the cover's most
/// prominent colour (the cloth where there is no art) rolled like a cylinder, with the hinge's groove cut in its
/// trailing edge; and past the fore-edge the book's thickness: the edge of the front board, the page block (its
/// leaves running top to bottom) and the edge of the back board, narrowing as they go away. (The spine's roll and
/// the hinge groove used to be drawn over the art's first tenth, which put a crease through the lettering; and the
/// art ran to the very edge, as though a book had no spine.) Everything is in the book's own width, so a thumbnail
/// is the same book as a tile.
struct BookShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let spine = max(1, w * 0.006), fore = max(2, w * 0.02)
        return UnevenRoundedRectangle(
            cornerRadii: .init(topLeading: spine, bottomLeading: spine, bottomTrailing: fore, topTrailing: fore),
            style: .continuous
        ).path(in: rect)
    }
}

/// The light on the front board, laid over the art or the jacket: from the top leading corner, and no lines — nothing
/// bends the art.
private struct BindingLight: View {
    var body: some View {
        LinearGradient(
            stops: [
                .init(color: .white.opacity(0.10), location: 0),
                .init(color: .clear, location: 0.38),
                .init(color: .clear, location: 0.7),
                .init(color: .black.opacity(0.12), location: 1),
            ],
            startPoint: .topLeading, endPoint: .bottomTrailing)
        .allowsHitTesting(false)
    }
}

/// A cover's art as the front board. Art near the board's own shape fills it; art of another shape — an audiobook's
/// square, a letter-size PDF page — is shown whole, on a blurred, darkened copy of itself, so no letter of the title or
/// the author is cropped off (`CoverFit`).
struct BoardArt: View {
    let image: UIImage

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            let fills = CoverFit.fills(artWidth: image.size.width, artHeight: image.size.height, boardWidth: w, boardHeight: h)
            if fills {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(width: w, height: h).clipped()
                    .spineTone(SpineTone.prominent(of: image))
            } else {
                ZStack {
                    // a little larger than the board, so the blur's soft edge is past it
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(width: w, height: h)
                        .scaleEffect(1.3)
                        .blur(radius: 18)
                        .overlay { Color.black.opacity(0.3) }
                    Image(uiImage: image).resizable().scaledToFit()
                        .frame(width: w, height: h)
                }
                .frame(width: w, height: h).clipped()
                // its edge is the blurred, darkened copy: the art's colour, as dark as that is
                .spineTone(SpineTone.shown(whole: image))
            }
        }
    }
}

/// The colour a cover's spine takes, told up to `ptBound` by whatever draws the cover's face (`BoardArt`, `RemoteCover`):
/// the face knows its art, the binding does not.
struct SpineToneKey: PreferenceKey {
    static var defaultValue: Int? { nil }
    static func reduce(value: inout Int?, nextValue: () -> Int?) { value = value ?? nextValue() }
}

extension View {
    /// Say what colour (0xRRGGBB) the spine of the book this face belongs to should be.
    func spineTone(_ rgb: Int?) -> some View { preference(key: SpineToneKey.self, value: rgb) }
}

/// Where a cover's spine takes its colour: the one the cover is most — its most prominent colour (`ProminentColour`),
/// not the average of all of it, which is a mud where a cover has two colours — kept for as long as the image is, so a
/// shelf of covers reads each once.
enum SpineTone {
    /// What a blurred copy of the art is dimmed to behind the whole art (`BoardArt`).
    nonisolated static let dimmed = 0.7

    private static let prominents = NSCache<UIImage, NSNumber>()

    /// The art's most prominent colour.
    static func prominent(of image: UIImage) -> Int? {
        if let hit = prominents.object(forKey: image) { return hit.intValue }
        guard let rgb = image.prominentColour else { return nil }
        prominents.setObject(NSNumber(value: rgb), forKey: image)
        return rgb
    }

    /// The colour at the board's edge when the art is shown whole on a blurred, dimmed copy of itself: the art's
    /// colour, as dark as the copy is.
    static func shown(whole image: UIImage) -> Int? {
        prominent(of: image).map { ProminentColour.dimmed($0, to: dimmed) }
    }
}

/// What a spine is made of: the book's cloth, rolled like a cylinder — darker where it turns away at both sides, a
/// light along it — with, where `groove` is, the hinge's groove cut in its trailing edge, where it meets the front
/// board. The one surface both the flat cover's spine (`SpineEdge`) and the standing book's (`BookSolidView`) are.
struct SpineBand: View {
    /// The spine's colour (0xRRGGBB).
    let tone: Int
    var groove = true

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            Color(rgb: tone)
                .overlay {
                    LinearGradient(
                        stops: [
                            .init(color: .black.opacity(0.26), location: 0),
                            .init(color: .white.opacity(0.12), location: 0.38),
                            .init(color: .clear, location: 0.66),
                            .init(color: .black.opacity(0.22), location: 1),
                        ],
                        startPoint: .leading, endPoint: .trailing)
                }
                // the groove: a dark line with a pale lip beside it, cut in the spine's side of the hinge
                .overlay(alignment: .trailing) {
                    if groove {
                        HStack(spacing: 0) {
                            Color.white.opacity(0.16).frame(width: max(0.5, w * 0.08))
                            Color.black.opacity(0.5).frame(width: max(0.5, w * 0.14))
                        }
                        .frame(height: h)
                    }
                }
                .allowsHitTesting(false)
        }
    }
}

/// The spine of a flat cover, beside the front board and never over it: a band (`SpineBand`) of the book's width.
struct SpineEdge: View {
    /// How much of the book's width the spine takes; the board is narrowed by the same, never cropped.
    nonisolated static let fraction = CGFloat(BookBlock.spine)

    /// The spine's colour (0xRRGGBB).
    let tone: Int

    var body: some View {
        GeometryReader { proxy in
            SpineBand(tone: tone)
                .frame(width: proxy.size.width * Self.fraction, height: proxy.size.height)
        }
    }
}

/// The book's thickness past the fore-edge: the front board's edge, the page block, the back board's edge, drawn
/// in `bookWidth`'s proportions and narrowing as it goes away.
struct PageEdge: View {
    let bookWidth: CGFloat
    /// The cloth the boards are bound in (0xRRGGBB).
    let cloth: Int

    static func width(for bookWidth: CGFloat) -> CGFloat { max(2, bookWidth * 0.04) + 1 }

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            let recede = max(1, bookWidth * 0.012)
            var block = Path()
            block.move(to: .zero)
            block.addLine(to: CGPoint(x: w, y: recede))
            block.addLine(to: CGPoint(x: w, y: h - recede))
            block.addLine(to: CGPoint(x: 0, y: h))
            block.closeSubpath()
            context.clip(to: block)
            let all = CGRect(origin: .zero, size: size)
            // the paper, then its leaves
            context.fill(Path(all), with: .linearGradient(
                Gradient(colors: [Color(rgb: 0xF4ECDA), Color(rgb: 0xD3C5A6)]),
                startPoint: .zero, endPoint: CGPoint(x: w, y: 0)))
            var leaf = 0.9 as CGFloat
            while leaf < w {
                context.fill(Path(CGRect(x: leaf, y: 0, width: 0.4, height: h)),
                             with: .color(Color(red: 90 / 255, green: 70 / 255, blue: 40 / 255).opacity(0.22)))
                leaf += 1.3
            }
            // the boards stand a little proud of the pages at the head and the foot
            let lip = max(1.5, bookWidth * 0.016)
            context.fill(Path(all), with: .linearGradient(
                Gradient(stops: [
                    .init(color: Color(red: 40 / 255, green: 30 / 255, blue: 20 / 255).opacity(0.35), location: 0),
                    .init(color: .clear, location: min(0.5, lip / h)),
                    .init(color: .clear, location: max(0.5, 1 - lip / h)),
                    .init(color: Color(red: 40 / 255, green: 30 / 255, blue: 20 / 255).opacity(0.45), location: 1),
                ]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
            // the two boards' edges
            let edge = Color(rgb: BookJacket.boardEdge(cloth))
            context.fill(Path(CGRect(x: 0, y: 0, width: w * 0.18, height: h)), with: .color(edge))
            context.fill(Path(CGRect(x: w * 0.84, y: 0, width: w * 0.16, height: h)), with: .color(edge))
        }
        .allowsHitTesting(false)
    }
}

/// A library book's depth past its front board (`BookBlock`), drawn behind the board, which covers the faces' edges at
/// its own: the shadow the book throws — soft, down and to the right, away from the light, and tight under its foot,
/// where it stands — then its fore-edge and its foot: on each, the two boards' edges in the book's colour and the page
/// block between them, its leaves running along the face, and at the foot's leading end the spine's foot; each in the
/// shade of the light it is turned from (`BookBlock.light`), deepening toward the back.
struct BlockFaces: View {
    let block: BookBlock
    /// The colour of the book's spine and its boards (0xRRGGBB).
    let tone: Int

    var body: some View {
        // the canvas reaches past the book far enough that the shadow's soft edge is not cut off
        let m = CGFloat(block.shadow.blur * 2 + block.shadow.offset.length)
        Canvas { context, _ in
            context.translateBy(x: m, y: m)
            Self.draw(context, block: block, tone: tone)
        }
        .frame(width: CGFloat(block.width + block.depth.x) + m * 2, height: CGFloat(block.height + block.depth.y) + m * 2)
        .offset(x: -m, y: -m)
        .frame(width: CGFloat(block.width), height: CGFloat(block.height), alignment: .topLeading)
        .allowsHitTesting(false)
    }

    private static func draw(_ c: GraphicsContext, block b: BookBlock, tone: Int) {
        typealias Point = BookBlock.Point
        let paper = Color(rgb: 0xF4ECDA), paperBack = Color(rgb: 0xD3C5A6)
        let leafLine = Color(red: 90 / 255, green: 70 / 255, blue: 40 / 255)
        // the shade a face turned from the light is in: warm, as shadow on paper and cloth is, not grey
        let shade = Color(rgb: 0x2B1D0F)
        func shape(_ points: [Point]) -> Path {
            var path = Path()
            path.addLines(points.map { CGPoint(x: $0.x, y: $0.y) })
            path.closeSubpath()
            return path
        }
        func stroke(_ from: Point, _ to: Point, opacity: Double) {
            var path = Path()
            path.move(to: CGPoint(x: from.x, y: from.y))
            path.addLine(to: CGPoint(x: to.x, y: to.y))
            c.stroke(path, with: .color(leafLine.opacity(opacity)), lineWidth: 0.35)
        }
        let w = b.width, h = b.height, d = b.depth, bs = b.boardShare, sq = b.squareSize
        // its shadow: soft and away from the light, and tight where it stands
        let shadow = b.shadow
        c.drawLayer { layer in
            layer.addFilter(.blur(radius: shadow.blur / 2))
            layer.fill(shape(b.outline.map { $0 + shadow.offset }), with: .color(.black.opacity(0.26)))
        }
        c.drawLayer { layer in
            layer.addFilter(.blur(radius: max(0.6, d.y * 0.18)))
            layer.fill(shape(b.foot.map { $0 + Point(d.x * 0.2, d.y * 0.35) }), with: .color(.black.opacity(0.4)))
        }
        let edge = Color(rgb: BookJacket.boardEdge(tone))
        // the fore-edge — reaching in under the board's rounded corners — its boards' edges, and between them the pages,
        // their leaves running head to foot
        let fore = shape([Point(w - 2, 0), b.foreEdge[1], b.foreEdge[2], Point(w - 2, h)])
        c.fill(fore, with: .color(edge))
        c.fill(shape([b.onForeEdge(down: sq, back: bs), b.onForeEdge(down: sq, back: 1 - bs),
                      b.onForeEdge(down: h - sq, back: 1 - bs), b.onForeEdge(down: h - sq, back: bs)]),
               with: .linearGradient(Gradient(colors: [paper, paperBack]), startPoint: CGPoint(x: w, y: 0),
                                     endPoint: CGPoint(x: w + d.x, y: 0)))
        for back in stride(from: bs + 0.12, to: 1 - bs - 0.04, by: 0.28) {
            stroke(b.onForeEdge(down: sq, back: back), b.onForeEdge(down: h - sq, back: back), opacity: 0.22)
        }
        let foreShade = 1 - BookBlock.light(.foreEdge)
        c.fill(fore, with: .linearGradient(
            Gradient(colors: [shade.opacity(foreShade * 0.7), shade.opacity(foreShade * 0.95)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: h + d.y)))
        // the foot — reaching up under the board's edge — the case (the boards' edges, and the spine turned round the end
        // of the pages), the hollow behind the spine, and the page block, its end rounded and a headband along it
        let foot = shape([Point(0, h - 1.5), Point(w, h - 1.5)] + Array(b.foot.dropFirst(2)))
        c.fill(foot, with: .color(edge))
        let last = w - sq
        let tail = [b.onFoot(along: last, back: 1 - bs), b.onFoot(along: last, back: bs)]
        c.fill(shape(b.spineFoot(.inside) + tail), with: .color(shade.opacity(0.8)))
        let pagesEnd = b.spineFoot(.pages)
        c.fill(shape(pagesEnd + tail),
               with: .linearGradient(Gradient(colors: [paper, paperBack]), startPoint: CGPoint(x: 0, y: h),
                                     endPoint: CGPoint(x: 0, y: h + d.y)))
        for back in stride(from: bs + 0.16, to: 1 - bs - 0.04, by: 0.24) {
            stroke(b.onFoot(along: b.pagesEnd(back: back), back: back), b.onFoot(along: last, back: back), opacity: 0.2)
        }
        if w >= 80 {
            // the headband: a striped bead along the end of the pages, in the hollow, where there is room to see it
            var band = Path()
            band.addLines(pagesEnd.dropFirst(2).dropLast(2).map { CGPoint(x: $0.x, y: $0.y) })
            c.stroke(band, with: .color(Color(rgb: 0x7A2A2A)), style: StrokeStyle(lineWidth: b.hollow * 1.3, lineCap: .round))
            c.stroke(band, with: .color(Color(rgb: 0xE8D9B5)), style: StrokeStyle(lineWidth: b.hollow * 1.3, dash: [0.45, 0.45]))
        }
        let footShade = 1 - BookBlock.light(.foot)
        c.fill(foot, with: .linearGradient(
            Gradient(colors: [shade.opacity(footShade * 0.8), shade.opacity(min(0.6, footShade * 1.05))]),
            startPoint: CGPoint(x: 0, y: h), endPoint: CGPoint(x: 0, y: h + d.y)))
    }
}

private struct BookBinding: ViewModifier {
    let cloth: Int
    let pages: Bool
    let block: Bool
    let wrap: UIImage?

    func body(content: Content) -> some View {
        content
            // the board keeps to its own side of the spine: narrowed a few percent from the trailing edge, not cropped
            .scaleEffect(x: 1 - SpineEdge.fraction, y: 1, anchor: .trailing)
            // the face says what colour its edge is; failing that the art given, then the cloth
            .backgroundPreferenceValue(SpineToneKey.self) { told in
                SpineEdge(tone: wrap.flatMap(SpineTone.prominent(of:)) ?? told ?? cloth)
            }
            .overlay { BindingLight() }
            .clipShape(BookShape())
            // pale art (a white PDF page) still has an edge
            .overlay { BookShape().stroke(Color.black.opacity(0.22), lineWidth: 1).clipShape(BookShape()) }
            .background {
                if pages && !block {
                    GeometryReader { proxy in
                        // the thickness past the fore-edge, built round the front board
                        PageEdge(bookWidth: proxy.size.width, cloth: cloth)
                            .frame(width: PageEdge.width(for: proxy.size.width), height: proxy.size.height)
                            .offset(x: proxy.size.width - 1)
                    }
                }
            }
            // or the whole book behind the board: its fore-edge and foot, and the shadow it throws, its boards' edges
            // and its spine's foot in the spine's colour
            .backgroundPreferenceValue(SpineToneKey.self) { told in
                if block {
                    GeometryReader { proxy in
                        BlockFaces(block: BookBlock(width: Double(proxy.size.width), height: Double(proxy.size.height)),
                                   tone: wrap.flatMap(SpineTone.prominent(of:)) ?? told ?? cloth)
                    }
                }
            }
    }
}

extension View {
    /// Bind this as a book: its shape, the spine at its leading edge, and — with `pages` — its thickness past the
    /// fore-edge, the boards in `cloth` (a jacket's own, or the default for a book with art). The spine is the art's
    /// most prominent colour — told by the face (`spineTone`), or from `wrap`, the art itself — and the cloth without
    /// either. With `block`, the whole book is drawn behind the board in place of that (`BlockFaces`): a library book's
    /// fore-edge and foot as a solid on a ledge shows them, and the shadow it throws.
    func ptBound(cloth: Int = BookJacket.defaultCloth, pages: Bool = true, block: Bool = false,
                 wrap: UIImage? = nil) -> some View {
        modifier(BookBinding(cloth: cloth, pages: pages, block: block, wrap: wrap))
    }
}
