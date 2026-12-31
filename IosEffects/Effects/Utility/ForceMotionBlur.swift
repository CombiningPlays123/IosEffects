extension EffectDefinition {
    /// Blurs movement inside the layer, such as a composition's own animation or the effects above this one.
    static let forceMotionBlur = EffectDefinition("forceMotionBlur", "Force Motion Blur", .utility, [
        .number("samples", "Samples", 8, 2...32, step: 0.1),
        .number("shutter", "Shutter Angle", 180, 0...720, unit: "°", step: 1)
    ], note: innerMotionNote) { c in
        let count = Int(c.number("samples"))
        let shutter = c.number("shutter") / 360 / c.frameRate
        guard shutter > 0 else { return c.input }
        var sum = c.run("scaleLightEffect", [c.input], 0)
        for index in 0..<count {
            let offset = ((Double(index) + 0.5) / Double(count) - 0.5) * shutter
            guard let image = c.image(atOffset: offset) else { return c.input }
            let next = c.run("addLightEffect", [sum, image], 1 / Double(count))
            c.release(sum)
            c.release(image)
            sum = next
        }
        return sum
    }
}
