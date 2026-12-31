extension EffectDefinition {
    static let grid = EffectDefinition("grid", "Grid", .generate, [
        .point("anchor", "Anchor"),
        .number("width", "Width", 80, 2...4000, unit: "px"),
        .number("height", "Height", 80, 2...4000, unit: "px"),
        .number("border", "Border", 4, 0...500, unit: "px", step: 0.1),
        .number("feather", "Feather", 0, 0...500, unit: "px", step: 0.5),
        .toggle("invert", "Invert Grid"),
        .color("color", "Color", 0xFFFFFF),
        .opacity, .blendMode,
        .toggle("cutsOut", "Cut Out Gaps")
    ], shader: "gridEffect")
}
