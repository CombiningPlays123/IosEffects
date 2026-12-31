extension EffectDefinition {
    static let lensFlare = EffectDefinition("lensFlare", "Lens Flare", .generate, [
        .point("center", "Flare Center", 0.25, 0.25),
        .percent("brightness", "Flare Brightness", 100, 0...300),
        .percent("size", "Size", 100, 1...500),
        .choice("type", "Lens Type", ["Zoom", "Wide", "Anamorphic"]),
        .color("color", "Color", 0xFFC98A)
    ], shader: "lensFlareEffect")
}
