import Foundation

/// Everything the Graph Editor draws for one property, in layer seconds and property units.
struct GraphContent {
    struct Point {
        var id: UUID
        var component: Int
        var time: Double
        var value: Double
    }

    struct Handle {
        var id: UUID
        var side: KeyframeSide
        var component: Int
        var time: Double
        var value: Double
        /// The keyframe end of the handle's stem.
        var origin: (time: Double, value: Double)
        /// Seconds between this keyframe and its neighbor.
        var segmentDuration: Double
    }

    let mode: GraphMode
    private(set) var curves: [(component: Int, points: [(time: Double, value: Double)])] = []
    private(set) var points: [Point] = []
    private(set) var handles: [Handle] = []

    private static let samplesPerSegment = 48

    init(_ property: any KeyframedProperty, componentCount: Int, mode: GraphMode, selected: Set<UUID>) {
        self.mode = mode
        let keyframes = property.summaries
        // A spatial property has one speed along its path rather than one per axis.
        let components = 0..<(mode == .speed && property.isSpatial ? 1 : componentCount)

        for index in keyframes.indices.dropLast() {
            let start = keyframes[index]
            let end = keyframes[index + 1]
            let times = (0...Self.samplesPerSegment).map {
                start.time + (end.time - start.time) * Double($0) / Double(Self.samplesPerSegment)
            }
            let isHeld = start.timing.interpolationOut == .hold
            let samples = times.map { time -> [Double] in
                switch mode {
                case .speed: property.speeds(inSegment: index, at: time)
                // Hold jumps at the very end, which should look like a corner and not a slope.
                case .value: isHeld ? start.values : property.components(at: time)
                }
            }
            for component in components {
                var line = zip(times, samples).map { (time: $0, value: $1[component]) }
                if mode == .value, isHeld { line.append((end.time, end.values[component])) }
                curves.append((component, line))
            }
        }

        for (index, keyframe) in keyframes.enumerated() {
            let speedIn = index > 0 ? property.speeds(inSegment: index - 1, at: keyframe.time) : nil
            let speedOut = index < keyframes.count - 1 ? property.speeds(inSegment: index, at: keyframe.time) : nil
            for component in components {
                switch mode {
                case .value:
                    points.append(Point(id: keyframe.id, component: component, time: keyframe.time,
                                        value: keyframe.values[component]))
                case .speed:
                    for speeds in [speedIn, speedOut].compactMap({ $0 }) {
                        points.append(Point(id: keyframe.id, component: component, time: keyframe.time,
                                            value: speeds[component]))
                    }
                }
                // Handles of a spatial property describe speed, so the value graph has nowhere to put them.
                guard selected.contains(keyframe.id), mode == .speed || !property.isSpatial else { continue }
                for side in [KeyframeSide.incoming, .outgoing] {
                    let neighbor = side == .incoming ? index - 1 : index + 1
                    guard keyframes.indices.contains(neighbor), keyframe.timing.interpolation(side) == .bezier,
                          side == .outgoing || keyframes[neighbor].timing.interpolationOut != .hold else { continue }
                    let ease = keyframe.timing.ease(side, component: component)
                    let duration = abs(keyframes[neighbor].time - keyframe.time)
                    let reach = ease.influence * duration * (side == .incoming ? -1 : 1)
                    let origin = mode == .value ? keyframe.values[component] : ease.speed
                    handles.append(Handle(
                        id: keyframe.id, side: side, component: component, time: keyframe.time + reach,
                        value: mode == .value ? origin + ease.speed * reach : ease.speed,
                        origin: (keyframe.time, origin), segmentDuration: duration))
                }
            }
        }
    }

    /// The span of values to show, with a little height even when everything is flat.
    var valueRange: ClosedRange<Double> {
        var values = curves.flatMap { $0.points.map(\.value) } + points.map(\.value) + handles.map(\.value)
        if mode == .speed { values.append(0) }
        let low = values.min() ?? 0
        let high = values.max() ?? 1
        let missing = max(max(abs(low), abs(high), 1) * 0.01 - (high - low), 0)
        return (low - missing / 2)...(high + missing / 2)
    }

    /// The ease a handle describes once dragged to a new spot.
    static func ease(for handle: Handle, draggedTo time: Double, value: Double, mode: GraphMode) -> TemporalEase {
        let direction = handle.side == .incoming ? -1.0 : 1.0
        let reach = max((time - handle.origin.time) * direction, handle.segmentDuration * 0.001)
        let influence = min(reach / handle.segmentDuration, 1)
        let speed = mode == .speed
            ? value : (value - handle.origin.value) / (influence * handle.segmentDuration * direction)
        return TemporalEase(speed: speed, influence: influence)
    }
}

/// Converts property values to heights in the graph.
struct GraphAxis: Equatable {
    static let padding = 18.0

    var range: ClosedRange<Double>
    var height: Double

    private var pointsPerUnit: Double {
        max(height - 2 * Self.padding, 1) / max(range.upperBound - range.lowerBound, 1e-9)
    }

    func y(of value: Double) -> Double { Self.padding + (range.upperBound - value) * pointsPerUnit }

    func value(at y: Double) -> Double { range.upperBound - (y - Self.padding) / pointsPerUnit }

    /// Round numbers for the grid lines: 1, 2 or 5 times a power of ten.
    var gridValues: [Double] {
        let rough = (range.upperBound - range.lowerBound) / 4
        let power = pow(10, floor(log10(rough)))
        let step = ([1, 2, 5, 10].first { $0 * power >= rough } ?? 10) * power
        let first = (range.lowerBound / step).rounded(.up)
        let last = (range.upperBound / step).rounded(.down)
        guard step > 0, first <= last else { return [] }
        return stride(from: first, through: last, by: 1).map { $0 * step }
    }
}
