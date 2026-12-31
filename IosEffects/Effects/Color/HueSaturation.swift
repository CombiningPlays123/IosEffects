extension EffectDefinition {
    static let hueSaturation = EffectDefinition("hueSaturation", "Hue/Saturation", .color, [
        .angle("hue", "Hue"),
        .number("saturation", "Saturation", 0, -100...100, step: 0.5),
        .number("lightness", "Lightness", 0, -100...100, step: 0.5),
        .toggle("colorize", "Colorize"),
        .angle("colorizeHue", "Colorize Hue"),
        .percent("colorizeSaturation", "Colorize Saturation", 25)
    ], shader: "hueSaturationEffect")
}
