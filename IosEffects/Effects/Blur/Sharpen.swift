extension EffectDefinition {
    static let sharpen = EffectDefinition("sharpen", "Sharpen", .blur, [
        .number("amount", "Sharpen Amount", 50, 0...500)
    ], shader: "sharpenEffect")
}
