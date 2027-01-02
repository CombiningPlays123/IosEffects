import Foundation

/// How something in a video moves, as found by a tracker.
struct MotionTrack: Codable, Equatable, Identifiable, Sendable {
    enum Kind: String, Codable, Sendable {
        /// Position only.
        case point
        /// Position, turn and size of an area.
        case region
        /// The whole picture, for stabilizing.
        case camera
    }

    struct Frame: Codable, Equatable, Sendable {
        /// Layer seconds.
        var time: Double
        /// Layer pixels.
        var x: Double
        var y: Double
        var scale = 1.0
        /// Degrees clockwise.
        var rotation = 0.0
        var confidence = 1.0
    }

    var id = UUID()
    var name: String
    var kind: Kind
    /// Where the tracked spot is in the frame tracking started from, which has scale 1 and no rotation.
    var origin: Vec2
    /// In order of time.
    var frames: [Frame]
    /// The effect that uses this track to steady its layer.
    var effectID: UUID?

    var timeRange: ClosedRange<Double>? {
        guard let first = frames.first, let last = frames.last else { return nil }
        return first.time...last.time
    }

    /// The frame on screen at a moment, which is the last one that has started.
    func frame(at time: Double) -> Frame? {
        frames.last { $0.time <= time + 0.001 } ?? frames.first
    }
}

extension MotionTrack.Frame {
    /// Takes a place in the starting frame to where it is in this one.
    func motion(from origin: Vec2) -> Affine {
        .translation(x, y) * .rotation(degrees: rotation) * .scale(scale, scale) * .translation(-origin.x, -origin.y)
    }

    init(time: Double, motion: Affine, origin: Vec2, confidence: Double = 1) {
        let place = motion.apply(origin)
        self.init(time: time, x: place.x, y: place.y,
                  scale: (motion.a * motion.a + motion.b * motion.b).squareRoot(),
                  rotation: atan2(motion.b, motion.a) * 180 / .pi, confidence: confidence)
    }
}
