extension EffectDefinition {
    static let fourColorGradient = EffectDefinition("fourColorGradient", "4-Color Gradient", .generate, [
        .point("point1", "Point 1", 0.1, 0.1), .color("color1", "Color 1", 0xFFD166),
        .point("point2", "Point 2", 0.9, 0.1), .color("color2", "Color 2", 0x06D6A0),
        .point("point3", "Point 3", 0.1, 0.9), .color("color3", "Color 3", 0xEF476F),
        .point("point4", "Point 4", 0.9, 0.9), .color("color4", "Color 4", 0x4361EE),
        .number("blend", "Blend", 100, 1...500),
        .opacity, .blendMode
    ], shader: "fourColorGradientEffect")
}
