extension EffectDefinition {
    static let blockDissolve = EffectDefinition("blockDissolve", "Block Dissolve", .transition, [
        .percent("completion", "Transition Completion", 0),
        .number("width", "Block Width", 20, 1...1000, unit: "px", step: 0.5),
        .number("height", "Block Height", 20, 1...1000, unit: "px", step: 0.5),
        .percent("softness", "Softness", 0)
    ], shader: "blockDissolveEffect")
}
