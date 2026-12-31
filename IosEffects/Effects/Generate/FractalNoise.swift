extension EffectDefinition {
    static let fractalNoise = EffectDefinition("fractalNoise", "Fractal Noise", .generate, [
        .choice("type", "Fractal Type", ["Basic", "Turbulent", "Ridged", "Blocks"]),
        .toggle("invert", "Invert"),
        .percent("contrast", "Contrast", 150, 0...1000),
        .number("brightness", "Brightness", 0, -200...200, step: 0.5),
        .angle("rotation", "Rotation"),
        .percent("scaleX", "Scale Width", 100, 1...5000),
        .percent("scaleY", "Scale Height", 100, 1...5000),
        .point("offset", "Offset"),
        .number("complexity", "Complexity", 6, 1...10, step: 0.02),
        .percent("influence", "Sub Influence", 60),
        .angle("evolution", "Evolution"),
        .opacity, .blendMode
    ], shader: "fractalNoiseEffect")
}
