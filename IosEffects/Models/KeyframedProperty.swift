import Foundation

/// A keyframe with its value broken into numbers, so code can work without knowing the property's type.
struct KeyframeSummary: Identifiable, Equatable {
    var id: UUID
    var time: Double
    var values: [Double]
    var timing: KeyframeTiming
    var tangentIn: [Double]?
    var tangentOut: [Double]?

    /// Components whose curves lie on top of `component` here, such as X and Y of an evenly scaled layer.
    /// Edits in the Graph Editor move them together.
    func components(matching component: Int, of count: Int) -> [Int] {
        (0..<min(count, values.count)).filter {
            values[$0] == values[component]
                && timing.ease(.incoming, component: $0) == timing.ease(.incoming, component: component)
                && timing.ease(.outgoing, component: $0) == timing.ease(.outgoing, component: component)
        }
    }
}

/// The type-independent side of `AnimatableProperty`, used by the timeline, Graph Editor and clipboard.
protocol KeyframedProperty {
    var isSpatial: Bool { get }
    var isAnimated: Bool { get }
    var expression: PropertyExpression? { get set }
    var summaries: [KeyframeSummary] { get }

    func components(at time: Double) -> [Double]
    func speeds(inSegment index: Int, at time: Double) -> [Double]

    mutating func setComponents(_ components: [Double], at time: Double)
    mutating func setAnimated(_ animated: Bool, at time: Double)
    mutating func toggleKeyframe(at time: Double)
    mutating func moveKeyframes(_ ids: Set<UUID>, by offset: Double)
    mutating func removeKeyframes(_ ids: Set<UUID>)
    mutating func paste(_ copies: [KeyframeSummary], offset: Double) -> Set<UUID>

    mutating func setKeyframeComponents(_ components: [Double], of id: UUID)
    mutating func setTangents(incoming: [Double]?, outgoing: [Double]?, of id: UUID)
    mutating func setPathCurved(_ curved: Bool, for ids: Set<UUID>)
    mutating func applyStyle(_ style: KeyframeStyle, to ids: Set<UUID>)
    mutating func applyEasyEase(incoming: Bool, outgoing: Bool, to ids: Set<UUID>)
    mutating func setHandle(_ ease: TemporalEase, side: KeyframeSide, component: Int, of id: UUID)
}

extension AnimatableProperty: KeyframedProperty {
    var summaries: [KeyframeSummary] {
        keyframes.map {
            KeyframeSummary(id: $0.id, time: $0.time, values: $0.value.components, timing: $0.timing,
                            tangentIn: $0.tangentIn?.components, tangentOut: $0.tangentOut?.components)
        }
    }

    func components(at time: Double) -> [Double] { value(at: time).components }

    mutating func setComponents(_ components: [Double], at time: Double) {
        setValue(Value(components: components), at: time)
    }

    /// Removes the keyframe at `time`, or adds one holding the current value.
    mutating func toggleKeyframe(at time: Double) {
        if let index = keyframeIndex(at: time) {
            removeKeyframes([keyframes[index].id])
        } else {
            setKeyframe(value(at: time), at: time)
        }
    }

    /// Adds copies with new identities. Copies from a property of another shape are ignored.
    mutating func paste(_ copies: [KeyframeSummary], offset: Double) -> Set<UUID> {
        let count = baseValue.components.count
        var added: Set<UUID> = []
        for copy in copies where copy.values.count == count || Value.accepts(componentCount: copy.values.count) {
            var keyframe = Keyframe(time: copy.time + offset, value: Value(components: copy.values))
            keyframe.timing = copy.timing
            keyframe.tangentIn = copy.tangentIn.map(Value.init(components:))
            keyframe.tangentOut = copy.tangentOut.map(Value.init(components:))
            insert(keyframe)
            added.insert(keyframe.id)
        }
        return added
    }

    mutating func setKeyframeComponents(_ components: [Double], of id: UUID) {
        updateKeyframes([id]) { $0.value = Value(components: components) }
    }

    mutating func setTangents(incoming: [Double]?, outgoing: [Double]?, of id: UUID) {
        updateKeyframes([id]) {
            $0.tangentIn = incoming.map(Value.init(components:))
            $0.tangentOut = outgoing.map(Value.init(components:))
        }
    }

    /// Bends the motion path smoothly through keyframes, or straightens it.
    mutating func setPathCurved(_ curved: Bool, for ids: Set<UUID>) {
        guard isSpatial, !Value.blendsWhole else { return }
        let points = keyframes.map(\.value.components)
        let indices = Dictionary(uniqueKeysWithValues: keyframes.enumerated().map { ($1.id, $0) })
        updateKeyframes(ids) { keyframe in
            guard curved, let index = indices[keyframe.id], points.count > 1 else {
                keyframe.tangentIn = nil
                keyframe.tangentOut = nil
                return
            }
            let before = points[max(index - 1, 0)]
            let after = points[min(index + 1, points.count - 1)]
            // A sixth of the way between both neighbors, or a third of the way to an only neighbor.
            let share = index == 0 || index == points.count - 1 ? 1.0 / 3 : 1.0 / 6
            let tangent = zip(before, after).map { ($1 - $0) * share }
            keyframe.tangentOut = Value(components: tangent)
            keyframe.tangentIn = Value(components: tangent.map { -$0 })
        }
    }

    mutating func applyStyle(_ style: KeyframeStyle, to ids: Set<UUID>) {
        let smooth = Dictionary(uniqueKeysWithValues: keyframes.indices.map { (keyframes[$0].id, smoothEases(at: $0)) })
        updateKeyframes(ids) { keyframe in
            var timing = keyframe.timing
            let eases = smooth[keyframe.id] ?? [.easy]
            switch style {
            case .linear:
                timing.interpolationIn = .linear
                timing.interpolationOut = .linear
                timing.smoothing = nil
            case .hold:
                timing.interpolationOut = .hold
                timing.smoothing = nil
            case .bezier:
                // Existing handles stay; other sides start out flowing smoothly.
                if timing.interpolationIn != .bezier { timing.setEases(eases, side: .incoming) }
                if timing.interpolationOut != .bezier { timing.setEases(eases, side: .outgoing) }
                timing.smoothing = nil
            case .continuousBezier, .autoBezier:
                timing.setEases(eases, side: .incoming)
                timing.setEases(eases, side: .outgoing)
                timing.smoothing = style == .autoBezier ? .auto : .continuous
            }
            keyframe.timing = timing
        }
    }

    mutating func applyEasyEase(incoming: Bool, outgoing: Bool, to ids: Set<UUID>) {
        updateKeyframes(ids) { $0.applyEasyEase(in: incoming, out: outgoing) }
    }

    /// Sets one handle by hand. Linked keyframes pass the speed on to their other side.
    mutating func setHandle(_ ease: TemporalEase, side: KeyframeSide, component: Int, of id: UUID) {
        let count = isSpatial ? 1 : baseValue.components.count
        guard component < count else { return }
        updateKeyframes([id]) { keyframe in
            var timing = keyframe.timing
            var eases = (0..<count).map { timing.ease(side, component: $0) }
            eases[component] = TemporalEase(speed: ease.speed, influence: ease.influence.clamped(to: 0.001...1))
            timing.setEases(eases, side: side)
            if timing.smoothing != nil {
                timing.smoothing = .continuous
                let other: KeyframeSide = side == .incoming ? .outgoing : .incoming
                var linked = (0..<count).map { timing.ease(other, component: $0) }
                linked[component].speed = ease.speed
                timing.setEases(linked, side: other)
            }
            keyframe.timing = timing
        }
    }
}
