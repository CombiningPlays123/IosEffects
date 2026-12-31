import Foundation

/// The value graph between two keyframes, for one component.
struct TemporalSegment {
    var startTime: Double
    var endTime: Double
    var startValue: Double
    var endValue: Double
    /// `nil` means that side is linear.
    var easeOut: TemporalEase?
    var easeIn: TemporalEase?

    func value(at time: Double) -> Double {
        let duration = endTime - startTime
        guard duration > 0 else { return endValue }
        let progress = ((time - startTime) / duration).clamped(to: 0...1)
        if easeOut == nil && easeIn == nil {
            return startValue + (endValue - startValue) * progress
        }

        // A linear side aims its handle straight along the average speed.
        let linear = TemporalEase(speed: (endValue - startValue) / duration, influence: 1.0 / 6.0)
        let out = easeOut ?? linear
        let into = easeIn ?? linear
        let outInfluence = out.influence.clamped(to: 0...1)
        let inInfluence = into.influence.clamped(to: 0...1)

        let u = CubicBezier.solve(x: progress, x1: outInfluence, x2: 1 - inInfluence)
        return CubicBezier.evaluate(
            startValue,
            startValue + out.speed * outInfluence * duration,
            endValue - into.speed * inInfluence * duration,
            endValue,
            at: u)
    }
}
