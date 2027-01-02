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
               model.drawing == nil, model.trackingSession == nil, let box = SelectionBox(layer: layer, model: model, transform: transform) {
                draw(box, for: layer, &context)
                drawMasks(of: layer, &context)
            }
            if let session = model.trackingSession, let box = TrackerBox(session, model: model, transform: transform) {
                box.draw(in: &context, theme: theme)
            }
            if !model.isPlaying, let active = model.activePath,
               let handles = PathHandles(active, selected: model.selectedPathPoint, transform: transform) {
                draw(handles, &context)
            }
            if !model.isPlaying, !model.usesViewerTouches, let layer = model.selectedLayer,
               let path = MotionPath(layer: layer, geometry: model.geometry, transform: transform,
                                     selected: Set(model.selectedKeyframes.map(\.keyframeID))) {
                draw(path, &context)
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

        let anchor = model.geometry.value(layer.transform.anchorPoint, of: layer)
        if let point = PlaneProjection(model.geometry.screenMatrix(for: layer))
            .toComposition(SIMD2(anchor.x, anchor.y)).map(transform.toView) {
            context.stroke(Path(ellipseIn: CGRect(x: point.x - 5, y: point.y - 5, width: 10, height: 10)),
                           with: accent, lineWidth: 1.5)
        }
        guard !layer.isLocked, !model.isWorkingOnPath else { return }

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

    private func drawMasks(of layer: Layer, _ context: inout GraphicsContext) {
        for mask in layer.masks {
            let space = model.geometry.pathSpace(of: mask.id, on: layer)
            let outline = PathHandles.outline(model.geometry.value(mask.pathProperty, of: layer)) {
                space.toComposition($0).map(transform.toView)
            }
            context.stroke(outline, with: .color(theme.color(for: mask.label)), lineWidth: 1.5)
        }
    }

    private func draw(_ handles: PathHandles, _ context: inout GraphicsContext) {
        let color = GraphicsContext.Shading.color(theme.keyframe.color)
        context.stroke(handles.outline, with: color, lineWidth: 2)
        for tangent in handles.tangents {
            var stem = Path()
            stem.move(to: tangent.origin)
            stem.addLine(to: tangent.point)
            context.stroke(stem, with: color, lineWidth: 1.5)
            let point = tangent.point
            drawHandle(Path(ellipseIn: CGRect(x: point.x - 5, y: point.y - 5, width: 10, height: 10)), &context)
        }
        for (index, point) in handles.points.enumerated() {
            let square = Path(CGRect(x: point.x - 5, y: point.y - 5, width: 10, height: 10))
            context.fill(square, with: index == model.selectedPathPoint ? color : .color(theme.background.color))
            context.stroke(square, with: color, lineWidth: 1.5)
        }
    }

    private func draw(_ path: MotionPath, _ context: inout GraphicsContext) {
        let color = GraphicsContext.Shading.color(theme.keyframe.color)
        var line = Path()
        line.addLines(path.dots)
        context.stroke(line, with: .color(theme.keyframe.color.opacity(0.5)), lineWidth: 1)
        var dots = Path()
        for dot in path.dots { dots.addEllipse(in: CGRect(x: dot.x - 1.2, y: dot.y - 1.2, width: 2.4, height: 2.4)) }
        context.fill(dots, with: color)
        for tangent in path.tangents {
            var stem = Path()
            stem.move(to: tangent.origin)
            stem.addLine(to: tangent.point)
            context.stroke(stem, with: color, lineWidth: 1.5)
            let point = tangent.point
            drawHandle(Path(ellipseIn: CGRect(x: point.x - 5, y: point.y - 5, width: 10, height: 10)), &context)
        }
        for node in path.nodes {
            let square = Path(CGRect(x: node.point.x - 4.5, y: node.point.y - 4.5, width: 9, height: 9))
            context.fill(square, with: node.isSelected ? color : .color(theme.background.color))
            context.stroke(square, with: color, lineWidth: 1.5)
        }
    }

    private func drawHandle(_ path: Path, _ context: inout GraphicsContext) {
        context.fill(path, with: .color(theme.text.color))
        context.stroke(path, with: .color(theme.accent.color), lineWidth: 1.5)
    }
}
