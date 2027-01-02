import Foundation

/// One line in a shape layer: an outline, a paint, something that changes outlines, or a group of these.
/// Paints and changes act on every outline above them in the same group.
struct ShapeItem: ParameterOwner, Codable, Equatable, Identifiable, Sendable {
    enum Kind: String, Codable, CaseIterable, Identifiable, Sendable {
        case group, rectangle, ellipse, star, path
        case fill, stroke, gradientFill, gradientStroke
        case trim, repeater, offset, roundCorners, wiggle

        var id: Self { self }

        static let outlines: [Kind] = [.rectangle, .ellipse, .star, .path]
        static let paints: [Kind] = [.fill, .stroke, .gradientFill, .gradientStroke]
        static let operators: [Kind] = [.trim, .repeater, .offset, .roundCorners, .wiggle]

        var title: String {
            switch self {
            case .group: "Group"
            case .rectangle: "Rectangle"
            case .ellipse: "Ellipse"
            case .star: "Star"
            case .path: "Path"
            case .fill: "Fill"
            case .stroke: "Stroke"
            case .gradientFill: "Gradient Fill"
            case .gradientStroke: "Gradient Stroke"
            case .trim: "Trim Paths"
            case .repeater: "Repeater"
            case .offset: "Offset Paths"
            case .roundCorners: "Round Corners"
            case .wiggle: "Wiggle Paths"
            }
        }

        var symbolName: String {
            switch self {
            case .group: "folder"
            case .rectangle: "rectangle"
            case .ellipse: "circle"
            case .star: "star"
            case .path: "scribble"
            case .fill: "paintbrush.fill"
            case .stroke: "pencil.line"
            case .gradientFill, .gradientStroke: "circle.lefthalf.filled"
            case .trim: "scissors"
            case .repeater: "square.on.square"
            case .offset: "square.dashed"
            case .roundCorners: "app"
            case .wiggle: "waveform.path"
            }
        }
    }

    var id = UUID()
    var kind: Kind
    var name: String
    var isEnabled = true
    /// Parameters missing here use their defaults.
    var values: [String: EffectValue] = [:]
    /// What a group holds, topmost first.
    var items: [ShapeItem] = []

    init(_ kind: Kind, name: String? = nil, _ values: [String: EffectValue] = [:], items: [ShapeItem] = []) {
        self.kind = kind
        self.name = name ?? kind.title
        self.values = values
        self.items = items
    }

    var parameters: [EffectParameter] {
        let hundred = Vec3(x: 100, y: 100, z: 100)
        let position = EffectParameter.vector("position", "Position", unit: "")
        let size = EffectParameter.vector("size", "Size", Vec3(x: 300, y: 300), unit: "px")
        let opacity = EffectParameter.percent("opacity", "Opacity", 100)
        let joins = ["Miter", "Round", "Bevel"]
        let strokeStyle: [EffectParameter] = [
            .number("width", "Width", 12, 0...2000, unit: "px", step: 0.25),
            .choice("cap", "Line Ends", ["Flat", "Round", "Square"]),
            .choice("join", "Corners", joins),
            .number("dash", "Dash Length", 0, 0...5000, unit: "px", step: 0.5),
            .number("gap", "Dash Gap", 0, 0...5000, unit: "px", step: 0.5),
            .number("dashOffset", "Dash Offset", 0, -100_000...100_000, unit: "px")
        ]
        let gradient: [EffectParameter] = [
            .choice("type", "Type", ["Linear", "Radial"]),
            .vector("start", "Start Point", Vec3(x: -150, y: 0)),
            .vector("end", "End Point", Vec3(x: 150, y: 0)),
            .color("startColor", "Start Color", 0xFF8A5C),
            .percent("startOpacity", "Start Opacity", 100),
            .color("endColor", "End Color", 0x7B4DFF),
            .percent("endOpacity", "End Opacity", 100),
            .percent("midpoint", "Midpoint", 50, 1...99)
        ]
        switch kind {
        case .group:
            return [.vector("anchor", "Anchor Point"), position,
                    .vector("scale", "Scale", hundred, unit: "%", step: 0.5), .angle("rotation", "Rotation"), opacity]
        case .rectangle:
            return [size, position, .number("roundness", "Roundness", 0, 0...5000, unit: "px", step: 0.5)]
        case .ellipse:
            return [size, position]
        case .star:
            let isPolygon: Bool = if case .choice(1) = values["type"] { true } else { false }
            return [
                .choice("type", "Type", ["Star", "Polygon"]),
                .number("points", "Points", 5, 3...100, step: 0.05), position, .angle("rotation", "Rotation"),
                .number("outerRadius", "Outer Radius", 150, 0...10_000, unit: "px")
            ] + (isPolygon ? [] : [.number("innerRadius", "Inner Radius", 68, 0...10_000, unit: "px")])
                + [.percent("outerRoundness", "Outer Roundness", 0, -500...500)]
                + (isPolygon ? [] : [.percent("innerRoundness", "Inner Roundness", 0, -500...500)])
        case .path:
            return [.path("path", "Path")]
        case .fill:
            return [.color("color", "Color", 0x4C8DF0), opacity, .choice("rule", "Overlaps", ["Fill", "Cut Out"])]
        case .stroke:
            return [.color("color", "Color", 0xFFFFFF), opacity] + strokeStyle
        case .gradientFill:
            return gradient + [opacity, .choice("rule", "Overlaps", ["Fill", "Cut Out"])]
        case .gradientStroke:
            return gradient + [opacity] + strokeStyle
        case .trim:
            return [.percent("start", "Start", 0), .percent("end", "End", 100), .angle("offset", "Offset"),
                    .choice("order", "Several Paths", ["Together", "One After Another"])]
        case .repeater:
            return [.number("copies", "Copies", 3, 0...200, step: 0.05), .number("offset", "Offset", 0, -1000...1000, step: 0.02),
                    .choice("stacking", "Stack Copies", ["Below", "Above"]),
                    .vector("anchor", "Anchor Point"), .vector("position", "Position", Vec3(x: 100, y: 0)),
                    .vector("scale", "Scale", hundred, unit: "%", step: 0.5), .angle("rotation", "Rotation"),
                    .percent("startOpacity", "Start Opacity", 100), .percent("endOpacity", "End Opacity", 100)]
        case .offset:
            return [.number("amount", "Amount", 20, -5000...5000, unit: "px", step: 0.5), .choice("join", "Corners", joins)]
        case .roundCorners:
            return [.number("radius", "Radius", 30, 0...5000, unit: "px", step: 0.5)]
        case .wiggle:
            return [.number("size", "Size", 20, 0...5000, unit: "px", step: 0.25),
                    .number("detail", "Detail", 3, 0...20, step: 0.05), .toggle("smooth", "Smooth Points", true),
                    .number("speed", "Wiggles per Second", 2, 0...60, step: 0.05),
                    .percent("correlation", "Togetherness", 50), .angle("timePhase", "Time Phase"),
                    .number("seed", "Random Seed", 0, 0...10_000, step: 1)]
        }
    }

    /// The same item, and everything in it, with identities of its own.
    func copied() -> ShapeItem {
        var copy = self
        copy.id = UUID()
        copy.items = items.map { $0.copied() }
        return copy
    }
}

extension [ShapeItem] {
    /// Every item, including those inside groups.
    var flattened: [ShapeItem] { flatMap { [$0] + $0.items.flattened } }

    func item(_ id: UUID) -> ShapeItem? { flattened.first { $0.id == id } }

    /// The groups an item sits in, outermost first. `nil` when the item isn't here.
    func groups(around id: UUID) -> [ShapeItem]? {
        for item in self {
            if item.id == id { return [] }
            if let inner = item.items.groups(around: id) { return [item] + inner }
        }
        return nil
    }

    mutating func update(_ id: UUID, _ change: (inout ShapeItem) -> Void) {
        for index in indices {
            if self[index].id == id { return change(&self[index]) }
            self[index].items.update(id, change)
        }
    }

    mutating func remove(_ id: UUID) {
        removeAll { $0.id == id }
        for index in indices { self[index].items.remove(id) }
    }

    /// Runs a change on the list an item is in, with the item's place there.
    mutating func withSiblings(of id: UUID, _ change: (inout [ShapeItem], Int) -> Void) {
        if let index = firstIndex(where: { $0.id == id }) { return change(&self, index) }
        for index in indices { self[index].items.withSiblings(of: id, change) }
    }
}

extension ShapeItem {
    private static func vector(_ x: Double, _ y: Double) -> EffectValue { .point(AnimatableProperty(Vec3(x: x, y: y))) }
    private static func number(_ value: Double) -> EffectValue { .number(AnimatableProperty(value)) }

    /// An outline with a fill, in a group of its own. Shapes are centered on zero.
    static func group(_ name: String, _ outline: ShapeItem, fill: RGBA) -> ShapeItem {
        ShapeItem(.group, name: name, items: [outline, ShapeItem(.fill, ["color": .color(AnimatableProperty(fill))])])
    }

    static func rectangle(width: Double, height: Double, roundness: Double = 0) -> ShapeItem {
        ShapeItem(.rectangle, ["size": vector(width, height), "roundness": number(roundness)])
    }

    static func ellipse(width: Double, height: Double) -> ShapeItem {
        ShapeItem(.ellipse, ["size": vector(width, height)])
    }

    static func star(radius: Double, points: Int = 5, isPolygon: Bool = false) -> ShapeItem {
        ShapeItem(.star, name: isPolygon ? "Polygon" : "Star", [
            "type": .choice(isPolygon ? 1 : 0), "points": number(Double(points)), "outerRadius": number(radius),
            "innerRadius": number(radius * 0.45)
        ])
    }

    static func path(_ path: PathShape) -> ShapeItem { ShapeItem(.path, ["path": .path(AnimatableProperty(path))]) }

    /// The adjustable version of a ready-made shape.
    init(_ content: ShapeContent) {
        let width = content.width, height = content.height
        switch content.kind {
        case .rectangle:
            self = .group(content.kind.title, .rectangle(width: width, height: height), fill: content.fill)
        case .roundedRectangle:
            self = .group(content.kind.title, .rectangle(width: width, height: height, roundness: min(width, height) * 0.2),
                          fill: content.fill)
        case .ellipse:
            self = .group(content.kind.title, .ellipse(width: width, height: height), fill: content.fill)
        case .polygon, .star:
            let isPolygon = content.kind == .polygon
            self = .group(content.kind.title, .star(radius: width / 2, points: isPolygon ? 6 : 5, isPolygon: isPolygon),
                          fill: content.fill)
            if width != height, width > 0 { values["scale"] = Self.vector(100, height / width * 100) }
        }
    }
}

extension Layer {
    var isShape: Bool { if case .shape = content { true } else { false } }

    /// Turns a ready-made shape into items that can be adjusted one by one.
    mutating func unpackShape() {
        if case .shape(let shape) = content, shapes == nil { shapes = [ShapeItem(shape)] }
    }
}
