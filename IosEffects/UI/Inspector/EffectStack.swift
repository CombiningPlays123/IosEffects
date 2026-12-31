import SwiftUI

/// The selected layer's effects, applied from top to bottom.
struct EffectStack: View {
    var model: EditorModel
    var layer: Layer

    @Environment(\.theme) private var theme
    @State private var collapsed: Set<UUID> = []
    @State private var showsBrowser = false
    @State private var isNamingPreset = false
    @State private var presetName = ""
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(layer.effects) { effect in
                EffectCard(model: model, layer: layer, effect: effect, isCollapsed: collapsed.contains(effect.id)) {
                    if collapsed.remove(effect.id) == nil { collapsed.insert(effect.id) }
                }
                .dropDestination(for: String.self) { items, _ in
                    guard let id = items.first.flatMap(UUID.init(uuidString:)), id != effect.id else { return false }
                    model.moveEffect(id, onto: effect.id, layerID: layer.id)
                    return true
                }
            }
            Button { showsBrowser = true } label: {
                Label("Add Effect", systemImage: "plus")
                    .font(.callout.weight(.medium))
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .background(theme.raisedPanel.color, in: RoundedRectangle(cornerRadius: theme.cornerRadius))
            }
            .buttonStyle(.plain)
            .foregroundStyle(theme.accent.color)
            if !layer.effects.isEmpty {
                Button("Save as Preset", systemImage: "square.and.arrow.down") {
                    presetName = ""
                    isNamingPreset = true
                }
                .font(.footnote)
                .frame(maxWidth: .infinity, minHeight: 34)
            }
        }
        #if DEBUG
        .onAppear { if DemoProject.screen == "browser" { showsBrowser = true } }
        #endif
        .alert("Save Preset", isPresented: $isNamingPreset) {
            TextField("Name", text: $presetName)
            Button("Save") {
                do {
                    try model.savePreset(named: presetName, from: layer.id, in: .shared)
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Couldn’t Save Preset", isPresented: Binding { errorMessage != nil } set: { _ in errorMessage = nil }) {
            Button("OK") {}
        } message: {
            Text(errorMessage ?? "")
        }
        .sheet(isPresented: $showsBrowser) {
            EffectsBrowser(onPick: { model.addEffect($0, to: layer.id) },
                           onPickPreset: { model.applyPreset($0, to: layer.id) })
        }
    }
}

private struct EffectCard: View {
    var model: EditorModel
    var layer: Layer
    var effect: EffectInstance
    var isCollapsed: Bool
    var toggleCollapsed: () -> Void

    @Environment(\.theme) private var theme

    private var title: String { effect.definition?.title ?? "Unknown Effect" }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            if !isCollapsed, let definition = effect.definition {
                if let note = definition.note {
                    Text(note).font(.caption).foregroundStyle(theme.secondaryText.color).padding(.leading, 34)
                }
                let curves = definition.parameters.filter { if case .curve = $0.kind { true } else { false } }
                if !curves.isEmpty { CurveEditor(model: model, layer: layer, effect: effect, parameters: curves) }
                ForEach(definition.parameters) {
                    EffectParameterEditor(model: model, layer: layer, effect: effect, parameter: $0)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(theme.background.color, in: RoundedRectangle(cornerRadius: theme.cornerRadius))
        .opacity(effect.isEnabled ? 1 : 0.6)
    }

    private var header: some View {
        HStack(spacing: 4) {
            Button {
                model.editLayer(layer.id, "Toggle \(title)") {
                    guard let index = $0.effects.firstIndex(where: { $0.id == effect.id }) else { return }
                    $0.effects[index].isEnabled.toggle()
                }
            } label: {
                Text("fx")
                    .font(.system(.footnote, design: .serif).italic().bold())
                    .foregroundStyle(effect.isEnabled ? theme.accent.color : theme.secondaryText.color)
                    .frame(width: 30, height: 36)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Use \(title)")
            .accessibilityAddTraits(effect.isEnabled ? .isSelected : [])
            Button(action: toggleCollapsed) {
                HStack {
                    Text(title).font(.callout.weight(.semibold)).foregroundStyle(theme.text.color)
                    Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 36)
                .contentShape(Rectangle())
            }
            Menu {
                Button("Move Up", systemImage: "arrow.up") { move(-1) }.disabled(layer.effects.first?.id == effect.id)
                Button("Move Down", systemImage: "arrow.down") { move(1) }.disabled(layer.effects.last?.id == effect.id)
                Button("Duplicate", systemImage: "plus.square.on.square") {
                    model.duplicateEffect(effect.id, on: layer.id)
                }
                Button("Reset", systemImage: "arrow.counterclockwise") { model.resetEffect(effect.id, on: layer.id) }
                Button("Remove", systemImage: "trash", role: .destructive) {
                    model.removeEffect(effect.id, from: layer.id)
                }
            } label: {
                Image(systemName: "ellipsis").frame(width: 34, height: 36).contentShape(Rectangle())
            }
            .accessibilityLabel("\(title) options")
            Image(systemName: "line.3.horizontal")
                .frame(width: 34, height: 36)
                .contentShape(Rectangle())
                .draggable(effect.id.uuidString) { Text(title).padding(8) }
                .accessibilityHidden(true)
        }
        .buttonStyle(.plain)
        .foregroundStyle(theme.secondaryText.color)
    }

    private func move(_ offset: Int) {
        guard let index = layer.effects.firstIndex(where: { $0.id == effect.id }),
              layer.effects.indices.contains(index + offset) else { return }
        model.moveEffect(effect.id, onto: layer.effects[index + offset].id, layerID: layer.id)
    }
}

/// The right control for one parameter.
private struct EffectParameterEditor: View {
    var model: EditorModel
    var layer: Layer
    var effect: EffectInstance
    var parameter: EffectParameter

    @Environment(\.theme) private var theme

    private var key: EffectParameterKey { EffectParameterKey(effectID: effect.id, parameterID: parameter.id) }

    var body: some View {
        if let property = layer.property(for: parameter, of: effect) {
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
            Toggle(parameter.title, isOn: Binding {
                if case .toggle(let isOn) = effect.value(parameter.id) { isOn } else { false }
            } set: { set(.toggle($0)) })
        case .choice(_, let options):
            picker(Binding {
                if case .choice(let index) = effect.value(parameter.id) { index } else { 0 }
            } set: { set(.choice($0)) }) {
                ForEach(Array(options.enumerated()), id: \.offset) { Text($0.element).tag($0.offset) }
            }
        case .layer:
            picker(Binding {
                if case .layer(let id) = effect.value(parameter.id) { id } else { nil }
            } set: { set(.layer($0)) }) {
                Text("None").tag(UUID?.none)
                ForEach(model.composition.layers.filter { $0.id != layer.id && $0.content.isDrawable }) {
                    Text($0.name).tag(UUID?.some($0.id))
                }
            }
        case .number, .point, .color, .curve:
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
