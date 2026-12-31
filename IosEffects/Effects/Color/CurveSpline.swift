import Foundation

/// The smooth line through a color curve's points. It never overshoots between them.
struct CurveSpline {
    private let points: [Vec2]
    private let slopes: [Double]

    /// Points are clamped to 0...1 and sorted; extra points at the same x are dropped.
    init(_ points: [Vec2]) {
        var sorted: [Vec2] = []
        for point in points.sorted(by: { $0.x < $1.x }) where point.x - (sorted.last?.x ?? -1) > 1e-6 {
            sorted.append(Vec2(x: point.x.clamped(to: 0...1), y: point.y.clamped(to: 0...1)))
        }
        self.points = sorted
        guard sorted.count > 1 else {
            slopes = sorted.map { _ in 0 }
            return
        }
        // Fritsch-Carlson monotone tangents.
        let secants = zip(sorted, sorted.dropFirst()).map { ($1.y - $0.y) / ($1.x - $0.x) }
        slopes = sorted.indices.map { index in
            guard index > 0 else { return secants[0] }
            guard index < secants.count else { return secants[secants.count - 1] }
            let (a, b) = (secants[index - 1], secants[index])
            return a * b <= 0 ? 0 : 2 * a * b / (a + b)
        }
    }

    func value(at x: Double) -> Double {
        guard let first = points.first, let last = points.last else { return x }
        if x <= first.x { return first.y }
        if x >= last.x { return last.y }
        let end = points.firstIndex { $0.x > x } ?? points.count - 1
        let (a, b) = (points[end - 1], points[end])
        let width = b.x - a.x
        let t = (x - a.x) / width
        let u = 1 - t
        let result = (1 + 2 * t) * u * u * a.y + t * u * u * width * slopes[end - 1]
            + t * t * (3 - 2 * t) * b.y - t * t * u * width * slopes[end]
        return result.clamped(to: 0...1)
    }

    var table: [Double] { (0..<256).map { value(at: Double($0) / 255) } }
}
