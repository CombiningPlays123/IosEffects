import Foundation

enum KeyframeInterpolation: String, Codable, CaseIterable, Sendable {
    case linear, bezier, hold
}

/// One side of a keyframe's temporal handle.
struct TemporalEase: Codable, Equatable, Sendable {
    /// Units per second. For spatial properties: distance along the motion path per second.
    var speed: Double
    /// Handle length as a fraction (0...1) of the segment's duration.
    var influence: Double

    static let easy = TemporalEase(speed: 0, influence: 1.0 / 3.0)
}

struct Keyframe<Value: AnimatableValue>: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    /// Seconds.
    var time: Double
    var value: Value
    var interpolationIn: KeyframeInterpolation = .linear
    var interpolationOut: KeyframeInterpolation = .linear
    /// One entry per component, or a single entry shared by all of them.
    var easeIn: [TemporalEase] = [.easy]
    var easeOut: [TemporalEase] = [.easy]
    /// Motion path tangents, relative to `value`. Used only by spatial properties.
    var tangentIn: Value?
    var tangentOut: Value?

    init(time: Double, value: Value, interpolation: KeyframeInterpolation = .linear) {
        self.time = time
        self.value = value
        self.interpolationIn = interpolation
        self.interpolationOut = interpolation
    }

    func ease(in component: Int) -> TemporalEase {
        easeIn.indices.contains(component) ? easeIn[component] : easeIn.last ?? .easy
    }

    func ease(out component: Int) -> TemporalEase {
        easeOut.indices.contains(component) ? easeOut[component] : easeOut.last ?? .easy
    }

    mutating func applyEasyEase(in easeInSide: Bool = true, out easeOutSide: Bool = true) {
        if easeInSide {
            interpolationIn = .bezier
            easeIn = [.easy]
        }
        if easeOutSide {
            interpolationOut = .bezier
            easeOut = [.easy]
        }
    }
}
