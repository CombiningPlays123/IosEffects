extension EffectDefinition {
    static let mosaic = EffectDefinition("mosaic", "Mosaic", .stylize, [
        .number("columns", "Horizontal Blocks", 20, 1...400, step: 0.5),
        .number("rows", "Vertical Blocks", 20, 1...400, step: 0.5)
    ], shader: "mosaicEffect")
}
