import SwiftUI

/// Portrait layout: viewer on top, transport in the middle, timeline below.
struct WorkspaceView: View {
    @Bindable var model: EditorModel

    @Environment(\.theme) private var theme
    @Environment(\.scenePhase) private var scenePhase
    /// The viewer's share of the space above and below the transport bar.
    @State private var split = 0.55
    @State private var splitAtDragStart = 0.55
    @State private var showsInspector = false

    var body: some View {
        GeometryReader { proxy in
            let available = max(proxy.size.height - TransportBar.height - SplitHandle.height, 1)
            VStack(spacing: 0) {
                ViewerPanel(model: model)
                    .frame(height: available * split)
                TransportBar(model: model)
                SplitHandle { pan in
                    if pan.phase == .began { splitAtDragStart = split }
                    split = (splitAtDragStart + pan.translation.height / available).clamped(to: 0.2...0.8)
                }
                TimelinePanel(model: model, showsInspector: $showsInspector)
                    .frame(maxHeight: .infinity)
            }
        }
        .navigationTitle(model.compositionPath.count > 1 ? model.composition.name : model.project.name)
        .toolbar { toolbar }
        .sheet(isPresented: $showsInspector) {
            InspectorView(model: model)
                .presentationDetents([.fraction(0.38), .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .fraction(0.38)))
                .presentationBackground(theme.panel.color)
                .presentationDragIndicator(.visible)
        }
        .alert("Couldn’t Save", isPresented: Binding { model.saveError != nil } set: { _ in model.dismissSaveError() }) {
            Button("OK") {}
        } message: {
            Text(model.saveError ?? "")
        }
        .onChange(of: model.selectedLayerID) { _, id in if id == nil { showsInspector = false } }
        .onChange(of: scenePhase) { _, phase in
            guard phase != .active else { return }
            model.stop()
            model.saveNow()
            if phase == .background { model.cache.removeAll() }
        }
        .onDisappear {
            model.stop()
            model.saveNow()
        }
        #if DEBUG
        .onAppear {
            guard DemoProject.screen != nil else { return }
            model.seek(to: 2)
            model.selectedLayerID = model.composition.layers.first?.id
            showsInspector = DemoProject.opensInspector
        }
        #endif
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button("Undo", systemImage: "arrow.uturn.backward", action: model.undo)
                .disabled(model.history.undoStack.isEmpty)
            Button("Redo", systemImage: "arrow.uturn.forward", action: model.redo)
                .disabled(model.history.redoStack.isEmpty)
            Menu("View Options", systemImage: "eye") {
                Picker("Resolution", selection: $model.quality) {
                    ForEach(EditorModel.Quality.allCases) { Text($0.title).tag($0) }
                }
                Toggle("Safe Areas", isOn: $model.showsGuides)
                Toggle("Transparency Grid", isOn: $model.showsTransparency)
            }
            AddLayerMenu(model: model)
        }
    }
}

/// Drag to share space between the viewer and the timeline.
private struct SplitHandle: View {
    static let height = 16.0

    var onPan: (PanGesture) -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        Capsule()
            .fill(theme.border.color)
            .frame(width: 40, height: 4)
            .frame(maxWidth: .infinity)
            .frame(height: Self.height)
            .background(theme.panel.color)
            // The handle moves under the finger, so it must be measured against something that stays put.
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { drag in
                    onPan(PanGesture(phase: isDragging ? .changed : .began, start: drag.startLocation,
                                     translation: drag.translation))
                    isDragging = true
                }
                .onEnded { _ in isDragging = false })
            .accessibilityLabel("Resize timeline")
    }

    @State private var isDragging = false
}
