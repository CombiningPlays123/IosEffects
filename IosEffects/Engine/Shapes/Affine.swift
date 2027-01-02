import CoreGraphics
import Foundation

/// A flat move, turn and scale. Unlike `CGAffineTransform` it can be part of a cache key.
struct Affine: Hashable, Sendable {
    var a = 1.0, b = 0.0, c = 0.0, d = 1.0
    var x = 0.0, y = 0.0

    static let identity = Affine()
    static func translation(_ x: Double, _ y: Double) -> Affine { Affine(x: x, y: y) }
    static func scale(_ x: Double, _ y: Double) -> Affine { Affine(a: x, d: y) }
    static func rotation(degrees: Double) -> Affine {
        let angle = degrees * .pi / 180
        return Affine(a: cos(angle), b: sin(angle), c: -sin(angle), d: cos(angle))
    }

    /// Applies `right` first.
    static func * (left: Affine, right: Affine) -> Affine {
        let corner = left.apply(Vec2(x: right.x, y: right.y))
        let first = left.turn(Vec2(x: right.a, y: right.b)), second = left.turn(Vec2(x: right.c, y: right.d))
        return Affine(a: first.x, b: first.y, c: second.x, d: second.y, x: corner.x, y: corner.y)
    }

    func apply(_ p: Vec2) -> Vec2 { Vec2(x: a * p.x + c * p.y + x, y: b * p.x + d * p.y + y) }

    /// For directions, which don't move.
    func turn(_ p: Vec2) -> Vec2 { Vec2(x: a * p.x + c * p.y, y: b * p.x + d * p.y) }

    /// `nil` when everything is squashed flat.
    var inverse: Affine? {
        let determinant = a * d - b * c
        guard abs(determinant) > 1e-12 else { return nil }
        let turned = Affine(a: d / determinant, b: -b / determinant, c: -c / determinant, d: a / determinant)
        let corner = turned.turn(Vec2(x: x, y: y))
        return Affine(a: turned.a, b: turned.b, c: turned.c, d: turned.d, x: -corner.x, y: -corner.y)
    }

    var cgTransform: CGAffineTransform { CGAffineTransform(a: a, b: b, c: c, d: d, tx: x, ty: y) }
}

extension PathShape {
    func transformed(_ transform: Affine) -> PathShape {
        PathShape(points: points.map {
            PathPoint(transform.apply($0.position), tangentIn: transform.turn($0.tangentIn),
                      tangentOut: transform.turn($0.tangentOut))
        }, isClosed: isClosed)
    }
}
