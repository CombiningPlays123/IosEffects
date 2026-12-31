extension EffectDefinition {
    static let radialBlur = EffectDefinition("radialBlur", "Radial Blur", .blur, [
        .number("amount", "Amount", 15, 0...100),
        .point("center", "Center"),
        .choice("type", "Type", ["Spin", "Zoom"])
    ], padding: { $0.number("amount") * 2 }, shader: "radialBlurEffect")
}
