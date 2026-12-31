extension EffectDefinition {
    static let opticsCompensation = EffectDefinition("opticsCompensation", "Optics Compensation", .distort, [
        .number("fov", "Field of View", 60, 0...170, unit: "°", step: 0.5),
        .toggle("reverse", "Reverse Distortion"),
        .point("center", "View Center")
    ], shader: "opticsCompensationEffect")
}
