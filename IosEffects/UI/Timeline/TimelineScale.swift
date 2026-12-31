import Foundation

/// Converts between seconds and points along the timeline's time area.
struct TimelineScale: Equatable {
    /// Space before time zero and after the end, so handles there stay reachable.
    static let margin = 14.0

    var duration: Double
    var frameRate: Double
    var width: Double
    /// 1 fits the whole composition.
    var zoom = 1.0
    /// Points scrolled from the left.
    var offset = 0.0

    var pointsPerSecond: Double { max((width - 2 * Self.margin) / duration, 0.0001) * zoom }

    /// At full zoom one frame is 24 points wide.
    var maxZoom: Double { max(24 * frameRate * duration / max(width - 2 * Self.margin, 1), 1) }

    private var maxOffset: Double { max(pointsPerSecond * duration + 2 * Self.margin - width, 0) }

    func x(at time: Double) -> Double { time * pointsPerSecond + Self.margin - offset }

    func time(at x: Double) -> Double { (x - Self.margin + offset) / pointsPerSecond }

    func duration(of points: Double) -> Double { points / pointsPerSecond }

    mutating func zoom(by factor: Double, around x: Double) {
        let anchor = time(at: x)
        zoom = (zoom * factor).clamped(to: 1...maxZoom)
        scroll(to: anchor * pointsPerSecond + Self.margin - x)
    }

    /// Zooms so that `range` fills the width with some room on both sides.
    mutating func show(_ range: ClosedRange<Double>) {
        let span = max(range.upperBound - range.lowerBound, 1 / frameRate) * 1.2
        zoom = (duration / span).clamped(to: 1...maxZoom)
        let middle = (range.lowerBound + range.upperBound) / 2
        scroll(to: middle * pointsPerSecond + Self.margin - width / 2)
    }

    mutating func scroll(to newOffset: Double) {
        offset = newOffset.clamped(to: 0...maxOffset)
    }

    /// Seconds between labeled ruler ticks, kept at least `spacing` points apart.
    func tickInterval(spacing: Double = 64) -> Double {
        let frame = 1 / frameRate
        let steps = [frame, 2 * frame, 5 * frame, 10 * frame, 1, 2, 5, 10, 15, 30, 60, 120, 300, 600, 1800, 3600]
        return steps.first { $0 * pointsPerSecond >= spacing } ?? 7200
    }
}
