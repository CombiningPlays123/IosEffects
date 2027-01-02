import SwiftUI

struct GraphPlot: View {
    var model: EditorModel
    var layer: Layer
    var property: LayerProperty
    var scale: TimelineScale
    var scroll: (Double) -> Void

    private enum Drag {
        case handle(GraphContent.Handle)
        case point(GraphContent.Point)
        case scroll(offset: Double)
    }

    @Environment(\.theme) private var theme
    @State private var drag: Drag?
    @State private var compositionAtStart: Composition?
    /// Held still during a drag so the graph doesn't rescale under the finger.
    @State private var rangeAtStart: ClosedRange<Double>?

    var body: some View {
        GeometryReader { proxy in
            let content = self.content
            let axis = GraphAxis(range: rangeAtStart ?? content.valueRange, height: proxy.size.height)
            ZStack {
                Canvas { context, size in
                    drawGrid(axis, size, &context)
                    drawCurves(content, axis, &context)
                    drawHandles(content, axis, &context)
                    drawPoints(content, axis, &context)
                }
                TouchSurface(onTap: { tap($0, content, axis) }, onPan: { pan($0, content, axis) })
            }
        }
        .background(theme.timeline.color)
        .clipped()
        .accessibilityElement()
        .accessibilityLabel("\(property.title) \(mode.title) graph")
    }

    private var content: GraphContent {
        GraphContent(property.read(layer), componentCount: property.componentCount, mode: mode,
                     selected: Set(model.selectedKeyframes.filter { $0.property == target }.map(\.keyframeID)))
    }

    /// Outlines have a speed but no single value to plot.
    private var mode: GraphMode { property.isPath ? .speed : model.graphMode }

    private var target: PropertyReference { PropertyReference(layerID: layer.id, propertyID: property.id) }

    private func position(_ time: Double, _ value: Double, _ axis: GraphAxis) -> CGPoint {
        CGPoint(x: scale.x(at: time + layer.startTime), y: axis.y(of: value))
    }

    private func color(of component: Int) -> Color {
        let isSingle = property.componentCount == 1 || (mode == .speed && property.read(layer).isSpatial)
        return isSingle ? theme.accent.color : theme.color(for: [.red, .green, .blue][component % 3])
    }

    // MARK: Drawing

    private func drawGrid(_ axis: GraphAxis, _ size: CGSize, _ context: inout GraphicsContext) {
        for value in axis.gridValues {
            let y = axis.y(of: value)
            context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: value == 0 ? 1 : 0.5)),
                         with: .color(value == 0 ? theme.secondaryText.color : theme.border.color))
            context.draw(Text(value.formatted(.number.precision(.significantDigits(1...4))))
                .font(.system(size: 9).monospacedDigit())
                .foregroundStyle(theme.secondaryText.color), at: CGPoint(x: 4, y: y - 6), anchor: .leading)
        }
    }

    private func drawCurves(_ content: GraphContent, _ axis: GraphAxis, _ context: inout GraphicsContext) {
        for curve in content.curves {
            var path = Path()
            path.addLines(curve.points.map { position($0.time, $0.value, axis) })
            context.stroke(path, with: .color(color(of: curve.component)), lineWidth: 2)
        }
    }

    private func drawHandles(_ content: GraphContent, _ axis: GraphAxis, _ context: inout GraphicsContext) {
        for handle in content.handles {
            let end = position(handle.time, handle.value, axis)
            var stem = Path()
            stem.move(to: position(handle.origin.time, handle.origin.value, axis))
            stem.addLine(to: end)
            context.stroke(stem, with: .color(theme.keyframe.color), lineWidth: 1.5)
            context.fill(Path(ellipseIn: CGRect(x: end.x - 5, y: end.y - 5, width: 10, height: 10)),
                         with: .color(theme.keyframe.color))
        }
    }

    private func drawPoints(_ content: GraphContent, _ axis: GraphAxis, _ context: inout GraphicsContext) {
        for point in content.points {
            let center = position(point.time, point.value, axis)
            let square = Path(CGRect(x: center.x - 4.5, y: center.y - 4.5, width: 9, height: 9))
            let isSelected = model.selectedKeyframes.contains(reference(to: point.id))
            context.fill(square, with: .color(isSelected ? theme.keyframe.color : theme.timeline.color))
            context.stroke(square, with: .color(isSelected ? theme.text.color : color(of: point.component)),
                           lineWidth: 1.5)
        }
    }

    // MARK: Touch

    private func reference(to id: UUID) -> KeyframeReference {
        KeyframeReference(layerID: layer.id, propertyID: property.id, keyframeID: id)
    }

    private func nearest<Item>(_ items: [Item], to touch: CGPoint,
                               _ position: (Item) -> CGPoint) -> Item? {
        items.map { ($0, hypot(position($0).x - touch.x, position($0).y - touch.y)) }
            .filter { $0.1 < 24 }
            .min { $0.1 < $1.1 }?.0
    }

    private func tap(_ touch: CGPoint, _ content: GraphContent, _ axis: GraphAxis) {
        if let point = nearest(content.points, to: touch, { position($0.time, $0.value, axis) }) {
            model.select(reference(to: point.id))
        } else if !model.isMultiSelecting {
            model.selectedKeyframes = []
        }
    }

    private func pan(_ gesture: PanGesture, _ content: GraphContent, _ axis: GraphAxis) {
        if gesture.phase == .began { begin(gesture, content, axis) }
        guard let drag, let original = compositionAtStart else { return }

        switch drag {
        case .scroll(let offset):
            var moved = scale
            moved.scroll(to: offset - gesture.translation.width)
            scroll(moved.offset)
        case .handle(let handle):
            move(handle, by: gesture.translation, from: original, axis)
        case .point(let point):
            move(point, by: gesture.translation, from: original, content, axis)
        }

        if gesture.phase == .ended {
            self.drag = nil
            compositionAtStart = nil
            rangeAtStart = nil
            model.endGesture()
        }
    }

    private func begin(_ gesture: PanGesture, _ content: GraphContent, _ axis: GraphAxis) {
        compositionAtStart = model.composition
        rangeAtStart = axis.range
        if layer.isLocked {
            drag = .scroll(offset: scale.offset)
        } else if let handle = nearest(content.handles, to: gesture.start, { position($0.time, $0.value, axis) }) {
            drag = .handle(handle)
        } else if let point = nearest(content.points, to: gesture.start, { position($0.time, $0.value, axis) }) {
            if !model.selectedKeyframes.contains(reference(to: point.id)) { model.select(reference(to: point.id)) }
            drag = .point(point)
        } else {
            drag = .scroll(offset: scale.offset)
        }
        if case .scroll = drag {} else { model.stop() }
    }

    private func move(_ handle: GraphContent.Handle, by translation: CGSize, from original: Composition,
                      _ axis: GraphAxis) {
        let time = handle.time + scale.duration(of: translation.width)
        var y = axis.y(of: handle.value) + translation.height
        // Snaps flat: level with the keyframe in the value graph, or to a full stop in the speed graph.
        let level = axis.y(of: mode == .value ? handle.origin.value : 0)
        if model.snapsInGraph, abs(y - level) < 8 { y = level }
        let ease = GraphContent.ease(for: handle, draggedTo: time, value: axis.value(at: y), mode: mode)
        model.edit("Adjust Easing", mergeKey: "graph-handle") { composition in
            composition = original
            composition.modifyKeyframes([reference(to: handle.id)]) { property, _ in
                guard let keyframe = property.summaries.first(where: { $0.id == handle.id }) else { return }
                // Spatial properties keep a single ease for the whole path.
                let components = property.isSpatial ? [0]
                    : keyframe.components(matching: handle.component, of: keyframe.values.count)
                for component in components {
                    property.setHandle(ease, side: handle.side, component: component, of: handle.id)
                }
            }
        }
    }

    private func move(_ point: GraphContent.Point, by translation: CGSize, from original: Composition,
                      _ content: GraphContent, _ axis: GraphAxis) {
        let offset = model.snap(scale.duration(of: translation.width))
        let selection = model.selectedKeyframes
        let limits = property.range
        let precision = property.scrubStep < 0.1 ? 1000.0 : 10
        var y = axis.y(of: point.value) + translation.height
        if model.snapsInGraph {
            let others = content.points.filter { $0.id != point.id && $0.component == point.component }
            let levels = (others.map(\.value) + [point.value]).map(axis.y(of:))
            if let level = levels.min(by: { abs($0 - y) < abs($1 - y) }), abs(level - y) < 8 { y = level }
        }
        let change = axis.value(at: y) - point.value
        model.edit("Move Keyframes", mergeKey: "graph-point") { composition in
            composition = original
            composition.modifyKeyframes(selection) { property, ids in
                // Values change only in the value graph, and only for the component that was grabbed.
                if mode == .value, change != 0 {
                    for keyframe in property.summaries where ids.contains(keyframe.id) {
                        guard keyframe.values.indices.contains(point.component) else { continue }
                        var values = keyframe.values
                        let value = (((values[point.component] + change) * precision).rounded() / precision).clamped(to: limits)
                        let count = property.isSpatial ? 0 : values.count
                        for component in keyframe.components(matching: point.component, of: count) + [point.component] {
                            values[component] = value
                        }
                        property.setKeyframeComponents(values, of: keyframe.id)
                    }
                }
                property.moveKeyframes(ids, by: offset)
            }
        }
    }
}
