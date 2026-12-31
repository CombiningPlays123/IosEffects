import Foundation

struct Composition: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    var name: String
    var settings: CompositionSettings
    /// Topmost layer first, as shown in the timeline.
    var layers: [Layer] = []
}

struct CompositionSettings: Codable, Equatable, Sendable {
    var width: Int
    var height: Int
    var frameRate: Double
    /// Seconds.
    var duration: Double
    var background: RGBA

    static let sizeRange = 16...8192
    static let frameRateRange = 1.0...120.0
    static let durationRange = 0.1...10_800.0

    init(width: Int, height: Int, frameRate: Double = 30, duration: Double = 15, background: RGBA = .black) {
        self.width = width
        self.height = height
        self.frameRate = frameRate
        self.duration = duration
        self.background = background
    }

    /// The same settings with every value pulled into its supported range.
    var clamped: CompositionSettings {
        var copy = self
        copy.width = width.clamped(to: Self.sizeRange)
        copy.height = height.clamped(to: Self.sizeRange)
        copy.frameRate = frameRate.clamped(to: Self.frameRateRange)
        copy.duration = duration.clamped(to: Self.durationRange)
        return copy
    }

    var aspectRatio: Double { Double(width) / Double(height) }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
