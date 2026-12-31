import Foundation

/// A property that is either static (`baseValue`) or driven by keyframes.
struct AnimatableProperty<Value: AnimatableValue>: Codable, Equatable, Sendable {
    /// Two keyframes closer than this count as the same moment.
    static var timeTolerance: Double { 0.0005 }

    private(set) var baseValue: Value
    /// Always sorted by time, with no two at the same moment.
    private(set) var keyframes: [Keyframe<Value>] = []
    /// Spatial properties (position, anchor point) travel along a bezier path with one shared speed.
    let isSpatial: Bool

    init(_ value: Value, isSpatial: Bool = false) {
        baseValue = value
        self.isSpatial = isSpatial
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

        return isSpatial
            ? spatialValue(from: start, to: end, at: time)
            : componentValue(from: start, to: end, at: time)
    }

    private func componentValue(from start: Keyframe<Value>, to end: Keyframe<Value>, at time: Double) -> Value {
        let a = start.value.components
        let b = end.value.components
        return Value(components: a.indices.map { index in
            segment(from: start, to: end, values: (a[index], b[index]), component: index).value(at: time)
        })
    }

    private func spatialValue(from start: Keyframe<Value>, to end: Keyframe<Value>, at time: Double) -> Value {
        let path = SpatialPath(start: start.value.components,
                               tangentOut: start.tangentOut?.components,
                               tangentIn: end.tangentIn?.components,
                               end: end.value.components)
        let distance = segment(from: start, to: end, values: (0, path.length), component: 0).value(at: time)
        return Value(components: path.point(atDistance: distance))
    }

    private func segment(from start: Keyframe<Value>, to end: Keyframe<Value>,
                         values: (Double, Double), component: Int) -> TemporalSegment {
        TemporalSegment(
            startTime: start.time, endTime: end.time,
            startValue: values.0, endValue: values.1,
            easeOut: start.interpolationOut == .bezier ? start.ease(out: component) : nil,
            easeIn: end.interpolationIn == .bezier ? end.ease(in: component) : nil)
    }
}
