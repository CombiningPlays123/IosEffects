import Foundation

/// A value that can be keyframed. Interpolation works on its numeric components.
protocol AnimatableValue: Codable, Equatable, Sendable {
    var components: [Double] { get }
    /// `components` always has the same count that the type's own `components` returns.
    init(components: [Double])
    /// Whether the value changes as one piece, with a single speed, instead of number by number.
    static var blendsWhole: Bool { get }
    /// Whether `components` of this length can be a value, for types whose length varies.
    static func accepts(componentCount: Int) -> Bool
    static func blend(_ a: Self, _ b: Self, _ amount: Double) -> Self
}

extension AnimatableValue {
    static var blendsWhole: Bool { false }
    static func accepts(componentCount: Int) -> Bool { false }
    static func blend(_ a: Self, _ b: Self, _ amount: Double) -> Self {
        Self(components: zip(a.components, b.components).map { $0 + ($1 - $0) * amount })
    }
}

extension Double: AnimatableValue {
    var components: [Double] { [self] }
    init(components: [Double]) { self = components[0] }
}

struct Vec2: AnimatableValue, Hashable {
    var x: Double
    var y: Double

    static let zero = Vec2(x: 0, y: 0)

    init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    var components: [Double] { [x, y] }
    init(components: [Double]) { self.init(x: components[0], y: components[1]) }
}

struct Vec3: AnimatableValue, Hashable {
    var x: Double
    var y: Double
    var z: Double

    static let zero = Vec3(x: 0, y: 0, z: 0)

    init(x: Double, y: Double, z: Double = 0) {
        self.x = x
        self.y = y
        self.z = z
    }

    var components: [Double] { [x, y, z] }
    init(components: [Double]) { self.init(x: components[0], y: components[1], z: components[2]) }
}

/// sRGB color with straight (unpremultiplied) alpha.
struct RGBA: AnimatableValue, Hashable {
    var r: Double
    var g: Double
    var b: Double
    var a: Double

    static let black = RGBA(r: 0, g: 0, b: 0)
    static let white = RGBA(r: 1, g: 1, b: 1)

    init(r: Double, g: Double, b: Double, a: Double = 1) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    /// `0xRRGGBB`
    init(hex: UInt32, a: Double = 1) {
        self.init(r: Double((hex >> 16) & 0xFF) / 255,
                  g: Double((hex >> 8) & 0xFF) / 255,
                  b: Double(hex & 0xFF) / 255,
                  a: a)
    }

    var components: [Double] { [r, g, b, a] }
    init(components: [Double]) {
        self.init(r: components[0], g: components[1], b: components[2], a: components[3])
    }
}
