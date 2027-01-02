import Metal

enum EffectCategory: String, CaseIterable, Identifiable {
    case blur, stylize, color, distort, generate, motion, keying, transition, utility

    var id: Self { self }

    var title: String {
        switch self {
        case .blur: "Blur & Sharpen"
        case .stylize: "Stylize"
        case .color: "Color"
        case .distort: "Distort"
        case .generate: "Generate"
        case .motion: "Motion & Time"
        case .keying: "Keying & Matte"
        case .transition: "Transition"
        case .utility: "Utility"
        }
    }
}

/// What an effect is called, what can be adjusted, and how it draws. Each effect has its own Swift file,
/// next to a `.metal` file with its shaders.
struct EffectDefinition: Identifiable {
    var id: String
    var title: String
    var category: EffectCategory
    var parameters: [EffectParameter]
    /// A hint shown under the effect's name.
    var note: String?
    /// Extra transparent border the effect needs around the layer, in layer pixels.
    var padding: @MainActor (EffectValues) -> Double = { _ in 0 }
    var render: @MainActor (EffectContext) -> MTLTexture

    init(_ id: String, _ title: String, _ category: EffectCategory, _ parameters: [EffectParameter],
         note: String? = nil,
         padding: @escaping @MainActor (EffectValues) -> Double = { _ in 0 },
         render: @escaping @MainActor (EffectContext) -> MTLTexture) {
        self.id = id
        self.title = title
        self.category = category
        self.parameters = parameters
        self.note = note
        self.padding = padding
        self.render = render
    }

    /// A single-pass effect. The shader gets each parameter as one `float4`, in order.
    init(_ id: String, _ title: String, _ category: EffectCategory, _ parameters: [EffectParameter],
         note: String? = nil,
         padding: @escaping @MainActor (EffectValues) -> Double = { _ in 0 }, shader: String) {
        self.init(id, title, category, parameters, note: note, padding: padding) { $0.run(shader, [$0.input], $0.values.packed) }
    }
}

/// An effect's parameters at one moment, with keyframes and expressions applied.
struct EffectValues {
    private let numbers: [String: SIMD4<Double>]
    private let curves: [String: [Vec2]]
    private let layers: [String: UUID]
    private let paths: [String: PathShape]
    /// Every parameter in order, ready for a shader.
    let packed: [SIMD4<Float>]

    init(_ owner: some ParameterOwner, layer: Layer, layerSize: CGSize = .zero, geometry: LayerGeometry) {
        let parameters = owner.parameters
        var numbers: [String: SIMD4<Double>] = [:]
        var curves: [String: [Vec2]] = [:]
        var layers: [String: UUID] = [:]
        var paths: [String: PathShape] = [:]
        for parameter in parameters {
            var result = SIMD4<Double>.zero
            switch owner.values[parameter.id] ?? parameter.defaultValue(layerSize: layerSize) {
            case .number(let property):
                result.x = geometry.value(property, of: layer)
                // Expressions can produce anything, so hold results to what the shader expects.
                if case .number(_, let range, _, _) = parameter.kind { result.x = result.x.clamped(to: range) }
            case .point(let property):
                let point = geometry.value(property, of: layer)
                result = SIMD4(point.x, point.y, point.z, 0)
            case .color(let property):
                let color = geometry.value(property, of: layer)
                result = SIMD4(color.r, color.g, color.b, color.a)
            case .toggle(let isOn): result.x = isOn ? 1 : 0
            case .choice(let index): result.x = Double(index)
            case .layer(let id): layers[parameter.id] = id
            case .curve(let points): curves[parameter.id] = points
            case .path(let property): paths[parameter.id] = geometry.value(property, of: layer)
            }
            numbers[parameter.id] = result
        }
        self.numbers = numbers
        self.curves = curves
        self.layers = layers
        self.paths = paths
        packed = parameters.map { SIMD4<Float>(numbers[$0.id] ?? .zero) }
    }

    func number(_ id: String) -> Double { numbers[id]?.x ?? 0 }
    func point(_ id: String) -> SIMD2<Double> { numbers[id].map { SIMD2($0.x, $0.y) } ?? .zero }
    func vector(_ id: String) -> SIMD3<Double> { numbers[id].map { SIMD3($0.x, $0.y, $0.z) } ?? .zero }
    func color(_ id: String) -> SIMD4<Float> { SIMD4<Float>(numbers[id] ?? .zero) }
    func isOn(_ id: String) -> Bool { number(id) != 0 }
    func choice(_ id: String) -> Int { Int(number(id)) }
    func curve(_ id: String) -> [Vec2] { curves[id] ?? [] }
    func path(_ id: String) -> PathShape { paths[id] ?? PathShape() }
    func layer(_ id: String) -> UUID? { layers[id] }
}
