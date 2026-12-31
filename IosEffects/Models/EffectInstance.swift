import Foundation

/// One effect in a layer's stack.
struct EffectInstance: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    /// Matches `EffectDefinition.id`.
    var type: String
    var isEnabled = true
    /// Parameters missing here, such as ones added in a later version, use their defaults.
    var values: [String: EffectValue] = [:]
}

enum EffectValue: Codable, Equatable, Sendable {
    case number(AnimatableProperty<Double>)
    /// Layer pixels; z is unused.
    case point(AnimatableProperty<Vec3>)
    case color(AnimatableProperty<RGBA>)
    case toggle(Bool)
    case choice(Int)
    case layer(UUID?)
    case curve([Vec2])
}

struct EffectParameter: Identifiable, Sendable {
    enum Kind: Sendable {
        case number(Double, ClosedRange<Double>, unit: String, step: Double)
        /// Default position as a fraction of the layer's size.
        case point(Double, Double)
        case color(RGBA)
        case toggle(Bool)
        case choice(Int, [String])
        case layer
        case curve
    }

    var id: String
    var title: String
    var kind: Kind

    static func number(_ id: String, _ title: String, _ value: Double, _ range: ClosedRange<Double>,
                       unit: String = "", step: Double? = nil) -> Self {
        // A swipe across most of the screen covers a typical range.
        let step = step ?? min(max((range.upperBound - range.lowerBound) / 400, 0.01), 1)
        return Self(id: id, title: title, kind: .number(value, range, unit: unit, step: step))
    }

    static func percent(_ id: String, _ title: String, _ value: Double,
                        _ range: ClosedRange<Double> = 0...100) -> Self {
        number(id, title, value, range, unit: "%", step: 0.5)
    }

    static func angle(_ id: String, _ title: String, _ value: Double = 0) -> Self {
        number(id, title, value, -36_000...36_000, unit: "°", step: 1)
    }

    static func point(_ id: String, _ title: String, _ x: Double = 0.5, _ y: Double = 0.5) -> Self {
        Self(id: id, title: title, kind: .point(x, y))
    }

    static func color(_ id: String, _ title: String, _ hex: UInt32) -> Self {
        Self(id: id, title: title, kind: .color(RGBA(hex: hex)))
    }

    static func toggle(_ id: String, _ title: String, _ value: Bool = false) -> Self {
        Self(id: id, title: title, kind: .toggle(value))
    }

    static func choice(_ id: String, _ title: String, _ options: [String], _ value: Int = 0) -> Self {
        Self(id: id, title: title, kind: .choice(value, options))
    }

    static func layer(_ id: String, _ title: String) -> Self { Self(id: id, title: title, kind: .layer) }
    static func curve(_ id: String, _ title: String) -> Self { Self(id: id, title: title, kind: .curve) }

    func defaultValue(layerSize: CGSize) -> EffectValue {
        switch kind {
        case .number(let value, _, _, _): .number(AnimatableProperty(value))
        case .point(let x, let y): .point(AnimatableProperty(Vec3(x: x * layerSize.width, y: y * layerSize.height)))
        case .color(let color): .color(AnimatableProperty(color))
        case .toggle(let value): .toggle(value)
        case .choice(let value, _): .choice(value)
        case .layer: .layer(nil)
        case .curve: .curve([Vec2(x: 0, y: 0), Vec2(x: 1, y: 1)])
        }
    }
}

extension EffectInstance {
    init(_ definition: EffectDefinition, layerSize: CGSize) {
        self.init(type: definition.id)
        for parameter in definition.parameters {
            values[parameter.id] = parameter.defaultValue(layerSize: layerSize)
        }
    }

    var definition: EffectDefinition? { EffectLibrary.definition(type) }

    func value(_ id: String, layerSize: CGSize = .zero) -> EffectValue? {
        values[id] ?? definition?.parameters.first { $0.id == id }?.defaultValue(layerSize: layerSize)
    }
}

/// Points at one parameter of one effect on a layer.
struct EffectParameterKey: Hashable, Sendable {
    var effectID: UUID
    var parameterID: String

    var propertyID: String { "fx.\(effectID.uuidString).\(parameterID)" }
}

extension Layer {
    var hasActiveEffects: Bool { effects.contains { $0.isEnabled && $0.definition != nil } }

    private func value(_ key: EffectParameterKey) -> EffectValue? {
        effects.first { $0.id == key.effectID }?.value(key.parameterID)
    }

    mutating func setValue(_ value: EffectValue, for key: EffectParameterKey) {
        guard let index = effects.firstIndex(where: { $0.id == key.effectID }) else { return }
        effects[index].values[key.parameterID] = value
    }

    subscript(number key: EffectParameterKey) -> AnimatableProperty<Double> {
        get { if case .number(let property) = value(key) { property } else { AnimatableProperty(0) } }
        set { setValue(.number(newValue), for: key) }
    }

    subscript(point key: EffectParameterKey) -> AnimatableProperty<Vec3> {
        get { if case .point(let property) = value(key) { property } else { AnimatableProperty(.zero) } }
        set { setValue(.point(newValue), for: key) }
    }

    subscript(color key: EffectParameterKey) -> AnimatableProperty<RGBA> {
        get { if case .color(let property) = value(key) { property } else { AnimatableProperty(.black) } }
        set { setValue(.color(newValue), for: key) }
    }

    /// The animatable property behind an effect parameter, or `nil` for switches and menus.
    func property(for parameter: EffectParameter, of effect: EffectInstance) -> LayerProperty? {
        let key = EffectParameterKey(effectID: effect.id, parameterID: parameter.id)
        switch parameter.kind {
        case .number(_, let range, let unit, let step):
            return LayerProperty(id: key.propertyID, title: parameter.title, unit: unit,
                                 reference: .number(\.[number: key]), scrubStep: step, range: range)
        case .point:
            return LayerProperty(id: key.propertyID, title: parameter.title, reference: .vector(\.[point: key]),
                                 componentCount: 2)
        case .color:
            return LayerProperty(id: key.propertyID, title: parameter.title, reference: .color(\.[color: key]),
                                 componentCount: 3, scrubStep: 0.005, range: 0...1)
        case .toggle, .choice, .layer, .curve:
            return nil
        }
    }

    var effectProperties: [LayerProperty] {
        effects.flatMap { effect in
            (effect.definition?.parameters ?? []).compactMap { property(for: $0, of: effect) }
        }
    }

    /// Transform properties plus every animated effect parameter: what the timeline shows.
    var timelineProperties: [LayerProperty] {
        properties + effects.flatMap { effect in
            (effect.definition?.parameters ?? []).compactMap { parameter -> LayerProperty? in
                guard var property = property(for: parameter, of: effect), property.isAnimated(in: self) else { return nil }
                property.title = "\(effect.definition?.title ?? ""): \(property.title)"
                return property
            }
        }
    }

    mutating func moveEffect(_ id: UUID, onto target: UUID) {
        guard let from = effects.firstIndex(where: { $0.id == id }),
              let to = effects.firstIndex(where: { $0.id == target }) else { return }
        effects.insert(effects.remove(at: from), at: to)
    }
}
