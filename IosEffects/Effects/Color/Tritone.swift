extension EffectDefinition {
    static let tritone = EffectDefinition("tritone", "Tritone", .color, [
        .color("highlights", "Highlights", 0xFFFFFF),
        .color("midtones", "Midtones", 0x7F5B3A),
        .color("shadows", "Shadows", 0x000000),
        .percent("blend", "Blend With Original", 0)
    ], shader: "tritoneEffect")
}
