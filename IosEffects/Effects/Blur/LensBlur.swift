extension EffectDefinition {
    static let lensBlur = EffectDefinition("lensBlur", "Camera Lens Blur", .blur, [
        .number("radius", "Blur Radius", 20, 0...200, unit: "px"),
        .choice("shape", "Iris Shape", ["Round", "Triangle", "Square", "Pentagon", "Hexagon", "Octagon"], 4),
        .angle("rotation", "Iris Rotation"),
        .percent("gain", "Highlight Gain", 30),
        .percent("threshold", "Highlight Threshold", 75)
    ], padding: { $0.number("radius") }) { c in
        guard c.number("radius") > 0 else { return c.input }
        let blurred = c.run("lensBlurEffect", [c.input], c.values.packed)
        // Hides the gaps between samples without softening the shape of highlights.
        return c.blur(blurred, radius: c.number("radius") * 0.12)
    }
}
