extension EffectDefinition {
    static let waveWarp = EffectDefinition("waveWarp", "Wave Warp", .distort, [
        .choice("type", "Wave Type", ["Sine", "Square", "Triangle", "Sawtooth", "Noise"]),
        .number("height", "Wave Height", 20, -500...500, unit: "px"),
        .number("width", "Wave Width", 120, 1...2000, unit: "px"),
        .angle("direction", "Direction", 90),
        .number("speed", "Wave Speed", 1, -50...50, step: 0.02),
        .angle("phase", "Phase")
    ], padding: { abs($0.number("height")) }, shader: "waveWarpEffect")
}
