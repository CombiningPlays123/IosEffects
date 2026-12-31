extension EffectDefinition {
    static let fill = EffectDefinition("fill", "Fill", .color, [
        .color("color", "Color", 0xFF3B30),
        .percent("opacity", "Opacity", 100)
    ], shader: "fillEffect")
}
