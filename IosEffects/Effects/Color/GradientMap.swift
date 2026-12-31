extension EffectDefinition {
    static let gradientMap = EffectDefinition("gradientMap", "Gradient Map", .color, [
        .choice("source", "Get Phase From", ["Brightness", "Red", "Green", "Blue", "Hue", "Saturation", "Alpha"]),
        .color("color1", "Color 1", 0x10002B),
        .color("color2", "Color 2", 0x7B2CBF),
        .color("color3", "Color 3", 0xFF5D8F),
        .color("color4", "Color 4", 0xFFE66D),
        .number("cycles", "Cycles", 1, 0.1...20, step: 0.02),
        .angle("phase", "Phase Shift"),
        .toggle("wraps", "Seamless Loop"),
        .percent("blend", "Blend With Original", 0)
    ], shader: "gradientMapEffect")
}
