import Foundation

/// A motion path between two keyframes, measured by distance so speed stays independent of its shape.
struct SpatialPath {
    private static let sampleCount = 128

    let length: Double
    private let controls: [[Double]]
    private let isStraight: Bool
    /// Distance travelled at each evenly spaced bezier parameter.
    private let distances: [Double]

    init(start: [Double], tangentOut: [Double]?, tangentIn: [Double]?, end: [Double]) {
        let zero = [Double](repeating: 0, count: start.count)
        let out = tangentOut ?? zero
        let into = tangentIn ?? zero
        controls = [start, Self.add(start, out), Self.add(end, into), end]
        isStraight = out == zero && into == zero

        if isStraight {
            distances = []
            length = Self.distance(start, end)
        } else {
            var total = 0.0
            var previous = start
            var table = [0.0]
            for index in 1...Self.sampleCount {
                let point = Self.point(controls, at: Double(index) / Double(Self.sampleCount))
                total += Self.distance(previous, point)
                table.append(total)
                previous = point
            }
            distances = table
            length = total
        }
    }

    /// Distances outside `0...length` (from overshooting easing) continue in a straight line.
    func point(atDistance distance: Double) -> [Double] {
        guard length > 0 else { return controls[0] }
        if isStraight {
            return Self.lerp(controls[0], controls[3], distance / length)
        }
        let last = Self.sampleCount
        if distance < 0 { return extend(from: 0, toward: 1, by: -distance) }
        if distance > length { return extend(from: last, toward: last - 1, by: distance - length) }

        var low = 0
        var high = last
        while high - low > 1 {
            let middle = (low + high) / 2
            if distances[middle] <= distance { low = middle } else { high = middle }
        }
        let span = distances[high] - distances[low]
        let fraction = span > 0 ? (distance - distances[low]) / span : 0
        return Self.point(controls, at: (Double(low) + fraction) / Double(last))
    }

    /// Continues past a path end, away from its neighboring sample.
    private func extend(from end: Int, toward neighbor: Int, by distance: Double) -> [Double] {
        let edge = Self.point(controls, at: Double(end) / Double(Self.sampleCount))
        let inner = Self.point(controls, at: Double(neighbor) / Double(Self.sampleCount))
        let step = Self.distance(edge, inner)
        guard step > 0 else { return edge }
        return Self.lerp(edge, inner, -distance / step)
    }

    private static func point(_ controls: [[Double]], at u: Double) -> [Double] {
        controls[0].indices.map {
            CubicBezier.evaluate(controls[0][$0], controls[1][$0], controls[2][$0], controls[3][$0], at: u)
        }
    }

    private static func add(_ a: [Double], _ b: [Double]) -> [Double] {
        zip(a, b).map { $0 + $1 }
    }

    private static func lerp(_ a: [Double], _ b: [Double], _ t: Double) -> [Double] {
        zip(a, b).map { $0 + ($1 - $0) * t }
    }

    private static func distance(_ a: [Double], _ b: [Double]) -> Double {
        zip(a, b).reduce(0) { $0 + ($1.0 - $1.1) * ($1.0 - $1.1) }.squareRoot()
    }
}
