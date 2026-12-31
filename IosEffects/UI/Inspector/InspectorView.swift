import SwiftUI

struct InspectorView: View {
    var model: EditorModel

    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView {
            if let layer = model.selectedLayer {
                VStack(alignment: .leading, spacing: 18) {
                    TextField("Layer name", text: Binding { layer.name } set: { name in
                        model.editLayer(layer.id, "Rename Layer", mergeKey: "rename") { $0.name = name }
                    })
                    .font(.headline)
                    .foregroundStyle(theme.text.color)
                    .onSubmit(model.endGesture)

                    if layer.content.supportsEffects {
                        Picker("Show", selection: Binding { model.showsEffects } set: { model.showsEffects = $0 }) {
                            Text("Layer").tag(false)
                            Text(layer.effects.isEmpty ? "Effects" : "Effects (\(layer.effects.count))").tag(true)
                        }
                        .pickerStyle(.segmented)
                    }
                    if model.showsEffects && layer.content.supportsEffects {
                        EffectStack(model: model, layer: layer)
                    } else {
                        section("Transform") {
                            ForEach(layer.properties) { PropertyEditor(model: model, layer: layer, property: $0) }
                        }
                        ContentEditor(model: model, layer: layer)
                        section("Layer") { LayerOptions(model: model, layer: layer) }
                    }
                }
                .padding(16)
                .padding(.top, 8)
                .disabled(layer.isLocked)
                // Editing state must not carry over when another layer is selected.
                .id(layer.id)
            }
        }
        .tint(theme.accent.color)
        .sheet(item: Binding { model.expressionTarget } set: { model.expressionTarget = $0 }) { target in
            ExpressionEditor(model: model, target: target)
        }
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(theme.secondaryText.color)
            content()
        }
    }
}
