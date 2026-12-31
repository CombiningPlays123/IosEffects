import SwiftUI

struct TimelinePanel: View {
    static let headerWidth = 132.0

    var model: EditorModel
    @Binding var showsInspector: Bool

    @Environment(\.theme) private var theme
    @State private var zoom = 1.0
    @State private var offset = 0.0
    @State private var expandedLayers: Set<UUID> = []

    var body: some View {
        GeometryReader { proxy in
            let scale = timelineScale(width: proxy.size.width - Self.headerWidth)
            VStack(spacing: 0) {
                KeyframeBar(model: model, fitGraph: { fitGraph(scale) })
                HStack(spacing: 0) {
                    zoomControls(scale)
                    TimeRuler(model: model, scale: scale)
                }
                .frame(height: TimeRuler.height)
                if model.composition.layers.isEmpty {
                    Text("Tap + to add your first layer")
                        .font(.subheadline)
                        .foregroundStyle(theme.secondaryText.color)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if model.showsGraph {
                    GraphEditorPanel(model: model, scale: scale, scroll: { offset = $0 })
                } else {
                    rows(scale)
                }
            }
            .overlay(alignment: .topLeading) { playhead(scale) }
            .simultaneousGesture(MagnifyGesture()
                .onChanged { gesture in
                    let start = zoomAtPinchStart ?? zoom
                    zoomAtPinchStart = start
                    apply(scale, factor: start * gesture.magnification / zoom,
                          around: gesture.startLocation.x - Self.headerWidth)
                }
                .onEnded { _ in zoomAtPinchStart = nil })
        }
        .background(theme.timeline.color)
        .clipped()
    }

    @State private var zoomAtPinchStart: Double?

    private func timelineScale(width: Double) -> TimelineScale {
        var scale = TimelineScale(duration: model.settings.duration, frameRate: model.settings.frameRate,
                                  width: max(width, 1), zoom: zoom)
        scale.scroll(to: offset)
        return scale
    }

    private func apply(_ scale: TimelineScale, factor: Double, around x: Double) {
        var changed = scale
        changed.zoom(by: factor, around: x)
        zoom = changed.zoom
        offset = changed.offset
    }

    /// Fills the width with the graphed property's keyframes.
    private func fitGraph(_ scale: TimelineScale) {
        guard let layer = model.selectedLayer, let property = model.graphProperty else { return }
        let times = property.keyframes(in: layer).map { $0.time + layer.startTime }
        guard let first = times.first, let last = times.last else { return }
        var fitted = scale
        fitted.show(first...last)
        zoom = fitted.zoom
        offset = fitted.offset
    }

    private func zoomControls(_ scale: TimelineScale) -> some View {
        HStack(spacing: 0) {
            Button("Zoom out", systemImage: "minus.magnifyingglass") {
                apply(scale, factor: 0.5, around: scale.x(at: model.time))
            }
            .disabled(zoom <= 1)
            .frame(maxWidth: .infinity)
            Button("Zoom in", systemImage: "plus.magnifyingglass") {
                apply(scale, factor: 2, around: scale.x(at: model.time))
            }
            .frame(maxWidth: .infinity)
        }
        .labelStyle(.iconOnly)
        .font(.footnote)
        .frame(width: Self.headerWidth, height: TimeRuler.height)
        .background(theme.panel.color)
    }

    private func rows(_ scale: TimelineScale) -> some View {
        ScrollView(.vertical) {
            LazyVStack(spacing: 1) {
                ForEach(model.composition.layers) { layer in
                    LayerRow(model: model, layer: layer, scale: scale,
                             isExpanded: expandedLayers.contains(layer.id),
                             toggleExpanded: { expandedLayers.formSymmetricDifference([layer.id]) },
                             showInspector: { showsInspector = true },
                             scroll: { offset = $0 })
                    if expandedLayers.contains(layer.id) {
                        ForEach(layer.timelineProperties) { property in
                            PropertyRow(model: model, layer: layer, property: property, scale: scale,
                                        scroll: { offset = $0 })
                        }
                    }
                }
            }
            .padding(.bottom, 24)
        }
    }

    @ViewBuilder
    private func playhead(_ scale: TimelineScale) -> some View {
        let x = scale.x(at: model.time)
        if x >= 0 {
            VStack(spacing: 0) {
                Image(systemName: "arrowtriangle.down.fill").font(.system(size: 9)).frame(height: 8)
                Rectangle().frame(width: 1)
            }
            .foregroundStyle(theme.playhead.color)
            .frame(width: 12)
            .padding(.top, KeyframeBar.height + TimeRuler.height - 10)
            .offset(x: Self.headerWidth + x - 6)
            .allowsHitTesting(false)
        }
    }
}
