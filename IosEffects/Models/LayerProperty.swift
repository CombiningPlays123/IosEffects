import Foundation

/// Describes one animatable property so the timeline and inspector can treat all of them alike.
struct LayerProperty: Identifiable {
    enum Reference {
        case number(WritableKeyPath<Layer, AnimatableProperty<Double>>)
        case vector(WritableKeyPath<Layer, AnimatableProperty<Vec3>>)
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

    func values(in layer: Layer, at time: Double) -> [Double] {
        switch reference {
        case .number(let path): [layer[keyPath: path].value(at: time)]
        case .vector(let path): Array(layer[keyPath: path].value(at: time).components.prefix(componentCount))
        }
    }

    func setValue(_ value: Double, component: Int, in layer: inout Layer, at time: Double) {
        let value = value.clamped(to: range)
        switch reference {
        case .number(let path):
            layer[keyPath: path].setValue(value, at: time)
        case .vector(let path):
            var components = layer[keyPath: path].value(at: time).components
            components[component] = value
            layer[keyPath: path].setValue(Vec3(components: components), at: time)
        }
    }

    func keyframes(in layer: Layer) -> [(id: UUID, time: Double)] {
        switch reference {
        case .number(let path): layer[keyPath: path].keyframes.map { ($0.id, $0.time) }
        case .vector(let path): layer[keyPath: path].keyframes.map { ($0.id, $0.time) }
        }
    }

    func isAnimated(in layer: Layer) -> Bool { !keyframes(in: layer).isEmpty }

    func setAnimated(_ animated: Bool, in layer: inout Layer, at time: Double) {
        switch reference {
        case .number(let path): layer[keyPath: path].setAnimated(animated, at: time)
        case .vector(let path): layer[keyPath: path].setAnimated(animated, at: time)
        }
    }

    func moveKeyframe(_ id: UUID, to time: Double, in layer: inout Layer) {
        switch reference {
        case .number(let path): layer[keyPath: path].updateKeyframe(id) { $0.time = time }
        case .vector(let path): layer[keyPath: path].updateKeyframe(id) { $0.time = time }
        }
    }

    /// Removes the keyframe at `time`, or adds one holding the current value.
    func toggleKeyframe(in layer: inout Layer, at time: Double) {
        switch reference {
        case .number(let path): Self.toggle(&layer[keyPath: path], at: time)
        case .vector(let path): Self.toggle(&layer[keyPath: path], at: time)
        }
    }

    private static func toggle<Value>(_ property: inout AnimatableProperty<Value>, at time: Double) {
        if let index = property.keyframeIndex(at: time) {
            property.removeKeyframes([property.keyframes[index].id])
        } else {
            property.setKeyframe(property.value(at: time), at: time)
        }
    }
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
        return list
    }
}
