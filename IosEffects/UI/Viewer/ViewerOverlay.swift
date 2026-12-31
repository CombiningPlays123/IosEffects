import SwiftUI

/// Frame border, safe areas, and the selected layer's outline and handles.
struct ViewerOverlay: View {
    var model: EditorModel
    var transform: ViewerTransform

    @Environment(\.theme) private var theme

    var body: some View {
        Canvas { context, _ in
            let frame = transform.frame
            context.stroke(Path(frame), with: .color(theme.border.color), lineWidth: 1)
            if model.showsGuides { drawSafeAreas(in: frame, &context) }
            if !model.isPlaying, let layer = model.selectedLayer, layer.isActive(at: model.time),
               let box = SelectionBox(layer: layer, model: model, transform: transform) {
                draw(box, for: layer, &context)
            }
        }
    }

    private func drawSafeAreas(in frame: CGRect, _ context: inout GraphicsContext) {
        let style = StrokeStyle(lineWidth: 1, dash: [4, 3])
        for inset in [0.05, 0.1] {
            let box = frame.insetBy(dx: frame.width * inset, dy: frame.height * inset)
            context.stroke(Path(box), with: .color(theme.accent.color.opacity(0.7)), style: style)
        }
        var cross = Path()
        cross.move(to: CGPoint(x: frame.midX - 8, y: frame.midY))
        cross.addLine(to: CGPoint(x: frame.midX + 8, y: frame.midY))
        cross.move(to: CGPoint(x: frame.midX, y: frame.midY - 8))
        cross.addLine(to: CGPoint(x: frame.midX, y: frame.midY + 8))
        context.stroke(cross, with: .color(theme.accent.color.opacity(0.7)), lineWidth: 1)
    }

    private func draw(_ box: SelectionBox, for layer: Layer, _ context: inout GraphicsContext) {
        let accent = GraphicsContext.Shading.color(theme.accent.color)
        var outline = Path()
        outline.addLines(box.corners)
        outline.closeSubpath()
        context.stroke(outline, with: accent, lineWidth: 1.5)

        let anchor = layer.transform.anchorPoint.value(at: layer.layerTime(at: model.time))
        if let point = PlaneProjection(model.geometry.screenMatrix(for: layer))
            .toComposition(SIMD2(anchor.x, anchor.y)).map(transform.toView) {
            context.stroke(Path(ellipseIn: CGRect(x: point.x - 5, y: point.y - 5, width: 10, height: 10)),
                           with: accent, lineWidth: 1.5)
        }
        guard !layer.isLocked else { return }

        var stem = Path()
        stem.move(to: box.topCenter)
        stem.addLine(to: box.rotateHandle)
        context.stroke(stem, with: accent, lineWidth: 1.5)
        for point in box.handles.map(\.point) {
            drawHandle(Path(CGRect(x: point.x - 4.5, y: point.y - 4.5, width: 9, height: 9)), &context)
        }
        let knob = box.rotateHandle
        drawHandle(Path(ellipseIn: CGRect(x: knob.x - 6, y: knob.y - 6, width: 12, height: 12)), &context)
    }

    private func drawHandle(_ path: Path, _ context: inout GraphicsContext) {
        context.fill(path, with: .color(theme.text.color))
        context.stroke(path, with: .color(theme.accent.color), lineWidth: 1.5)
    }
}
