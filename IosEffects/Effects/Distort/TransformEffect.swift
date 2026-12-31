extension EffectDefinition {
    static let transform = EffectDefinition("transform", "Transform", .distort, [
        .point("anchor", "Anchor Point"),
        .point("position", "Position"),
        .percent("scaleX", "Scale Width", 100, -10_000...10_000),
        .percent("scaleY", "Scale Height", 100, -10_000...10_000),
        .number("skew", "Skew", 0, -85...85, unit: "°", step: 0.5),
        .angle("rotation", "Rotation"),
        .percent("opacity", "Opacity", 100)
    ], padding: { v in
        let isMoved = v.point("anchor") != v.point("position") || v.number("rotation") != 0 || v.number("skew") != 0
            || v.number("scaleX") != 100 || v.number("scaleY") != 100
        // The renderer limits this to what could be seen.
        return isMoved ? 100_000 : 0
    }, shader: "transformEffect")
}
