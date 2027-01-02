import SwiftUI

/// A text layer's animators and the settings they share.
struct TextAnimationEditor: View {
    var model: EditorModel
    var layer: Layer

    @Environment(\.theme) private var theme
    @State private var collapsed: Set<UUID> = []
    @State private var showsPresets = false

    private var animation: TextAnimation { layer.textAnimation }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(animation.animators) { animator in
                AnimatorCard(model: model, layer: layer, animator: animator,
                             isCollapsed: collapsed.contains(animator.id)) {
                    if collapsed.remove(animator.id) == nil { collapsed.insert(animator.id) }
                }
            }
            Button { showsPresets = true } label: { wideLabel("Choose Preset", "sparkles") }
                .buttonStyle(.plain)
            Menu {
                ForEach(TextAnimator.properties) { property in
                    Button(property.title) { model.addAnimator(property, to: layer.id) }
                }
            } label: {
                wideLabel("Add Animator", "plus")
            }
            if !animation.animators.isEmpty { settings }
        }
        .font(.callout)
        .foregroundStyle(theme.text.color)
        .sheet(isPresented: $showsPresets) {
            TextPresetPicker { model.applyTextPreset($0, to: layer.id) }
        }
        #if DEBUG
        .onAppear { if DemoProject.screen == "text-presets" { showsPresets = true } }
        #endif
    }

    private func wideLabel(_ title: String, _ symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.callout.weight(.medium))
            .foregroundStyle(theme.accent.color)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(theme.raisedPanel.color, in: RoundedRectangle(cornerRadius: theme.cornerRadius))
    }

    @ViewBuilder
    private var settings: some View {
        Toggle("Per-character 3D", isOn: Binding { layer.isPerCharacter3D } set: { isOn in
            model.editLayer(layer.id, "Per-Character 3D") { $0.setPerCharacter3D(isOn) }
        })
        HStack {
            Text("Turn and scale by")
            Spacer()
            Picker("Turn and scale by", selection: Binding { animation.pivot } set: { pivot in
                model.editLayer(layer.id, "Change Pivot") { $0.textAnimation.pivot = pivot }
            }) {
                ForEach(TextAnimation.Pivot.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .labelsHidden()
        }
        HStack {
            Text("Pivot height")
            Spacer()
            ScrubbableNumber(title: "Pivot height", value: animation.pivotHeight, unit: "%", step: 0.5,
                             onChange: { height in
                                 model.editLayer(layer.id, "Change Pivot", mergeKey: "pivotHeight") {
                                     $0.textAnimation.pivotHeight = height.clamped(to: -500...500)
                                 }
                             },
                             onEnd: model.endGesture)
        }
    }
}

private struct AnimatorCard: View {
    var model: EditorModel
    var layer: Layer
    var animator: TextAnimator
    var isCollapsed: Bool
    var toggleCollapsed: () -> Void

    @Environment(\.theme) private var theme
    @State private var isRenaming = false
    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            if !isCollapsed {
                ForEach(animator.parameters) {
                    ParameterEditor(model: model, layer: layer, owner: animator, parameter: $0)
                }
                ForEach(animator.selectors) { selector in
                    SelectorCard(model: model, layer: layer, selector: selector) {
                        edit("Remove Selector") { $0.selectors.removeAll { $0.id == selector.id } }
                    }
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(theme.background.color, in: RoundedRectangle(cornerRadius: theme.cornerRadius))
        .opacity(animator.isEnabled ? 1 : 0.6)
        .alert("Rename Animator", isPresented: $isRenaming) {
            TextField("Name", text: $name)
            Button("Rename") {
                let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { edit("Rename Animator") { $0.name = name } }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func edit(_ title: String, _ change: (inout TextAnimator) -> Void) {
        model.editAnimator(animator.id, on: layer.id, title, change)
    }

    private var header: some View {
        HStack(spacing: 4) {
            Button { edit("Toggle \(animator.name)") { $0.isEnabled.toggle() } } label: {
                Image(systemName: animator.isEnabled ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(animator.isEnabled ? theme.accent.color : theme.secondaryText.color)
                    .frame(width: 30, height: 36)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Use \(animator.name)")
            .accessibilityAddTraits(animator.isEnabled ? .isSelected : [])
            Button(action: toggleCollapsed) {
                HStack {
                    Text(animator.name).font(.callout.weight(.semibold)).foregroundStyle(theme.text.color)
                    Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 36)
                .contentShape(Rectangle())
            }
            menu
        }
        .buttonStyle(.plain)
        .foregroundStyle(theme.secondaryText.color)
    }

    private var menu: some View {
        Menu {
            Menu("Add Property", systemImage: "slider.horizontal.3") {
                ForEach(TextAnimator.properties.filter { animator.values[$0.id] == nil }) { property in
                    Button(property.title) {
                        model.editLayer(layer.id, "Add \(property.title)") {
                            $0.textAnimation.updateAnimator(animator.id) { $0.addProperty(property.id) }
                            if TextAnimator.depthProperties.contains(property.id) { $0.setPerCharacter3D(true) }
                        }
                    }
                }
            }
            Menu("Remove Property", systemImage: "minus.circle") {
                ForEach(animator.parameters) { property in
                    Button(property.title) { edit("Remove \(property.title)") { $0.values[property.id] = nil } }
                }
            }
            Button("Add Range Selector", systemImage: "arrow.left.and.right") {
                edit("Add Range Selector") { $0.selectors.append(TextSelector(kind: .range)) }
            }
            Button("Add Wiggle Selector", systemImage: "waveform.path") {
                edit("Add Wiggle Selector") { $0.selectors.append(TextSelector(kind: .wiggly)) }
            }
            Divider()
            Button("Rename", systemImage: "pencil") {
                name = animator.name
                isRenaming = true
            }
            Button("Move Up", systemImage: "arrow.up") { model.moveAnimator(animator.id, by: -1, on: layer.id) }
                .disabled(layer.textAnimation.animators.first?.id == animator.id)
            Button("Move Down", systemImage: "arrow.down") { model.moveAnimator(animator.id, by: 1, on: layer.id) }
                .disabled(layer.textAnimation.animators.last?.id == animator.id)
            Button("Duplicate", systemImage: "plus.square.on.square") {
                model.duplicateAnimator(animator.id, on: layer.id)
            }
            Button("Remove", systemImage: "trash", role: .destructive) {
                model.removeAnimator(animator.id, from: layer.id)
            }
        } label: {
            Image(systemName: "ellipsis").frame(width: 34, height: 36).contentShape(Rectangle())
        }
        .accessibilityLabel("\(animator.name) options")
    }
}

/// A selector's everyday settings, with the rest one tap away.
private struct SelectorCard: View {
    var model: EditorModel
    var layer: Layer
    var selector: TextSelector
    var remove: () -> Void

    @Environment(\.theme) private var theme
    @State private var showsAdvanced = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label("\(selector.kind.title) Selector",
                      systemImage: selector.kind == .range ? "arrow.left.and.right" : "waveform.path")
                    .font(.footnote.weight(.semibold))
                Spacer()
                Button(action: remove) {
                    Image(systemName: "xmark").font(.caption).frame(width: 34, height: 30).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove selector")
            }
            .foregroundStyle(theme.secondaryText.color)
            editors(advanced: false)
            Button(showsAdvanced ? "Fewer Settings" : "More Settings") { showsAdvanced.toggle() }
                .font(.footnote)
                .frame(minHeight: 30)
            if showsAdvanced { editors(advanced: true) }
        }
        .padding(8)
        .background(theme.panel.color, in: RoundedRectangle(cornerRadius: 6))
    }

    private func editors(advanced: Bool) -> some View {
        ForEach(selector.parameters.filter { TextSelector.advanced.contains($0.id) == advanced }) {
            ParameterEditor(model: model, layer: layer, owner: selector, parameter: $0)
        }
    }
}
