extension EffectDefinition {
    static let exposure = EffectDefinition("exposure", "Exposure", .color, [
        .number("exposure", "Exposure", 0, -20...20, step: 0.02),
        .number("offset", "Offset", 0, -1...1, step: 0.002),
        .number("gamma", "Gamma Correction", 1, 0.01...10, step: 0.01)
    ], shader: "exposureEffect")
}
