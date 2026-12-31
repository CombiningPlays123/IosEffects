extension EffectDefinition {
    private static let channels = ["Red", "Green", "Blue", "Alpha", "Luminance", "Off"]

    static let displacementMap = EffectDefinition("displacementMap", "Displacement Map", .distort, [
        .layer("map", "Map Layer"),
        .choice("channelX", "For Horizontal", channels, 0),
        .number("amountX", "Max Horizontal", 20, -2000...2000, unit: "px"),
        .choice("channelY", "For Vertical", channels, 1),
        .number("amountY", "Max Vertical", 20, -2000...2000, unit: "px"),
        .toggle("wraps", "Mirror Edges")
    ], padding: { max(abs($0.number("amountX")), abs($0.number("amountY"))) }) { c in
        c.run("displacementMapEffect", [c.input, c.layerImage("map") ?? c.input], c.values.packed)
    }
}
