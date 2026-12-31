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

/// How a bezier keyframe keeps its two sides in line with each other.
enum KeyframeSmoothing: String, Codable, Sendable {
    /// Handles are recalculated whenever neighboring keyframes change.
    case auto
    /// Handles are set by hand, but both sides share one speed.
    case continuous
}

enum KeyframeSide: Sendable {
    case incoming, outgoing
}

/// The choices in the interpolation menu.
enum KeyframeStyle: String, CaseIterable, Identifiable {
    case linear, bezier, continuousBezier, autoBezier, hold

    var id: Self { self }

    var title: String {
        switch self {
        case .linear: "Linear"
        case .bezier: "Bezier"
        case .continuousBezier: "Continuous Bezier"
        case .autoBezier: "Auto Bezier"
        case .hold: "Hold"
        }
    }
}

/// Everything about a keyframe that doesn't depend on the type of its value.
struct KeyframeTiming: Equatable, Sendable {
    var interpolationIn: KeyframeInterpolation
    var interpolationOut: KeyframeInterpolation
    var easeIn: [TemporalEase]
    var easeOut: [TemporalEase]
    var smoothing: KeyframeSmoothing?

    func interpolation(_ side: KeyframeSide) -> KeyframeInterpolation {
        side == .incoming ? interpolationIn : interpolationOut
    }

    func ease(_ side: KeyframeSide, component: Int) -> TemporalEase {
        let list = side == .incoming ? easeIn : easeOut
        return list.indices.contains(component) ? list[component] : list.last ?? .easy
    }

    mutating func setEases(_ eases: [TemporalEase], side: KeyframeSide) {
        if side == .incoming {
            easeIn = eases
            interpolationIn = .bezier
        } else {
            easeOut = eases
            interpolationOut = .bezier
        }
    }

    mutating func applyEasyEase(incoming: Bool, outgoing: Bool) {
        smoothing = nil
        if incoming { setEases([.easy], side: .incoming) }
        if outgoing { setEases([.easy], side: .outgoing) }
    }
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
    /// `nil` when each side is independent. Optional so that older projects still open.
    var smoothing: KeyframeSmoothing?
    /// Motion path tangents, relative to `value`. Used only by spatial properties.
    var tangentIn: Value?
    var tangentOut: Value?

    init(time: Double, value: Value, interpolation: KeyframeInterpolation = .linear) {
        self.time = time
        self.value = value
        self.interpolationIn = interpolation
        self.interpolationOut = interpolation
    }

    var timing: KeyframeTiming {
        get {
            KeyframeTiming(interpolationIn: interpolationIn, interpolationOut: interpolationOut,
                           easeIn: easeIn, easeOut: easeOut, smoothing: smoothing)
        }
        set {
            interpolationIn = newValue.interpolationIn
            interpolationOut = newValue.interpolationOut
            easeIn = newValue.easeIn
            easeOut = newValue.easeOut
            smoothing = newValue.smoothing
        }
    }

    mutating func applyEasyEase(in easeInSide: Bool = true, out easeOutSide: Bool = true) {
        timing.applyEasyEase(incoming: easeInSide, outgoing: easeOutSide)
    }
}
