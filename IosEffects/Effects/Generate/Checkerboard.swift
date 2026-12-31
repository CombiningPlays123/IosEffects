extension EffectDefinition {
    static let checkerboard = EffectDefinition("checkerboard", "Checkerboard", .generate, [
        .point("anchor", "Anchor"),
        .number("width", "Width", 60, 1...4000, unit: "px"),
        .number("height", "Height", 60, 1...4000, unit: "px"),
        .number("feather", "Feather", 0, 0...500, unit: "px", step: 0.5),
        .color("color", "Color", 0xFFFFFF),
        .opacity, .blendMode,
        .toggle("cutsOut", "Cut Out Gaps")
    ], shader: "checkerboardEffect")
}
