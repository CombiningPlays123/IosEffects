extension EffectDefinition {
    static let invert = EffectDefinition("invert", "Invert", .color, [
        .choice("channel", "Channel", ["RGB", "Red", "Green", "Blue", "Hue", "Lightness", "Alpha"]),
        .percent("blend", "Blend With Original", 0)
    ], shader: "invertEffect")
}
