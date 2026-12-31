import SwiftUI

struct LayerOptions: View {
    var model: EditorModel
    var layer: Layer

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if layer.content.isDrawable {
                picker("Blend mode", \.blendMode) {
                    ForEach(BlendMode.allCases) { Text($0.title).tag($0) }
                }
                Toggle("Motion blur", isOn: binding(\.hasMotionBlur, "Motion Blur"))
            }
            if layer.supportsTimeRemap {
                Toggle("Time remapping", isOn: Binding { layer.timeRemap != nil } set: { isOn in
                    model.editLayer(layer.id, "Time Remapping") { $0.setTimeRemapped(isOn) }
                })
                HStack {
                    Text("Speed ramp")
                    Spacer()
                    Menu("Choose") {
                        ForEach(SpeedRamp.allCases) { ramp in
                            Button(ramp.title) {
                                model.editLayer(layer.id, "Speed Ramp") {
                                    $0.timeRemap = ramp.remap(over: $0.layerTimeRange)
                                }
                            }
                        }
                    }
                }
            }
            if layer.content != .camera {
                Toggle("3D layer", isOn: binding(\.transform.is3D, "3D Layer"))
            }
            picker("Parent", \.parentID) {
                Text("None").tag(UUID?.none)
                ForEach(model.composition.layers.filter { model.composition.canParent(layer.id, to: $0.id) }) {
                    Text($0.name).tag(UUID?.some($0.id))
                }
            }
            picker("Label", \.label) {
                ForEach(LayerLabel.allCases) { Text($0.title).tag($0) }
            }
        }
        .font(.callout)
        .foregroundStyle(theme.text.color)
    }

    private func binding<Value>(_ path: WritableKeyPath<Layer, Value>, _ name: String) -> Binding<Value> {
        Binding { layer[keyPath: path] } set: { value in
            model.editLayer(layer.id, "Change \(name)") { $0[keyPath: path] = value }
        }
    }

    private func picker<Value: Hashable>(_ title: String, _ path: WritableKeyPath<Layer, Value>,
                                         @ViewBuilder options: () -> some View) -> some View {
        HStack {
            Text(title)
            Spacer()
            Picker(title, selection: binding(path, title), content: options).labelsHidden()
        }
    }
}
