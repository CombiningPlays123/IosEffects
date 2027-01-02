import Foundation

/// Describes one animatable property so the timeline and inspector can treat all of them alike.
struct LayerProperty: Identifiable {
    enum Reference {
        case number(WritableKeyPath<Layer, AnimatableProperty<Double>>)
        case vector(WritableKeyPath<Layer, AnimatableProperty<Vec3>>)
        case color(WritableKeyPath<Layer, AnimatableProperty<RGBA>>)
        case path(WritableKeyPath<Layer, AnimatableProperty<PathShape>>)
    }

    var id: String
    var title: String
    var unit = ""
    var reference: Reference
    /// How many of a vector's components to show.
    var componentCount = 1
    /// Change per point of finger movement while scrubbing.
    var scrubStep = 1.0
    var range: ClosedRange<Double> = -1_000_000...1_000_000

    var isPath: Bool { if case .path = reference { true } else { false } }

    func read(_ layer: Layer) -> any KeyframedProperty {
        switch reference {
        case .number(let path): layer[keyPath: path]
        case .vector(let path): layer[keyPath: path]
        case .color(let path): layer[keyPath: path]
        case .path(let path): layer[keyPath: path]
        }
    }

    func modify(_ layer: inout Layer, _ change: (inout any KeyframedProperty) -> Void) {
        var property = read(layer)
        change(&property)
        switch (reference, property) {
        case (.number(let path), let property as AnimatableProperty<Double>): layer[keyPath: path] = property
        case (.vector(let path), let property as AnimatableProperty<Vec3>): layer[keyPath: path] = property
        case (.color(let path), let property as AnimatableProperty<RGBA>): layer[keyPath: path] = property
        case (.path(let path), let property as AnimatableProperty<PathShape>): layer[keyPath: path] = property
        default: assertionFailure("A property can't change type")
        }
    }

    func values(in layer: Layer, at time: Double) -> [Double] {
        Array(read(layer).components(at: time).prefix(componentCount))
    }

    /// `proportional` scales the other components by the same ratio.
    func setValue(_ value: Double, component: Int, in layer: inout Layer, at time: Double,
                  proportional: Bool = false) {
        modify(&layer) {
            var components = $0.components(at: time)
            let value = value.clamped(to: range)
            if proportional {
                let old = components[component]
                components = components.map { old == 0 ? value : $0 * value / old }
            }
            components[component] = value
            $0.setComponents(components, at: time)
        }
    }

    func keyframes(in layer: Layer) -> [KeyframeSummary] { read(layer).summaries }

    func isAnimated(in layer: Layer) -> Bool { read(layer).isAnimated }
}

extension Layer {
    var properties: [LayerProperty] {
        let isCamera = content == .camera
        let is3D = isCamera || transform.is3D
        let axes = is3D ? 3 : 2
        var list = [
            LayerProperty(id: "anchorPoint", title: isCamera ? "Point of Interest" : "Anchor Point",
                          reference: .vector(\.transform.anchorPoint), componentCount: axes),
            LayerProperty(id: "position", title: "Position",
                          reference: .vector(\.transform.position), componentCount: axes)
        ]
        if !isCamera {
            list.append(LayerProperty(id: "scale", title: "Scale", unit: "%",
                                      reference: .vector(\.transform.scale), componentCount: axes, scrubStep: 0.5))
        }
        if is3D {
            list.append(LayerProperty(id: "rotationX", title: "X Rotation", unit: "°",
                                      reference: .number(\.transform.rotationX), scrubStep: 0.5))
            list.append(LayerProperty(id: "rotationY", title: "Y Rotation", unit: "°",
                                      reference: .number(\.transform.rotationY), scrubStep: 0.5))
        }
        list.append(LayerProperty(id: "rotationZ", title: is3D ? "Z Rotation" : "Rotation", unit: "°",
                                  reference: .number(\.transform.rotationZ), scrubStep: 0.5))
        if isCamera {
            list.append(LayerProperty(id: "zoom", title: "Zoom", unit: "px",
                                      reference: .number(\.cameraZoom), scrubStep: 5, range: 1...100_000))
        } else {
            list.append(LayerProperty(id: "opacity", title: "Opacity", unit: "%",
                                      reference: .number(\.transform.opacity), scrubStep: 0.5, range: 0...100))
        }
        if supportsTimeRemap && timeRemap != nil {
            list.append(LayerProperty(id: "timeRemap", title: "Time Remap", unit: "s",
                                      reference: .number(\.timeRemapProperty), scrubStep: 0.01, range: 0...100_000))
        }
        return list
    }
}

extension Layer {
    func property(_ id: String) -> LayerProperty? {
        (id.hasPrefix("fx.") ? effectProperties : properties).first { $0.id == id }
    }
}
