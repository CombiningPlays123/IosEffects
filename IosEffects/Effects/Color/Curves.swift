extension EffectDefinition {
    static let curves = EffectDefinition("curves", "Curves", .color, [
        .curve("rgb", "RGB"), .curve("red", "Red"), .curve("green", "Green"), .curve("blue", "Blue")
    ]) { c in
        let master = CurveSpline(c.values.curve("rgb"))
        let tables = ["red", "green", "blue"].map { id -> [Double] in
            CurveSpline(c.values.curve(id)).table.map(master.value(at:))
        }
        guard let table = c.lookupTable(tables) else { return c.input }
        return c.run("curvesEffect", [c.input, table], [])
    }
}
