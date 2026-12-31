extension EffectDefinition {
    static let levels = EffectDefinition("levels", "Levels", .color, [
        .choice("channel", "Channel", ["RGB", "Red", "Green", "Blue", "Alpha"]),
        .number("inputBlack", "Input Black", 0, 0...255),
        .number("inputWhite", "Input White", 255, 0...255),
        .number("gamma", "Gamma", 1, 0.1...10, step: 0.01),
        .number("outputBlack", "Output Black", 0, 0...255),
        .number("outputWhite", "Output White", 255, 0...255)
    ], shader: "levelsEffect")
}
