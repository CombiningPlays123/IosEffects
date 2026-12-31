extension EffectDefinition {
    static let changeToColor = EffectDefinition("changeToColor", "Change to Color", .color, [
        .color("from", "From", 0xFF0000),
        .color("to", "To", 0x0066FF),
        .percent("hue", "Hue Tolerance", 10),
        .percent("lightness", "Lightness Tolerance", 50),
        .percent("saturation", "Saturation Tolerance", 50),
        .percent("softness", "Softness", 30),
        .toggle("showMatte", "View Correction Matte")
    ], shader: "changeToColorEffect")
}
