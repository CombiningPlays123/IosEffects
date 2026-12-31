extension EffectDefinition {
    static let lumaKey = EffectDefinition("lumaKey", "Luma Key", .keying, [
        .choice("type", "Key Type", ["Key Out Darker", "Key Out Brighter", "Key Out Similar", "Key Out Dissimilar"]),
        .percent("threshold", "Threshold", 20),
        .percent("tolerance", "Tolerance", 10),
        .percent("softness", "Edge Softness", 10)
    ], shader: "lumaKeyEffect")
}
