import SwiftUI

enum InspectorTab: Hashable {
    case layer, text, shape, motion, masks, effects

    static func tabs(for layer: Layer) -> [InspectorTab] {
        [.layer] + (layer.isText ? [.text] : []) + (layer.isShape ? [.shape] : [])
            + (layer.footage?.kind == .video ? [.motion] : [])
            + (layer.content.supportsEffects ? [.masks, .effects] : [])
    }

    func title(for layer: Layer) -> String {
        switch self {
        case .layer: "Layer"
        case .text: "Text"
        case .shape: "Shape"
        case .motion: "Motion"
        case .masks: layer.masks.isEmpty ? "Masks" : "Masks (\(layer.masks.count))"
        case .effects: layer.effects.isEmpty ? "Effects" : "Effects (\(layer.effects.count))"
        }
    }
}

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

                    let tabs = InspectorTab.tabs(for: layer)
                    let tab = tabs.contains(model.inspectorTab) ? model.inspectorTab : .layer
                    if tabs.count > 1 {
                        Picker("Show", selection: Binding { tab } set: { model.inspectorTab = $0 }) {
                            ForEach(tabs, id: \.self) { Text($0.title(for: layer)).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                    switch tab {
                    case .effects:
                        EffectStack(model: model, layer: layer)
                    case .shape:
                        ShapeList(model: model, layer: layer)
                    case .motion:
                        MotionPanel(model: model, layer: layer)
                    case .masks:
                        MaskList(model: model, layer: layer)
                    case .text:
                        ContentEditor(model: model, layer: layer)
                        section("Animation") { TextAnimationEditor(model: model, layer: layer) }
                    case .layer:
                        section("Transform") {
                            ForEach(layer.properties) { PropertyEditor(model: model, layer: layer, property: $0) }
                        }
                        if !layer.isText, !layer.isShape { ContentEditor(model: model, layer: layer) }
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
        #if DEBUG
        .defaultScrollAnchor(DemoProject.screen == "text-animators" ? .bottom : .top)
        #endif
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
