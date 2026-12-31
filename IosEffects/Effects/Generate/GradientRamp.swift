extension EffectDefinition {
    static let gradientRamp = EffectDefinition("gradientRamp", "Gradient Ramp", .generate, [
        .point("start", "Start of Ramp", 0.5, 0), .color("startColor", "Start Color", 0xFF5D8F),
        .point("end", "End of Ramp", 0.5, 1), .color("endColor", "End Color", 0x4C6EF5),
        .choice("shape", "Ramp Shape", ["Linear", "Radial"]),
        .percent("scatter", "Ramp Scatter", 0),
        .opacity, .blendMode
    ], shader: "gradientRampEffect")
}
