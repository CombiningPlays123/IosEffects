import CoreGraphics
import Foundation

/// A shape layer worked out for one moment: outlines, and how to paint them. Equal drawings look the same, so
/// finished pictures can be reused.
struct ShapeDrawing: Hashable {
    struct Stroke: Hashable {
        var width: Double
        var cap: Int
        var join: Int
        var dash: Double
        var gap: Double
        var dashOffset: Double

        var lineCap: CGLineCap { [CGLineCap.butt, .round, .square][cap.clamped(to: 0...2)] }
        var lineJoin: CGLineJoin { ShapeDrawing.lineJoin(join) }
    }

    struct Gradient: Hashable {
        var isRadial: Bool
        var start: Vec2
        var end: Vec2
        var startColor: RGBA
        var endColor: RGBA
        var midpoint: Double
    }

    struct Paint: Hashable {
        /// Indices into `outlines`.
        var outlines: [Int]
        var color: RGBA
        var gradient: Gradient?
        /// `nil` for fills.
        var stroke: Stroke?
        var cutsOverlaps: Bool
        var opacity: Double
        /// From the group the paint is in to the layer. Scaling a group scales its strokes and gradients too.
        var transform = Affine.identity
    }

    /// Each entry is one shape, which can have several outlines.
    var outlines: [[PathShape]] = []
    /// Topmost first.
    var paints: [Paint] = []

    private static let maxPaints = 2000

    static func lineJoin(_ index: Int) -> CGLineJoin { [CGLineJoin.miter, .round, .bevel][index.clamped(to: 0...2)] }

    /// `values` reads an item's parameters at the moment to draw.
    init(_ items: [ShapeItem], time: Double, values: (ShapeItem) -> EffectValues) {
        for item in items where item.isEnabled {
            let v = values(item)
            switch item.kind {
            case .group:
                add(ShapeDrawing(item.items, time: time, values: values), transform: Self.transform(v),
                    opacity: v.number("opacity") / 100)
            case .rectangle, .ellipse:
                let size = v.point("size"), center = v.point("position")
                let box = CGRect(x: center.x - size.x / 2, y: center.y - size.y / 2, width: size.x, height: size.y)
                outlines.append([item.kind == .ellipse ? .ellipse(box)
                                 : .roundedRectangle(box, radius: v.number("roundness"))])
            case .star:
                let center = v.point("position")
                let star = PathShape.star(
                    points: v.number("points"), outerRadius: v.number("outerRadius"),
                    innerRadius: v.choice("type") == 0 ? v.number("innerRadius") : nil,
                    outerRoundness: v.number("outerRoundness"), innerRoundness: v.number("innerRoundness"))
                outlines.append([star.transformed(.translation(center.x, center.y)
                                                  * .rotation(degrees: v.number("rotation")))])
            case .path:
                outlines.append([v.path("path")])
            case .fill, .stroke, .gradientFill, .gradientStroke:
                paints.append(Self.paint(item.kind, v, outlines: Array(outlines.indices)))
            case .trim:
                trim(v)
            case .repeater:
                duplicate(v)
            case .offset:
                let join = Self.lineJoin(v.choice("join"))
                outlines = outlines.map { PathShape.offset($0, by: v.number("amount"), join: join) }
            case .roundCorners:
                outlines = outlines.map { $0.map { $0.roundingCorners(radius: v.number("radius")) } }
            case .wiggle:
                wiggle(v, time: time, id: item.id)
            }
        }
    }

    /// A group's place inside what holds it.
    static func transform(_ v: EffectValues) -> Affine {
        let position = v.point("position"), scale = v.point("scale") / 100, anchor = v.point("anchor")
        return .translation(position.x, position.y) * .rotation(degrees: v.number("rotation"))
            * .scale(scale.x, scale.y) * .translation(-anchor.x, -anchor.y)
    }

    private mutating func add(_ inner: ShapeDrawing, transform: Affine, opacity: Double) {
        guard paints.count + inner.paints.count <= Self.maxPaints else { return }
        let first = outlines.count
        outlines += inner.outlines.map { $0.map { $0.transformed(transform) } }
        paints += inner.paints.map {
            var paint = $0
            paint.outlines = paint.outlines.map { $0 + first }
            paint.transform = transform * paint.transform
            paint.opacity *= opacity
            return paint
        }
    }

    private static func paint(_ kind: ShapeItem.Kind, _ v: EffectValues, outlines: [Int]) -> Paint {
        func color(_ id: String, opacity: String? = nil) -> RGBA {
            let color = v.color(id)
            return RGBA(r: Double(color.x), g: Double(color.y), b: Double(color.z),
                        a: opacity.map { v.number($0) / 100 } ?? 1)
        }
        var paint = Paint(outlines: outlines, color: color("color"), cutsOverlaps: v.choice("rule") == 1,
                          opacity: v.number("opacity") / 100)
        if kind == .gradientFill || kind == .gradientStroke {
            let start = v.point("start"), end = v.point("end")
            paint.gradient = Gradient(isRadial: v.choice("type") == 1, start: Vec2(x: start.x, y: start.y),
                                      end: Vec2(x: end.x, y: end.y),
                                      startColor: color("startColor", opacity: "startOpacity"),
                                      endColor: color("endColor", opacity: "endOpacity"),
                                      midpoint: v.number("midpoint") / 100)
        }
        if kind == .stroke || kind == .gradientStroke {
            paint.stroke = Stroke(width: v.number("width"), cap: v.choice("cap"), join: v.choice("join"),
                                  dash: v.number("dash"), gap: v.number("gap"), dashOffset: v.number("dashOffset"))
        }
        return paint
    }

    // MARK: Changing outlines

    private mutating func trim(_ v: EffectValues) {
        let a = v.number("start") / 100, b = v.number("end") / 100
        let span = abs(b - a), turn = min(a, b) + v.number("offset") / 360
        let start = turn - turn.rounded(.down)
        guard span < 1 - 1e-9 else { return }
        if v.choice("order") == 0 {
            outlines = outlines.map { $0.flatMap { $0.trimmed(from: start, to: start + span) } }
            return
        }
        // One long line through every outline in turn.
        let total = outlines.joined().reduce(0) { $0 + $1.length }
        guard total > 0 else { return }
        var travelled = 0.0
        outlines = outlines.map { shape in
            shape.flatMap { outline -> [PathShape] in
                let length = outline.length
                let first = travelled / total, share = length / total
                travelled += length
                guard share > 0 else { return [] }
                return [0.0, 1.0].flatMap { lap -> [PathShape] in
                    let low = ((start - lap - first) / share).clamped(to: 0...1)
                    let high = ((start + span - lap - first) / share).clamped(to: 0...1)
                    return outline.trimmed(from: low, to: high)
                }
            }
        }
    }

    private mutating func duplicate(_ v: EffectValues) {
        let count = Int(v.number("copies")), original = self
        outlines = []
        paints = []
        let anchor = v.point("anchor"), step = v.point("position"), scale = v.point("scale") / 100
        // Negative scales flip every other copy.
        func power(_ base: Double, _ exponent: Double) -> Double {
            let size = pow(max(abs(base), 1e-6), exponent)
            return base < 0 && Int(exponent.rounded(.down)).isMultiple(of: 2) == false ? -size : size
        }
        let copies = Array(0..<count)
        for index in v.choice("stacking") == 0 ? copies : copies.reversed() {
            let n = Double(index) + v.number("offset")
            let fraction = count > 1 ? Double(index) / Double(count - 1) : 0
            let opacity = v.number("startOpacity") + (v.number("endOpacity") - v.number("startOpacity")) * fraction
            add(original, transform: .translation(anchor.x + step.x * n, anchor.y + step.y * n)
                * .rotation(degrees: v.number("rotation") * n) * .scale(power(scale.x, n), power(scale.y, n))
                * .translation(-anchor.x, -anchor.y), opacity: opacity / 100)
        }
    }

    private mutating func wiggle(_ v: EffectValues, time: Double, id: UUID) {
        let own = withUnsafeBytes(of: id.uuid) { $0.loadUnaligned(as: UInt64.self) }
        let seed = own ^ SmoothNoise.mix(UInt64(max(v.number("seed"), 0)))
        let moment = time * v.number("speed") + v.number("timePhase") / 360
        var outline: UInt64 = 0
        outlines = outlines.map { shape in
            shape.map {
                outline += 1
                let base = SmoothNoise.mix(seed &+ outline)
                return $0.wiggled(size: v.number("size"), detail: Int(v.number("detail")), isSmooth: v.isOn("smooth"),
                                  correlation: v.number("correlation") / 100) { point, axis in
                    SmoothNoise.value(at: moment, seed: base &+ UInt64((point + 1) * 2 + axis))
                }
            }
        }
    }

    // MARK: Painting

    /// A paint's outlines in the paint's own space.
    private func path(for paint: Paint) -> CGPath? {
        guard let inverse = paint.transform.inverse else { return nil }
        let path = CGMutablePath()
        for index in paint.outlines {
            for outline in outlines[index] { outline.transformed(inverse).append(to: path) }
        }
        return path.isEmpty ? nil : path
    }

    /// Everything painted, in layer pixels from the layer's center. `nil` when there's nothing to see.
    var bounds: CGRect? {
        var result = CGRect.null
        for paint in paints where paint.opacity > 0 {
            guard let path = path(for: paint) else { continue }
            var box = path.boundingBoxOfPath
            if let stroke = paint.stroke, stroke.width > 0 {
                box = path.copy(strokingWithWidth: stroke.width, lineCap: stroke.lineCap, lineJoin: stroke.lineJoin,
                                miterLimit: 10).boundingBoxOfPath
            }
            result = result.union(box.applying(paint.transform.cgTransform))
        }
        return result.isNull || result.isInfinite || result.width <= 0 || result.height <= 0 ? nil : result
    }

    func draw(in context: CGContext) {
        for paint in paints.reversed() {
            guard let path = path(for: paint), paint.opacity > 0 else { continue }
            context.saveGState()
            defer { context.restoreGState() }
            context.concatenate(paint.transform.cgTransform)
            context.setAlpha(paint.opacity.clamped(to: 0...1))
            context.addPath(path)
            let rule: CGPathFillRule = paint.cutsOverlaps ? .evenOdd : .winding
            if let stroke = paint.stroke {
                guard stroke.width > 0 else { continue }
                context.setLineWidth(stroke.width)
                context.setLineCap(stroke.lineCap)
                context.setLineJoin(stroke.lineJoin)
                context.setMiterLimit(10)
                if stroke.dash > 0 {
                    context.setLineDash(phase: stroke.dashOffset, lengths: [stroke.dash, stroke.gap > 0 ? stroke.gap : stroke.dash])
                }
                if let gradient = paint.gradient {
                    context.replacePathWithStrokedPath()
                    context.clip()
                    gradient.draw(in: context)
                } else {
                    context.setStrokeColor(paint.color.cgColor)
                    context.strokePath()
                }
            } else if let gradient = paint.gradient {
                context.clip(using: rule)
                gradient.draw(in: context)
            } else {
                context.setFillColor(paint.color.cgColor)
                context.fillPath(using: rule)
            }
        }
    }
}

private extension ShapeDrawing.Gradient {
    func draw(in context: CGContext) {
        let middle = RGBA(components: zip(startColor.components, endColor.components).map { ($0 + $1) / 2 })
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let gradient = CGGradient(colorsSpace: space, colors: [startColor, middle, endColor].map(\.cgColor) as CFArray,
                                        locations: [0, midpoint, 1]) else { return }
        let options: CGGradientDrawingOptions = [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        if isRadial {
            context.drawRadialGradient(gradient, startCenter: start.cgPoint, startRadius: 0, endCenter: start.cgPoint,
                                       endRadius: max((end - start).length, 0.001), options: options)
        } else {
            context.drawLinearGradient(gradient, start: start.cgPoint, end: end.cgPoint, options: options)
        }
    }
}
