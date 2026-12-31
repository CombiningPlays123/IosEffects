extension EffectDefinition {
    static let vibrance = EffectDefinition("vibrance", "Vibrance", .color, [
        .number("vibrance", "Vibrance", 0, -100...100, step: 0.5),
        .number("saturation", "Saturation", 0, -100...100, step: 0.5)
    ], shader: "vibranceEffect")
}
