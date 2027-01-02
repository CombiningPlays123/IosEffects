import CoreGraphics
import Foundation

/// A corner or curve point. Handles are relative to the point.
struct PathPoint: Codable, Hashable, Sendable {
    var position: Vec2
    var tangentIn = Vec2.zero
    var tangentOut = Vec2.zero

    init(_ position: Vec2, tangentIn: Vec2 = .zero, tangentOut: Vec2 = .zero) {
        self.position = position
        self.tangentIn = tangentIn
        self.tangentOut = tangentOut
    }

    init(_ x: Double, _ y: Double) { self.init(Vec2(x: x, y: y)) }

    var isCorner: Bool { tangentIn == .zero && tangentOut == .zero }
}

/// One bezier outline: a mask, or a path in a shape layer.
struct PathShape: Codable, Hashable, Sendable {
    var points: [PathPoint] = []
    var isClosed = true

    /// How far a handle reaches to make a quarter circle of radius 1.
    static let quarterCircle = 0.552284749831

    /// Number of curves between points.
    var segmentCount: Int { isClosed && points.count > 1 ? points.count : max(points.count - 1, 0) }

    /// Only closed outlines have an inside.
    var hasArea: Bool { isClosed && points.count > 1 }

    static func rectangle(_ box: CGRect) -> PathShape {
        PathShape(points: [PathPoint(box.minX, box.minY), PathPoint(box.maxX, box.minY),
                           PathPoint(box.maxX, box.maxY), PathPoint(box.minX, box.maxY)])
    }

    static func ellipse(_ box: CGRect) -> PathShape {
        let x = box.width / 2 * quarterCircle, y = box.height / 2 * quarterCircle
        func point(_ px: Double, _ py: Double, _ dx: Double, _ dy: Double) -> PathPoint {
            PathPoint(Vec2(x: px, y: py), tangentIn: Vec2(x: -dx, y: -dy), tangentOut: Vec2(x: dx, y: dy))
        }
        return PathShape(points: [point(box.midX, box.minY, x, 0), point(box.maxX, box.midY, 0, y),
                                  point(box.midX, box.maxY, -x, 0), point(box.minX, box.midY, 0, -y)])
    }
}

extension PathShape: AnimatableValue {
    static var blendsWhole: Bool { true }

    /// Whether it's closed, then six numbers per point.
    var components: [Double] {
        [isClosed ? 1 : 0] + points.flatMap {
            [$0.position.x, $0.position.y, $0.tangentIn.x, $0.tangentIn.y, $0.tangentOut.x, $0.tangentOut.y]
        }
    }

    init(components c: [Double]) {
        isClosed = (c.first ?? 1) > 0.5
        points = stride(from: 1, to: c.count - 5, by: 6).map {
            PathPoint(Vec2(x: c[$0], y: c[$0 + 1]), tangentIn: Vec2(x: c[$0 + 2], y: c[$0 + 3]),
                      tangentOut: Vec2(x: c[$0 + 4], y: c[$0 + 5]))
        }
    }

    static func accepts(componentCount: Int) -> Bool { componentCount >= 7 && componentCount % 6 == 1 }

    /// Outlines with different numbers of points still change smoothly into each other.
    static func blend(_ a: PathShape, _ b: PathShape, _ amount: Double) -> PathShape {
        guard !a.points.isEmpty, !b.points.isEmpty else { return amount < 1 ? a : b }
        let count = max(a.points.count, b.points.count)
        let from = a.withPoints(count), to = b.withPoints(count)
        guard from.points.count == to.points.count else { return amount < 1 ? a : b }
        func mix(_ x: Vec2, _ y: Vec2) -> Vec2 { x + (y - x) * amount }
        return PathShape(points: zip(from.points, to.points).map {
            PathPoint(mix($0.position, $1.position), tangentIn: mix($0.tangentIn, $1.tangentIn),
                      tangentOut: mix($0.tangentOut, $1.tangentOut))
        }, isClosed: a.isClosed)
    }

    /// The same outline with more points, added where it's longest.
    private func withPoints(_ count: Int) -> PathShape {
        var copy = self
        while copy.points.count < count {
            guard let longest = (0..<copy.segmentCount).max(by: { copy.segment($0).length < copy.segment($1).length })
            else { return copy }
            copy.insertPoint(onSegment: longest, at: 0.5)
        }
        return copy
    }
}

// MARK: Curves

/// The cubic curve between two neighboring points.
struct PathSegment {
    var a: Vec2, b: Vec2, c: Vec2, d: Vec2

    func point(at t: Double) -> Vec2 {
        let s = 1 - t
        return a * (s * s * s) + b * (3 * s * s * t) + c * (3 * s * t * t) + d * (t * t * t)
    }

    func split(at t: Double) -> (PathSegment, PathSegment) {
        func mix(_ x: Vec2, _ y: Vec2) -> Vec2 { x + (y - x) * t }
        let ab = mix(a, b), bc = mix(b, c), cd = mix(c, d)
        let abc = mix(ab, bc), bcd = mix(bc, cd)
        let middle = mix(abc, bcd)
        return (PathSegment(a: a, b: ab, c: abc, d: middle), PathSegment(a: middle, b: bcd, c: cd, d: d))
    }

    /// The part between two positions along the curve.
    func part(from start: Double, to end: Double) -> PathSegment {
        guard end > start, end > 0 else { return PathSegment(a: point(at: start), b: point(at: start),
                                                             c: point(at: start), d: point(at: start)) }
        let front = end < 1 ? split(at: end).0 : self
        return start > 0 ? front.split(at: start / end).1 : front
    }

    var isStraight: Bool { a == b && c == d }

    private static let steps = 24

    /// Distance travelled at evenly spaced positions.
    private var distances: [Double] {
        var result = [0.0], last = a
        for step in 1...Self.steps {
            let next = point(at: Double(step) / Double(Self.steps))
            result.append(result[step - 1] + (next - last).length)
            last = next
        }
        return result
    }

    var length: Double { isStraight ? (d - a).length : distances[Self.steps] }

    /// The position that lies `distance` along the curve.
    func position(atDistance distance: Double) -> Double {
        if isStraight {
            let fraction = length > 0 ? distance / length : 0
            guard fraction > 0, fraction < 1 else { return fraction > 0 ? 1 : 0 }
            // Without handles the curve slows down at its ends: 3t² - 2t³ of the way at t.
            var low = 0.0, high = 1.0
            for _ in 0..<40 {
                let t = (low + high) / 2
                if t * t * (3 - 2 * t) < fraction { low = t } else { high = t }
            }
            return (low + high) / 2
        }
        let distances = distances
        guard let total = distances.last, total > 0 else { return 0 }
        guard distance > 0 else { return 0 }
        guard distance < total else { return 1 }
        let next = distances.firstIndex { $0 >= distance } ?? Self.steps
        let span = distances[next] - distances[next - 1]
        let fraction = span > 0 ? (distance - distances[next - 1]) / span : 0
        return (Double(next - 1) + fraction) / Double(Self.steps)
    }
}

extension PathShape {
    func segment(_ index: Int) -> PathSegment {
        let start = points[index], end = points[(index + 1) % points.count]
        return PathSegment(a: start.position, b: start.position + start.tangentOut,
                           c: end.position + end.tangentIn, d: end.position)
    }

    var segments: [PathSegment] { (0..<segmentCount).map(segment) }

    /// An outline through a chain of curves, each starting where the last one ended.
    init(segments: [PathSegment], isClosed: Bool) {
        self.isClosed = isClosed
        points = segments.map { PathPoint($0.a, tangentOut: $0.b - $0.a) }
        for (index, segment) in segments.enumerated() {
            let handle = segment.c - segment.d
            if index + 1 < points.count {
                points[index + 1].tangentIn = handle
            } else if isClosed {
                points[0].tangentIn = handle
            } else {
                points.append(PathPoint(segment.d, tangentIn: handle))
            }
        }
    }

    /// Adds a point without changing the outline.
    mutating func insertPoint(onSegment index: Int, at t: Double) {
        guard index < segmentCount else { return }
        let whole = segment(index)
        if whole.isStraight {
            // A plain corner: handles along the line would only get in the way.
            points.insert(PathPoint(whole.point(at: t)), at: index + 1)
            return
        }
        let (front, back) = whole.split(at: t)
        let next = (index + 1) % points.count
        points[index].tangentOut = front.b - front.a
        points[next].tangentIn = back.c - back.d
        points.insert(PathPoint(front.d, tangentIn: front.c - front.d, tangentOut: back.b - back.a), at: index + 1)
    }

    /// Rounds a corner evenly between its neighbors, or sharpens a rounded one.
    mutating func toggleCorner(_ index: Int) {
        guard points.indices.contains(index) else { return }
        guard points[index].isCorner else {
            points[index].tangentIn = .zero
            points[index].tangentOut = .zero
            return
        }
        let count = points.count
        let before = points[isClosed ? (index + count - 1) % count : max(index - 1, 0)].position
        let after = points[isClosed ? (index + 1) % count : min(index + 1, count - 1)].position
        let across = after - before
        guard across.length > 0 else { return }
        let direction = across * (1 / across.length), place = points[index].position
        points[index].tangentIn = direction * (-(place - before).length / 3)
        points[index].tangentOut = direction * ((after - place).length / 3)
    }

    func moved(by offset: Vec2) -> PathShape {
        var copy = self
        for index in copy.points.indices { copy.points[index].position = copy.points[index].position + offset }
        return copy
    }

    var cgPath: CGPath {
        let path = CGMutablePath()
        append(to: path)
        return path
    }

    func append(to path: CGMutablePath) {
        guard let first = points.first else { return }
        path.move(to: first.position.cgPoint)
        for segment in segments {
            if segment.isStraight {
                path.addLine(to: segment.d.cgPoint)
            } else {
                path.addCurve(to: segment.d.cgPoint, control1: segment.b.cgPoint, control2: segment.c.cgPoint)
            }
        }
        if isClosed { path.closeSubpath() }
    }
}

extension Vec2 {
    static func + (a: Vec2, b: Vec2) -> Vec2 { Vec2(x: a.x + b.x, y: a.y + b.y) }
    static func - (a: Vec2, b: Vec2) -> Vec2 { Vec2(x: a.x - b.x, y: a.y - b.y) }
    static func * (a: Vec2, b: Double) -> Vec2 { Vec2(x: a.x * b, y: a.y * b) }

    var length: Double { (x * x + y * y).squareRoot() }
    var cgPoint: CGPoint { CGPoint(x: x, y: y) }
}
