extension EffectDefinition {
    static let emboss = EffectDefinition("emboss", "Emboss", .stylize, [
        .angle("angle", "Direction", 45),
        .number("relief", "Relief", 2, 0...30, unit: "px", step: 0.05),
        .percent("contrast", "Contrast", 100, 0...400),
        .toggle("keepsColor", "Keep Color"),
        .percent("blend", "Blend With Original", 0)
    ], shader: "embossEffect")
}
