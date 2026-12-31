extension EffectDefinition {
    static let bulge = EffectDefinition("bulge", "Bulge", .distort, [
        .number("radiusX", "Horizontal Radius", 200, 1...4000, unit: "px"),
        .number("radiusY", "Vertical Radius", 200, 1...4000, unit: "px"),
        .point("center", "Center"),
        .number("height", "Bulge Height", 0.8, -2...1, step: 0.01)
    ], shader: "bulgeEffect")
}
