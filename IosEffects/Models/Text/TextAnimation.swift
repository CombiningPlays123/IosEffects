import Foundation

/// How a text layer's characters move apart from the layer itself.
struct TextAnimation: Codable, Equatable, Sendable {
    /// What turns and grows as one piece.
    enum Pivot: String, Codable, CaseIterable, Sendable {
        case character, word, line, all

        var title: String { self == .all ? "All Text" : rawValue.capitalized }
    }

    var animators: [TextAnimator] = []
    var pivot = Pivot.character
    /// How far above the baseline the pivot sits, as a percentage of the font size.
    var pivotHeight = 35.0
    /// Lets characters turn and move in depth. The layer has to be 3D as well.
    var isPerCharacter3D = false

    var isActive: Bool { animators.contains { $0.isEnabled && !$0.values.isEmpty } }

    mutating func setValue(_ value: EffectValue, for key: EffectParameterKey) {
        for index in animators.indices {
            if animators[index].id == key.ownerID { animators[index].values[key.parameterID] = value }
            for selector in animators[index].selectors.indices where animators[index].selectors[selector].id == key.ownerID {
                animators[index].selectors[selector].values[key.parameterID] = value
            }
        }
    }

    mutating func updateAnimator(_ id: UUID, _ change: (inout TextAnimator) -> Void) {
        guard let index = animators.firstIndex(where: { $0.id == id }) else { return }
        change(&animators[index])
    }
}

/// A set of changes, and selectors that decide how much of them each character gets.
struct TextAnimator: ParameterOwner, Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    var name: String
    var isEnabled = true
    /// Only the properties that were added. See `TextAnimator.properties`.
    var values: [String: EffectValue] = [:]
    var selectors: [TextSelector] = []

    /// Every change an animator can make.
    static let properties: [EffectParameter] = [
        .vector("position", "Position"),
        .vector("scale", "Scale", Vec3(x: 100, y: 100, z: 100), unit: "%", step: 0.5),
        .angle("rotation", "Rotation"),
        .angle("rotationX", "X Rotation"),
        .angle("rotationY", "Y Rotation"),
        .percent("opacity", "Opacity", 0),
        .color("fillColor", "Fill Color", 0xFF3B30),
        .color("strokeColor", "Stroke Color", 0xFF3B30),
        .number("tracking", "Tracking", 0, -1000...5000, step: 1),
        .number("blur", "Blur", 0, 0...500, unit: "px", step: 0.25),
        .vector("anchorPoint", "Anchor Point"),
        .number("skew", "Skew", 0, -80...80, unit: "°", step: 0.5)
    ]
    /// These do nothing until characters are 3D.
    static let depthProperties: Set<String> = ["rotationX", "rotationY"]

    var parameters: [EffectParameter] { Self.properties.filter { values[$0.id] != nil } }

    mutating func addProperty(_ id: String) {
        guard values[id] == nil, let property = Self.properties.first(where: { $0.id == id }) else { return }
        values[id] = property.defaultValue(layerSize: .zero)
    }
}

/// Decides how strongly an animator affects each character.
struct TextSelector: ParameterOwner, Codable, Equatable, Identifiable, Sendable {
    enum Kind: String, Codable, CaseIterable, Sendable {
        case range, wiggly

        var title: String { self == .range ? "Range" : "Wiggle" }
    }

    enum Basis: Int, CaseIterable {
        case characters, charactersWithoutSpaces, words, lines

        var title: String {
            switch self {
            case .characters: "Characters"
            case .charactersWithoutSpaces: "Characters, No Spaces"
            case .words: "Words"
            case .lines: "Lines"
            }
        }
    }

    enum Mode: Int, CaseIterable {
        case add, subtract, intersect, min, max, difference

        var title: String { "\(self)".capitalized }
    }

    enum Shape: Int, CaseIterable {
        case square, rampUp, rampDown, triangle, round, smooth

        var title: String {
            switch self {
            case .square: "Square"
            case .rampUp: "Ramp Up"
            case .rampDown: "Ramp Down"
            case .triangle: "Triangle"
            case .round: "Round"
            case .smooth: "Smooth"
            }
        }
    }

    var id = UUID()
    var kind: Kind
    /// Parameters missing here use their defaults.
    var values: [String: EffectValue] = [:]

    var parameters: [EffectParameter] {
        let basis = EffectParameter.choice("basis", "Based On", Basis.allCases.map(\.title))
        func mode(_ value: Mode) -> EffectParameter { .choice("mode", "Mode", Mode.allCases.map(\.title), value.rawValue) }
        let seed = EffectParameter.number("seed", "Random Seed", 0, 0...10_000, step: 1)
        switch kind {
        case .range:
            let units = ["Percent", "Count"]
            // Reading the stored value directly: `choice` would ask for these parameters again.
            var unit = "%"
            if case .choice(1) = values["units"] { unit = "" }
            return [
                .number("start", "Start", 0, -1000...1000, unit: unit, step: 0.25),
                .number("end", "End", 100, -1000...1000, unit: unit, step: 0.25),
                .number("offset", "Offset", 0, -1000...1000, unit: unit, step: 0.5),
                basis,
                .choice("shape", "Shape", Shape.allCases.map(\.title)),
                .toggle("randomize", "Random Order"),
                seed,
                .percent("amount", "Amount", 100, -100...100),
                mode(.add),
                .choice("units", "Units", units),
                .percent("smoothness", "Smoothness", 100),
                .percent("easeHigh", "Ease High", 0, -100...100),
                .percent("easeLow", "Ease Low", 0, -100...100)
            ]
        case .wiggly:
            return [
                .percent("maximum", "Most", 100, -100...100),
                .percent("minimum", "Least", -100, -100...100),
                .number("speed", "Wiggles per Second", 2, 0...60, step: 0.05),
                .percent("correlation", "Togetherness", 50),
                basis,
                .toggle("lock", "Same for X, Y and Z"),
                seed,
                mode(.intersect),
                .angle("timePhase", "Time Phase"),
                .angle("spacePhase", "Order Phase")
            ]
        }
    }

    /// Parameters most people won't need to touch.
    static let advanced: Set<String> = [
        "mode", "units", "smoothness", "easeHigh", "easeLow", "seed", "timePhase", "spacePhase", "amount"
    ]
}

extension Layer {
    var isText: Bool { if case .text = content { true } else { false } }

    var isPerCharacter3D: Bool { isText && transform.is3D && textAnimation.isPerCharacter3D }
}
