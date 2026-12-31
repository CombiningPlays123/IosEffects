extension EffectParameter {
    /// How a generated picture combines with the layer. The order matches `generated` in `EffectBlend.h`.
    static let blendMode = choice("mode", "Blending Mode",
                                  ["Normal", "Add", "Multiply", "Screen", "Overlay", "Difference"])
    static let opacity = percent("opacity", "Opacity", 100)
}
