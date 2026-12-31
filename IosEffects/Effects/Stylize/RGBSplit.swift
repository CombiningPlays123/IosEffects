extension EffectDefinition {
    static let rgbSplit = EffectDefinition("rgbSplit", "RGB Split", .stylize, [
        .number("amount", "Amount", 15, 0...500, unit: "px", step: 0.5),
        .angle("angle", "Angle", 90),
        .percent("radial", "Lens Style", 0)
    ], padding: { $0.number("amount") }, shader: "rgbSplitEffect")
}
