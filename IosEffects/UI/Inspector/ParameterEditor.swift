import SwiftUI

/// The right control for one parameter.
struct ParameterEditor: View {
    var model: EditorModel
    var layer: Layer
    var owner: any ParameterOwner
    var parameter: EffectParameter

    @Environment(\.theme) private var theme

    private var key: EffectParameterKey { EffectParameterKey(ownerID: owner.id, parameterID: parameter.id) }

    var body: some View {
        if let property = layer.property(for: parameter, of: owner) {
            PropertyEditor(model: model, layer: layer, property: property)
        } else {
            control
                .font(.callout)
                .foregroundStyle(theme.text.color)
                .padding(.leading, 34)
                .frame(minHeight: 34)
        }
    }

    @ViewBuilder
    private var control: some View {
        switch parameter.kind {
        case .toggle:
            Toggle(parameter.title, isOn: Binding { owner.isOn(parameter.id) } set: { set(.toggle($0)) })
        case .choice(_, let options):
            picker(Binding { owner.choice(parameter.id) } set: { set(.choice($0)) }) {
                ForEach(Array(options.enumerated()), id: \.offset) { Text($0.element).tag($0.offset) }
            }
        case .layer:
            picker(Binding {
                if case .layer(let id) = owner.value(parameter.id) { id } else { nil }
            } set: { set(.layer($0)) }) {
                Text("None").tag(UUID?.none)
                ForEach(model.composition.layers.filter { $0.id != layer.id && $0.content.isDrawable }) {
                    Text($0.name).tag(UUID?.some($0.id))
                }
            }
        case .number, .point, .vector, .color, .curve, .path:
            EmptyView()
        }
    }

    private func set(_ value: EffectValue) { model.setEffectValue(value, for: key, on: layer.id) }

    private func picker<Value: Hashable>(_ selection: Binding<Value>,
                                         @ViewBuilder options: () -> some View) -> some View {
        HStack {
            Text(parameter.title)
            Spacer()
            Picker(parameter.title, selection: selection, content: options).labelsHidden()
        }
    }
}
