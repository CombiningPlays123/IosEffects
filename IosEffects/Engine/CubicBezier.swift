import Foundation

enum CubicBezier {
    /// One coordinate of a cubic bezier at parameter `u`.
    static func evaluate(_ p0: Double, _ p1: Double, _ p2: Double, _ p3: Double, at u: Double) -> Double {
        let v = 1 - u
        return v * v * v * p0 + 3 * v * v * u * p1 + 3 * v * u * u * p2 + u * u * u * p3
    }

    static func derivative(_ p0: Double, _ p1: Double, _ p2: Double, _ p3: Double, at u: Double) -> Double {
        let v = 1 - u
        return 3 * v * v * (p1 - p0) + 6 * v * u * (p2 - p1) + 3 * u * u * (p3 - p2)
    }

    /// Finds `u` where a curve from 0 to 1 with inner control points `x1`, `x2` (both in 0...1) reaches `x`.
    static func solve(x: Double, x1: Double, x2: Double) -> Double {
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        var low = 0.0
        var high = 1.0
        var u = x
        // Newton's method, falling back to bisection whenever a step leaves the bracket.
        for _ in 0..<60 {
            let error = evaluate(0, x1, x2, 1, at: u) - x
            if abs(error) < 1e-12 { break }
            if error > 0 { high = u } else { low = u }
            let slope = derivative(0, x1, x2, 1, at: u)
            let next = abs(slope) > 1e-9 ? u - error / slope : .infinity
            u = next > low && next < high ? next : (low + high) / 2
        }
        return u
    }
}
