extension EffectDefinition {
    static let brightnessContrast = EffectDefinition("brightnessContrast", "Brightness & Contrast", .color, [
        .number("brightness", "Brightness", 0, -150...150, step: 0.5),
        .number("contrast", "Contrast", 0, -100...100, step: 0.5)
    ], shader: "brightnessContrastEffect")
}
