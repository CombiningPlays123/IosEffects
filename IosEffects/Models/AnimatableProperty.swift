import Foundation

/// A property that is either static (`baseValue`) or driven by keyframes.
struct AnimatableProperty<Value: AnimatableValue>: Codable, Equatable, Sendable {
    /// Two keyframes closer than this count as the same moment.
    static var timeTolerance: Double { 0.0005 }

    private(set) var baseValue: Value
    /// Always sorted by time, with no two at the same moment.
    private(set) var keyframes: [Keyframe<Value>] = [] {
        didSet { refreshAutoBezier() }
    }
    /// Spatial properties (position, anchor point) travel along a bezier path with one shared speed.
    /// Outlines also have one shared speed, in whole keyframes per second.
    let isSpatial: Bool
    /// Optional so that older projects still open.
    var expression: PropertyExpression?

    init(_ value: Value, isSpatial: Bool = false) {
        baseValue = value
        self.isSpatial = isSpatial || Value.blendsWhole
    }

    var isAnimated: Bool { !keyframes.isEmpty }

    // MARK: Editing

    /// Sets the static value, or adds/updates a keyframe when the property is animated.
    mutating func setValue(_ value: Value, at time: Double) {
        if isAnimated {
            setKeyframe(value, at: time)
        } else {
            baseValue = value
        }
    }

    mutating func setKeyframe(_ value: Value, at time: Double) {
        if let index = keyframeIndex(at: time) {
            keyframes[index].value = value
        } else {
            insert(Keyframe(time: time, value: value))
        }
    }

    /// Inserts a keyframe, replacing any other keyframe at the same moment.
    mutating func insert(_ keyframe: Keyframe<Value>) {
        keyframes.removeAll { $0.id == keyframe.id || abs($0.time - keyframe.time) < Self.timeTolerance }
        let index = keyframes.firstIndex { $0.time > keyframe.time } ?? keyframes.endIndex
        keyframes.insert(keyframe, at: index)
    }

    mutating func updateKeyframe(_ id: UUID, _ change: (inout Keyframe<Value>) -> Void) {
        guard var keyframe = keyframes.first(where: { $0.id == id }) else { return }
        change(&keyframe)
        insert(keyframe)
    }

    mutating func removeKeyframes(_ ids: Set<UUID>) {
        guard let first = keyframes.first else { return }
        keyframes.removeAll { ids.contains($0.id) }
        if keyframes.isEmpty { baseValue = first.value }
    }

    /// The stopwatch: turning it on adds a keyframe, turning it off keeps the current value.
    mutating func setAnimated(_ animated: Bool, at time: Double) {
        guard animated != isAnimated else { return }
        let current = value(at: time)
        if animated {
            insert(Keyframe(time: time, value: current))
        } else {
            keyframes.removeAll()
            baseValue = current
        }
    }

    func keyframeIndex(at time: Double) -> Int? {
        keyframes.firstIndex { abs($0.time - time) < Self.timeTolerance }
    }

    // MARK: Evaluation

    func value(at time: Double) -> Value {
        guard let first = keyframes.first, let last = keyframes.last else { return baseValue }
        if time <= first.time { return first.value }
        if time >= last.time { return last.value }

        let endIndex = keyframes.firstIndex { $0.time > time } ?? keyframes.count - 1
        let start = keyframes[endIndex - 1]
        let end = keyframes[endIndex]
        if start.interpolationOut == .hold { return start.value }
        if Value.blendsWhole {
            return .blend(start.value, end.value,
                          segment(from: start, to: end, values: (0, 1), component: 0).value(at: time))
        }

        return isSpatial
            ? spatialValue(from: start, to: end, at: time)
            : componentValue(from: start, to: end, at: time)
    }

    /// Units per second within the segment that starts at keyframe `index`: one entry per component,
    /// or the single speed along the path for spatial properties.
    func speeds(inSegment index: Int, at time: Double) -> [Double] {
        let count = isSpatial ? 1 : baseValue.components.count
        guard keyframes.indices.contains(index), keyframes.indices.contains(index + 1),
              keyframes[index].interpolationOut != .hold else { return Array(repeating: 0, count: count) }
        let start = keyframes[index]
        let end = keyframes[index + 1]
        let step = (end.time - start.time) * 1e-5
        let from = max(time - step, start.time)
        let to = min(time + step, end.time)
        guard to > from else { return Array(repeating: 0, count: count) }

        let ranges: [(Double, Double)] = Value.blendsWhole ? [(0, 1)] : isSpatial
            ? [(0, path(from: start, to: end).length)]
            : Array(zip(start.value.components, end.value.components))
        return ranges.enumerated().map { component, values in
            let curve = segment(from: start, to: end, values: values, component: component)
            return (curve.value(at: to) - curve.value(at: from)) / (to - from)
        }
    }

    private func path(from start: Keyframe<Value>, to end: Keyframe<Value>) -> SpatialPath {
        SpatialPath(start: start.value.components, tangentOut: start.tangentOut?.components,
                    tangentIn: end.tangentIn?.components, end: end.value.components)
    }

    private func componentValue(from start: Keyframe<Value>, to end: Keyframe<Value>, at time: Double) -> Value {
        let a = start.value.components
        let b = end.value.components
        return Value(components: a.indices.map { index in
            segment(from: start, to: end, values: (a[index], b[index]), component: index).value(at: time)
        })
    }

    private func spatialValue(from start: Keyframe<Value>, to end: Keyframe<Value>, at time: Double) -> Value {
        let path = self.path(from: start, to: end)
        let distance = segment(from: start, to: end, values: (0, path.length), component: 0).value(at: time)
        return Value(components: path.point(atDistance: distance))
    }

    private func segment(from start: Keyframe<Value>, to end: Keyframe<Value>,
                         values: (Double, Double), component: Int) -> TemporalSegment {
        TemporalSegment(
            startTime: start.time, endTime: end.time,
            startValue: values.0, endValue: values.1,
            easeOut: start.interpolationOut == .bezier ? start.timing.ease(.outgoing, component: component) : nil,
            easeIn: end.interpolationIn == .bezier ? end.timing.ease(.incoming, component: component) : nil)
    }

    // MARK: Group editing

    /// Shifts keyframes together. Any others they land on are replaced.
    mutating func moveKeyframes(_ ids: Set<UUID>, by offset: Double) {
        var moved = keyframes.filter { ids.contains($0.id) }
        for index in moved.indices { moved[index].time += offset }
        let kept = keyframes.filter { other in
            !ids.contains(other.id) && !moved.contains { abs($0.time - other.time) < Self.timeTolerance }
        }
        keyframes = (kept + moved).sorted { $0.time < $1.time }
    }

    mutating func updateKeyframes(_ ids: Set<UUID>, _ change: (inout Keyframe<Value>) -> Void) {
        keyframes = keyframes.map { keyframe in
            guard ids.contains(keyframe.id) else { return keyframe }
            var copy = keyframe
            change(&copy)
            return copy
        }
    }

    // MARK: Smoothing

    /// Handles that flow evenly through a keyframe, based on its neighbors.
    func smoothEases(at index: Int) -> [TemporalEase] {
        let before = keyframes[max(index - 1, 0)]
        let after = keyframes[min(index + 1, keyframes.count - 1)]
        let duration = after.time - before.time
        guard duration > 0 else { return [.easy] }
        let speeds: [Double]
        if Value.blendsWhole {
            speeds = [Double(min(index + 1, keyframes.count - 1) - max(index - 1, 0)) / duration]
        } else if isSpatial {
            let distance = (max(index - 1, 0)..<min(index + 1, keyframes.count - 1)).reduce(0.0) {
                $0 + path(from: keyframes[$1], to: keyframes[$1 + 1]).length
            }
            speeds = [distance / duration]
        } else {
            speeds = zip(before.value.components, after.value.components).map { ($1 - $0) / duration }
        }
        return speeds.map { TemporalEase(speed: $0, influence: TemporalEase.easy.influence) }
    }

    private mutating func refreshAutoBezier() {
        guard keyframes.contains(where: { $0.smoothing == .auto }) else { return }
        var updated = keyframes
        for index in updated.indices where updated[index].smoothing == .auto {
            let eases = smoothEases(at: index)
            updated[index].timing.setEases(eases, side: .incoming)
            updated[index].timing.setEases(eases, side: .outgoing)
        }
        // Assigning runs this again; it stops once nothing changes.
        if updated != keyframes { keyframes = updated }
    }
}
