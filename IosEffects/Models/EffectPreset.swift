import Foundation

/// A stack of effects that can be used again on any layer.
struct EffectPreset: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    var name: String
    /// The layer the values were made for. Distances scale to fit other layers.
    var width: Double
    var height: Double
    /// Keyframe times count from the preset's first keyframe.
    var effects: [EffectInstance]

    init(name: String, width: Double, height: Double, effects: [EffectInstance]) {
        self.name = name
        self.width = width
        self.height = height
        self.effects = effects
    }

    /// Keeps a layer's effects for later. References to other layers can't come along.
    init(name: String, saving effects: [EffectInstance], layerSize: CGSize) {
        let start = effects.flatMap { $0.values.values.compactMap(\.firstKeyframeTime) }.min() ?? 0
        self.init(name: name, width: layerSize.width, height: layerSize.height, effects: effects.map {
            var effect = $0
            effect.values = effect.values.mapValues { value in
                if case .layer = value { return .layer(nil) }
                return value.adapted(offset: -start)
            }
            return effect
        })
    }

    /// New effects ready for a layer, with animation starting at `layerTime`.
    func makeEffects(layerSize: CGSize, at layerTime: Double) -> [EffectInstance] {
        let x = layerSize.width / max(width, 1), y = layerSize.height / max(height, 1)
        let distance = max(layerSize.width, layerSize.height) / max(width, height, 1)
        return effects.map {
            var effect = $0
            effect.id = UUID()
            for parameter in effect.definition?.parameters ?? [] {
                guard let value = effect.values[parameter.id] else { continue }
                var scale = [1.0]
                if case .number(_, _, "px", _) = parameter.kind { scale = [distance] }
                if case .point = parameter.kind { scale = [x, y, 1] }
                effect.values[parameter.id] = value.adapted(offset: layerTime, scale: scale)
            }
            return effect
        }
    }
}

extension EffectValue {
    var firstKeyframeTime: Double? {
        switch self {
        case .number(let property): property.keyframes.first?.time
        case .point(let property): property.keyframes.first?.time
        case .color(let property): property.keyframes.first?.time
        case .path(let property): property.keyframes.first?.time
        case .toggle, .choice, .layer, .curve: nil
        }
    }

    func adapted(offset: Double, scale: [Double] = [1]) -> EffectValue {
        switch self {
        case .number(let property): .number(property.adapted(offset: offset, scale: scale))
        case .point(let property): .point(property.adapted(offset: offset, scale: scale))
        case .color(let property): .color(property.adapted(offset: offset, scale: scale))
        // Outlines aren't part of presets, so they only ever move in time.
        case .path(let property): .path(property.adapted(offset: offset, scale: [1]))
        case .toggle, .choice, .layer, .curve: self
        }
    }
}

extension AnimatableProperty {
    /// A copy with keyframes moved in time and values multiplied, by one factor or one per component.
    func adapted(offset: Double, scale: [Double]) -> Self {
        func factor(_ index: Int) -> Double { scale.indices.contains(index) ? scale[index] : scale.last ?? 1 }
        func scaled(_ value: Value) -> Value {
            Value(components: value.components.enumerated().map { $0.element * factor($0.offset) })
        }
        func scaled(_ eases: [TemporalEase]) -> [TemporalEase] {
            // A single ease stands for every component, so give each its own speed.
            let all = eases.count == 1 ? Array(repeating: eases[0], count: scale.count) : eases
            return all.enumerated().map {
                TemporalEase(speed: $0.element.speed * factor($0.offset), influence: $0.element.influence)
            }
        }
        var copy = Self(scaled(baseValue), isSpatial: isSpatial)
        copy.expression = expression
        for original in keyframes {
            var keyframe = Keyframe(time: original.time + offset, value: scaled(original.value))
            keyframe.timing = original.timing
            keyframe.easeIn = scaled(original.easeIn)
            keyframe.easeOut = scaled(original.easeOut)
            keyframe.tangentIn = original.tangentIn.map { scaled($0) }
            keyframe.tangentOut = original.tangentOut.map { scaled($0) }
            copy.insert(keyframe)
        }
        return copy
    }
}
