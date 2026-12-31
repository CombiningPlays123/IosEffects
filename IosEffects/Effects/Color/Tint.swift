extension EffectDefinition {
    static let tint = EffectDefinition("tint", "Tint", .color, [
        .color("black", "Map Black To", 0x000000),
        .color("white", "Map White To", 0xFFFFFF),
        .percent("amount", "Amount to Tint", 100)
    ], shader: "tintEffect")
}
