import SwiftUI

struct LayerRow: View {
    static let height = 38.0

    var model: EditorModel
    var layer: Layer
    var scale: TimelineScale
    var isExpanded: Bool
    var toggleExpanded: () -> Void
    var showInspector: () -> Void
    var scroll: (Double) -> Void

    private enum BarDrag {
        case trimIn, trimOut, slide, scroll
    }

    @Environment(\.theme) private var theme
    @State private var drag: BarDrag?
    @State private var layerAtStart: Layer?
    @State private var offsetAtStart = 0.0

    private var isSelected: Bool { model.selectedLayerID == layer.id }

    var body: some View {
        HStack(spacing: 0) {
            header.frame(width: TimelinePanel.headerWidth)
            bar.clipped()
        }
        .frame(height: Self.height)
        .background(isSelected ? theme.raisedPanel.color : theme.panel.color)
    }

    private var header: some View {
        HStack(spacing: 4) {
            Button(action: toggleExpanded) {
                Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(theme.secondaryText.color)
                    .frame(width: 22, height: Self.height)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(isExpanded ? "Hide properties" : "Show properties")
            HStack(spacing: 5) {
                Image(systemName: layer.content.symbolName)
                    .font(.system(size: 10))
                    .foregroundStyle(theme.color(for: layer.label))
                    .frame(width: 14)
                Text(layer.name)
                    .font(.caption)
                    .foregroundStyle(theme.text.color)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if layer.isLocked { badge("lock.fill") }
                if layer.isSolo { badge("s.circle.fill") }
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture {
                if isSelected { showInspector() } else { model.selectedLayerID = layer.id }
            }
            .contextMenu { LayerMenu(model: model, layer: layer) }
            .accessibilityAddTraits(.isButton)
            Button { model.editLayer(layer.id, "Toggle Visibility") { $0.isVisible.toggle() } } label: {
                Image(systemName: layer.isVisible ? "eye" : "eye.slash")
                    .font(.system(size: 11))
                    .foregroundStyle(layer.isVisible ? theme.text.color : theme.secondaryText.color)
                    .frame(width: 28, height: Self.height)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(layer.isVisible ? "Hide layer" : "Show layer")
        }
        .buttonStyle(.plain)
    }

    private func badge(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 9)).foregroundStyle(theme.secondaryText.color)
    }

    private var bar: some View {
        let start = scale.x(at: layer.inPoint)
        let end = scale.x(at: layer.outPoint)
        return ZStack(alignment: .topLeading) {
            theme.timeline.color
            RoundedRectangle(cornerRadius: 4)
                .fill(theme.color(for: layer.label).opacity(layer.isVisible ? 1 : 0.4))
                .overlay {
                    HStack {
                        grip
                        Spacer(minLength: 0)
                        grip
                    }
                    .padding(.horizontal, 3)
                }
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 4).strokeBorder(theme.text.color, lineWidth: 1.5)
                    }
                }
                .frame(width: max(end - start, 2), height: Self.height - 10)
                .offset(x: start, y: 5)
            TouchSurface(isHorizontalOnly: true,
                         onTap: { _ in model.selectedLayerID = layer.id },
                         onPan: { pan($0, start: start, end: end) })
        }
    }

    private var grip: some View {
        Capsule().fill(theme.text.color.opacity(0.6)).frame(width: 2, height: 14)
    }

    private func pan(_ gesture: PanGesture, start: Double, end: Double) {
        if gesture.phase == .began {
            layerAtStart = layer
            offsetAtStart = scale.offset
            drag = dragKind(at: gesture.start.x, start: start, end: end)
            if drag != .scroll {
                model.stop()
                model.selectedLayerID = layer.id
            }
        }
        guard let drag, let original = layerAtStart else { return }
        let delta = model.snap(scale.duration(of: gesture.translation.width))
        let frame = model.frameDuration
        switch drag {
        case .scroll:
            var moved = scale
            moved.scroll(to: offsetAtStart - gesture.translation.width)
            scroll(moved.offset)
        case .trimIn:
            model.editLayer(layer.id, "Trim Layer", mergeKey: "trim") {
                $0.inPoint = min(original.inPoint + delta, original.outPoint - frame)
            }
        case .trimOut:
            model.editLayer(layer.id, "Trim Layer", mergeKey: "trim") {
                $0.outPoint = max(original.outPoint + delta, original.inPoint + frame)
            }
        case .slide:
            model.edit("Move Layer in Time", mergeKey: "slide") {
                $0.slideLayer(layer.id, by: original.inPoint + delta - layer.inPoint)
            }
        }
        if gesture.phase == .ended {
            self.drag = nil
            layerAtStart = nil
            model.endGesture()
        }
    }

    private func dragKind(at x: Double, start: Double, end: Double) -> BarDrag {
        guard !layer.isLocked, x > start - 14, x < end + 14 else { return .scroll }
        let grab = min(16, (end - start) / 3)
        if x < start + grab { return .trimIn }
        if x > end - grab { return .trimOut }
        return .slide
    }
}
