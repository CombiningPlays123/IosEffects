import Foundation

extension EffectDefinition {
    static let echo = EffectDefinition("echo", "Echo", .motion, [
        .number("time", "Echo Time", -0.07, -5...5, unit: "s", step: 0.002),
        .number("count", "Number of Echoes", 5, 1...30, step: 0.05),
        .number("intensity", "Starting Intensity", 0.7, 0...1, step: 0.005),
        .number("decay", "Decay", 0.75, 0...1, step: 0.005),
        .choice("operator", "Echo Operator", ["In Back", "In Front", "Add", "Screen", "Maximum", "Blend"])
    ], note: innerMotionNote) { c in
        var result = c.input
        for index in 1...max(Int(c.number("count")), 1) {
            let strength = c.number("intensity") * pow(c.number("decay"), Double(index - 1))
            guard strength > 0.004, let image = c.image(atOffset: c.number("time") * Double(index)) else { break }
            let next = c.run("echoEffect", [result, image], strength, Double(c.values.choice("operator")))
            c.release(result)
            c.release(image)
            result = next
        }
        return result
    }

    static let innerMotionNote =
        "Sees movement inside the layer. To include the layer’s own keyframes, pre-compose it first."
}
