import SwiftUI

/// Keyframe actions, always one tap away above the timeline.
struct KeyframeBar: View {
    static let height = 40.0

    @Bindable var model: EditorModel
    /// Zooms the timeline to the graphed keyframes.
    var fitGraph: () -> Void

    @Environment(\.theme) private var theme

    private var hasSelection: Bool { !model.selectedKeyframes.isEmpty }

    var body: some View {
        HStack(spacing: 0) {
            toggle("Graph Editor", "point.topleft.down.to.point.bottomright.curvepath", $model.showsGraph)
            Divider().frame(height: 20)
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    if model.showsGraph { graphControls }
                    keyframeControls
                }
            }
            .scrollIndicators(.hidden)
        }
        .frame(height: Self.height)
        .background(theme.panel.color)
        .overlay(alignment: .bottom) { theme.border.color.frame(height: 1) }
    }

    @ViewBuilder
    private var graphControls: some View {
        Picker("Graph", selection: $model.graphMode) {
            ForEach(GraphMode.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        .frame(width: 124)
        .padding(.horizontal, 8)
        toggle("Snap", "dot.squareshape.split.2x2", $model.snapsInGraph)
        button("Fit graph to view", "arrow.left.and.right.square", action: fitGraph)
            .disabled(model.graphProperty == nil)
        Divider().frame(height: 20)
    }

    @ViewBuilder
    private var keyframeControls: some View {
        toggle("Select multiple keyframes", "checklist", $model.isMultiSelecting)
        Menu {
            Button("Easy Ease") { model.applyEasyEase() }
            Button("Easy Ease In") { model.applyEasyEase(outgoing: false) }
            Button("Easy Ease Out") { model.applyEasyEase(incoming: false) }
        } label: {
            icon("Easing", "point.bottomleft.forward.to.point.topright.scurvepath")
        }
        .disabled(!hasSelection)
        Menu {
            ForEach(KeyframeStyle.allCases) { style in
                Button(style.title) { model.applyStyle(style) }
            }
            if model.selectedKeyframes.contains(where: { ["position", "anchorPoint"].contains($0.propertyID) }) {
                Section("Motion Path") {
                    Button("Curved") { model.setPathCurved(true) }
                    Button("Straight") { model.setPathCurved(false) }
                }
            }
        } label: {
            icon("Interpolation", "diamond.lefthalf.filled")
        }
        .disabled(!hasSelection)
        button("Copy keyframes", "doc.on.doc", action: model.copySelectedKeyframes).disabled(!hasSelection)
        button("Paste keyframes", "doc.on.clipboard", action: model.pasteKeyframes).disabled(!model.canPasteKeyframes)
        button("Delete keyframes", "trash", action: model.deleteSelectedKeyframes).disabled(!hasSelection)
    }

    private func toggle(_ title: String, _ symbol: String, _ isOn: Binding<Bool>) -> some View {
        Button { isOn.wrappedValue.toggle() } label: { icon(title, symbol, isOn: isOn.wrappedValue) }
            .buttonStyle(BarButtonStyle())
            .accessibilityAddTraits(isOn.wrappedValue ? .isSelected : [])
    }

    private func button(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { icon(title, symbol) }.buttonStyle(BarButtonStyle())
    }

    private func icon(_ title: String, _ symbol: String, isOn: Bool = false) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 15))
            .foregroundStyle(isOn ? theme.accent.color : theme.text.color)
            .frame(width: 42, height: Self.height)
            .contentShape(Rectangle())
            .accessibilityLabel(title)
    }
}

/// The plain style ignores `disabled` when the label sets its own color.
private struct BarButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(isEnabled ? configuration.isPressed ? 0.6 : 1 : 0.35)
    }
}
