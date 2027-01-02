import Foundation

/// Ready-made time remaps. Each one shows the same stretch of source in the same time, at a changing speed.
enum SpeedRamp: String, CaseIterable, Identifiable {
    case speedUp, slowDown, heroMoment, rush, pulse, fastStart, fastFinish, reverse

    var id: Self { self }

    var title: String {
        switch self {
        case .speedUp: "Speed Up"
        case .slowDown: "Slow Down"
        case .heroMoment: "Hero Moment"
        case .rush: "Rush"
        case .pulse: "Pulse"
        case .fastStart: "Fast Start"
        case .fastFinish: "Fast Finish"
        case .reverse: "Reverse"
        }
    }

    /// Relative speed at points along the layer, from 0 to 1.
    private var points: [(time: Double, speed: Double)] {
        switch self {
        case .speedUp: [(0, 0.3), (0.5, 0.6), (1, 2.5)]
        case .slowDown: [(0, 2.5), (0.5, 0.6), (1, 0.3)]
        case .heroMoment: [(0, 2.5), (0.3, 2.5), (0.42, 0.3), (0.65, 0.3), (0.78, 2.5), (1, 2.5)]
        case .rush: [(0, 0.4), (0.35, 0.4), (0.5, 4), (0.65, 0.4), (1, 0.4)]
        case .pulse: [(0, 0.3), (0.17, 3), (0.33, 0.3), (0.5, 3), (0.67, 0.3), (0.83, 3), (1, 0.3)]
        case .fastStart: [(0, 5), (0.25, 0.5), (1, 0.5)]
        case .fastFinish: [(0, 0.5), (0.75, 0.5), (1, 5)]
        case .reverse: [(0, 1), (1, 1)]
        }
    }

    /// Maps layer seconds in `range` to source seconds covering the same range.
    func remap(over range: ClosedRange<Double>) -> AnimatableProperty<Double> {
        let points = points
        let duration = range.upperBound - range.lowerBound
        var travelled = [0.0]
        for (a, b) in zip(points, points.dropFirst()) {
            travelled.append(travelled[travelled.count - 1] + (a.speed + b.speed) / 2 * (b.time - a.time))
        }
        let total = travelled[travelled.count - 1]
        var property = AnimatableProperty(range.lowerBound)
        for (point, distance) in zip(points, travelled) {
            let direction = self == .reverse ? -1.0 : 1
            let start = self == .reverse ? range.upperBound : range.lowerBound
            var keyframe = Keyframe(time: range.lowerBound + point.time * duration,
                                    value: start + direction * distance / total * duration)
            // With handles a third long, the speed runs straight from one keyframe to the next.
            let ease = TemporalEase(speed: direction * point.speed / total, influence: 1.0 / 3)
            keyframe.timing.setEases([ease], side: .incoming)
            keyframe.timing.setEases([ease], side: .outgoing)
            property.insert(keyframe)
        }
        return property
    }
}

extension Layer {
    /// Only compositions and videos have a time of their own to remap.
    var supportsTimeRemap: Bool { if case .precomp = content { true } else { footage?.kind == .video } }

    /// The layer's visible stretch in layer seconds.
    var layerTimeRange: ClosedRange<Double> {
        layerTime(at: inPoint)...max(layerTime(at: outPoint), layerTime(at: inPoint) + 0.001)
    }

    /// For key paths, which can't reach inside an optional.
    var timeRemapProperty: AnimatableProperty<Double> {
        get { timeRemap ?? AnimatableProperty(0) }
        set { timeRemap = newValue }
    }

    mutating func setTimeRemapped(_ isRemapped: Bool) {
        guard isRemapped != (timeRemap != nil) else { return }
        guard isRemapped else {
            timeRemap = nil
            return
        }
        var property = AnimatableProperty(0.0)
        for time in [layerTimeRange.lowerBound, layerTimeRange.upperBound] {
            property.insert(Keyframe(time: time, value: time))
        }
        timeRemap = property
    }
}
