import CoreGraphics
import Foundation

/// What shape layers can do to outlines.
extension PathShape {
    // MARK: Ready-made outlines

    static func roundedRectangle(_ box: CGRect, radius: Double) -> PathShape {
        let radius = radius.clamped(to: 0...max(min(box.width, box.height) / 2, 0))
        return radius > 0 ? rectangle(box).roundingCorners(radius: radius) : rectangle(box)
    }

    /// A star, or a polygon when there's no inner radius. Roundness is in percent.
    static func star(points: Double, outerRadius: Double, innerRadius: Double?, outerRoundness: Double = 0,
                     innerRoundness: Double = 0) -> PathShape {
        let sides = max(points.rounded(.down), 3), isStar = innerRadius != nil
        let count = Int(sides) * (isStar ? 2 : 1)
        let step = 2 * Double.pi / Double(count)
        return PathShape(points: (0..<count).map { index in
            let isInner = isStar && index % 2 == 1
            let radius = isInner ? innerRadius ?? 0 : outerRadius
            let angle = Double(index) * step - .pi / 2
            let reach = radius * step / 2 * (isInner ? innerRoundness : outerRoundness) / 100
            let direction = Vec2(x: -sin(angle), y: cos(angle))
            return PathPoint(Vec2(x: cos(angle) * radius, y: sin(angle) * radius),
                             tangentIn: direction * -reach, tangentOut: direction * reach)
        })
    }

    // MARK: Trim

    var length: Double { segments.reduce(0) { $0 + $1.length } }

    /// The part between two fractions of the length. `end` can run past 1: closed outlines carry on through their
    /// first point, and open ones start again in a second piece.
    func trimmed(from start: Double, to end: Double) -> [PathShape] {
        guard end - start > 1e-9 else { return [] }
        if end - start >= 1 - 1e-9 { return [self] }
        let all = segments, total = length
        if isClosed { return Self.piece(of: all + all, from: start * total, to: end * total) }
        return Self.piece(of: all, from: start * total, to: min(end, 1) * total)
            + (end > 1 ? Self.piece(of: all, from: 0, to: (end - 1) * total) : [])
    }

    /// The stretch between two distances.
    private static func piece(of segments: [PathSegment], from start: Double, to end: Double) -> [PathShape] {
        var kept: [PathSegment] = [], travelled = 0.0
        for segment in segments {
            let length = segment.length
            let low = max(start - travelled, 0), high = min(end - travelled, length)
            if high - low > 1e-9 {
                kept.append(segment.part(from: segment.position(atDistance: low), to: segment.position(atDistance: high)))
            }
            travelled += length
        }
        return kept.isEmpty ? [] : [PathShape(segments: kept, isClosed: false)]
    }

    // MARK: Round corners

    func roundingCorners(radius: Double) -> PathShape {
        let all = segments
        guard radius > 0, all.count > 1 else { return self }
        let lengths = all.map(\.length)
        /// How much to cut off around each segment's starting point.
        let cuts = all.indices.map { index -> Double in
            guard index > 0 || isClosed else { return 0 }
            let before = (index + all.count - 1) % all.count
            let turn = all[before].endDirection.x * all[index].startDirection.y
                - all[before].endDirection.y * all[index].startDirection.x
            let along = all[before].endDirection.x * all[index].startDirection.x
                + all[before].endDirection.y * all[index].startDirection.y
            guard abs(turn) > 0.01 || along < 0 else { return 0 }
            return min(radius, lengths[before] / 2, lengths[index] / 2)
        }
        func cut(after index: Int) -> Double {
            index + 1 < all.count ? cuts[index + 1] : isClosed ? cuts[0] : 0
        }
        let short = all.indices.map { index in
            all[index].part(from: all[index].position(atDistance: cuts[index]),
                            to: all[index].position(atDistance: lengths[index] - cut(after: index)))
        }
        var result: [PathSegment] = []
        for index in all.indices {
            result.append(short[index])
            guard cut(after: index) > 0 else { continue }
            let corner = all[index].d, from = short[index].d, to = short[(index + 1) % all.count].a
            result.append(PathSegment(a: from, b: from + (corner - from) * Self.quarterCircle,
                                      c: to + (corner - to) * Self.quarterCircle, d: to))
        }
        // Where two cuts meet in the middle of an edge, nothing is left between them.
        return PathShape(segments: result.filter { $0.length > 1e-6 }, isClosed: isClosed)
    }

    // MARK: Wiggle

    /// Shakes the outline. `noise` gives a value from -1 to 1 for a point and axis; point -1 is shared by all.
    func wiggled(size: Double, detail: Int, isSmooth: Bool, correlation: Double,
                 noise: (Int, Int) -> Double) -> PathShape {
        guard size > 0, segmentCount > 0 else { return self }
        var places: [Vec2] = []
        for segment in segments {
            for step in 0...detail { places.append(segment.point(at: Double(step) / Double(detail + 1))) }
        }
        if !isClosed, let last = points.last { places.append(last.position) }
        let shared = Vec2(x: noise(-1, 0), y: noise(-1, 1))
        for index in places.indices {
            let own = Vec2(x: noise(index, 0), y: noise(index, 1))
            places[index] = places[index] + (own + (shared - own) * correlation) * size
        }
        let count = places.count
        return PathShape(points: places.indices.map { index in
            guard isSmooth else { return PathPoint(places[index]) }
            let before = places[isClosed ? (index + count - 1) % count : max(index - 1, 0)]
            let after = places[isClosed ? (index + 1) % count : min(index + 1, count - 1)]
            let handle = (after - before) * (1.0 / 6)
            return PathPoint(places[index], tangentIn: handle * -1, tangentOut: handle)
        }, isClosed: isClosed)
    }

    // MARK: Offset

    /// Grows or shrinks a set of outlines that belong together.
    static func offset(_ shapes: [PathShape], by amount: Double, join: CGLineJoin) -> [PathShape] {
        guard abs(amount) > 1e-6 else { return shapes }
        let path = CGMutablePath()
        for shape in shapes { shape.append(to: path) }
        let isOpen = shapes.allSatisfy { !$0.isClosed }
        let area = path.normalized(using: .winding)
        let edge = path.copy(strokingWithWidth: abs(amount) * 2, lineCap: .butt, lineJoin: join, miterLimit: 10)
        if isOpen { return PathShape.shapes(from: edge.normalized(using: .winding)) }
        return PathShape.shapes(from: amount > 0 ? area.union(edge, using: .winding) : area.subtracting(edge, using: .winding))
    }

    static func shapes(from path: CGPath) -> [PathShape] {
        var result: [PathShape] = []
        var segments: [PathSegment] = []
        var start = Vec2.zero, current = Vec2.zero
        func finish(isClosed: Bool) {
            if isClosed, (start - current).length > 1e-6 {
                segments.append(PathSegment(a: current, b: current, c: start, d: start))
            }
            if !segments.isEmpty { result.append(PathShape(segments: segments, isClosed: isClosed)) }
            segments = []
        }
        func add(_ b: Vec2, _ c: Vec2, _ d: Vec2) {
            if (d - current).length > 1e-9 || (b - current).length > 1e-9 {
                segments.append(PathSegment(a: current, b: b, c: c, d: d))
            }
            current = d
        }
        path.applyWithBlock { pointer in
            let element = pointer.pointee
            func point(_ index: Int) -> Vec2 { Vec2(x: element.points[index].x, y: element.points[index].y) }
            switch element.type {
            case .moveToPoint:
                finish(isClosed: false)
                start = point(0)
                current = start
            case .addLineToPoint:
                add(current, point(0), point(0))
            case .addQuadCurveToPoint:
                let middle = point(0), end = point(1)
                add(current + (middle - current) * (2.0 / 3), end + (middle - end) * (2.0 / 3), end)
            case .addCurveToPoint:
                add(point(0), point(1), point(2))
            case .closeSubpath:
                finish(isClosed: true)
                current = start
            @unknown default:
                break
            }
        }
        finish(isClosed: false)
        return result
    }
}

extension PathSegment {
    var startDirection: Vec2 { Self.direction([b - a, c - a, d - a]) }
    var endDirection: Vec2 { Self.direction([d - c, d - b, d - a]) }

    private static func direction(_ candidates: [Vec2]) -> Vec2 {
        guard let first = candidates.first(where: { $0.length > 1e-9 }) else { return .zero }
        return first * (1 / first.length)
    }
}
