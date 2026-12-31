extension EffectDefinition {
    static let polarCoordinates = EffectDefinition("polarCoordinates", "Polar Coordinates", .distort, [
        .percent("interpolation", "Interpolation", 100),
        .choice("type", "Conversion", ["Rect to Polar", "Polar to Rect"])
    ], shader: "polarCoordinatesEffect")
}
