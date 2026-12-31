extension EffectDefinition {
    static let posterize = EffectDefinition("posterize", "Posterize", .stylize, [
        .number("levels", "Levels", 6, 2...64, step: 0.1)
    ], shader: "posterizeEffect")
}
