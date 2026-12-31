extension EffectDefinition {
    static let directionalBlur = EffectDefinition("directionalBlur", "Directional Blur", .blur, [
        .angle("angle", "Direction", 90),
        .number("length", "Blur Length", 40, 0...1000, unit: "px")
    ], padding: { $0.number("length") / 2 }, shader: "directionalBlurEffect")
}
