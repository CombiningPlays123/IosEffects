extension EffectDefinition {
    static let findEdges = EffectDefinition("findEdges", "Find Edges", .stylize, [
        .toggle("invert", "Invert"),
        .percent("blend", "Blend With Original", 0)
    ], shader: "findEdgesEffect")
}
