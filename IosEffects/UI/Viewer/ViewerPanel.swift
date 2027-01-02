import SwiftUI

struct ViewerPanel: View {
    var model: EditorModel

    @Environment(\.theme) private var theme
    @State private var zoom = 1.0
    @State private var pan = CGSize.zero
    @State private var panAtStart = CGSize.zero
    @State private var drag: LayerDrag?
    @State private var pathDrag: MotionPathDrag?
    @State private var pathTouch = PathTouch()
    @State private var trackerTouch = TrackerTouch()
    /// Stays on until the finger lifts, even if the drawing is finished by then.
    @State private var isDrawing = false

    var body: some View {
        GeometryReader { proxy in
            let transform = viewerTransform(in: proxy.size)
            ZStack {
                frame(transform)
                ViewerOverlay(model: model, transform: transform)
                    .allowsHitTesting(false)
                TouchSurface(
                    allowsDoubleTap: !model.usesViewerTouches,
                    onTap: {
                        if model.trackingSession != nil {
                            return
                        } else if model.isWorkingOnPath {
                            pathTouch.tap(at: $0, model, transform)
                        } else {
                            select(at: $0, transform)
                        }
                    },
                    onDoubleTap: { _ in
                        zoom = 1
                        pan = .zero
                    },
                    onPan: {
                        if model.trackingSession != nil {
                            trackerTouch.pan($0, model, transform)
                        } else if model.isWorkingOnPath || isDrawing {
                            isDrawing = $0.phase != .ended
                            pathTouch.pan($0, model, transform)
                        } else {
                            dragLayer($0, transform)
                        }
                    },
                    onTwoFingerPan: { gesture in
                        if gesture.phase == .began { panAtStart = pan }
                        pan = CGSize(width: panAtStart.width + gesture.translation.width,
                                     height: panAtStart.height + gesture.translation.height)
                    },
                    onPinch: { factor, center in
                        var changed = viewerTransform(in: proxy.size)
                        let before = changed.pan
                        changed.zoom(by: factor, around: center)
                        zoom = changed.zoom
                        pan = changed.pan
                        // A two-finger pan runs at the same time and works from its own starting point.
                        panAtStart.width += changed.pan.width - before.width
                        panAtStart.height += changed.pan.height - before.height
                    })
            }
        }
        .clipped()
        .overlay(alignment: .bottomLeading) { if !model.isPlaying { DrawingBar(model: model) } }
        .overlay(alignment: .bottomTrailing) {
            if zoom != 1 || pan != .zero {
                Button("\(Int((zoom * 100).rounded()))%") {
                    zoom = 1
                    pan = .zero
                }
                .font(.caption.monospacedDigit())
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(theme.raisedPanel.color, in: Capsule())
                .padding(8)
                .accessibilityLabel("Fit frame in viewer")
            }
        }
        .overlay(alignment: .topLeading) {
            if model.compositionPath.count > 1 {
                Button("Back to Parent Comp", systemImage: "chevron.left", action: model.closeComposition)
                    .font(.caption)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(theme.raisedPanel.color, in: Capsule())
                    .padding(8)
            }
        }
    }

    private func viewerTransform(in size: CGSize) -> ViewerTransform {
        ViewerTransform(viewSize: size,
                        compositionSize: CGSize(width: model.settings.width, height: model.settings.height),
                        zoom: zoom, pan: pan)
    }

    @ViewBuilder
    private func frame(_ transform: ViewerTransform) -> some View {
        let frame = transform.frame
        Group {
            if let renderer = model.renderer {
                ZStack {
                    if model.showsTransparency { CheckerGrid() }
                    FrameView(model: model, renderer: renderer, frame: model.currentFrame, key: model.frameKey)
                }
            } else {
                ContentUnavailableView("No Preview", systemImage: "display.trianglebadge.exclamationmark",
                                       description: Text("This device can’t run the Metal renderer."))
            }
        }
        .frame(width: frame.width, height: frame.height)
        .position(x: frame.midX, y: frame.midY)
    }

    /// Picks the topmost unlocked layer under the finger.
    private func select(at point: CGPoint, _ transform: ViewerTransform) {
        let composition = model.composition
        let hasSolo = composition.layers.contains { $0.isSolo }
        model.selectedLayerID = composition.layers.first { layer in
            layer.content.isDrawable && layer.isVisible && !layer.isLocked && layer.isActive(at: model.time)
                && (!hasSolo || layer.isSolo)
                && SelectionBox(layer: layer, model: model, transform: transform)?.contains(point) == true
        }?.id
    }

    /// Handles drags that start on the motion path. Returns `false` when the drag belongs to something else.
    private func dragMotionPath(_ gesture: PanGesture, _ transform: ViewerTransform) -> Bool {
        if gesture.phase == .began {
            pathDrag = nil
            guard let layer = model.selectedLayer, !layer.isLocked,
                  let path = MotionPath(layer: layer, geometry: model.geometry, transform: transform,
                                        selected: Set(model.selectedKeyframes.map(\.keyframeID))),
                  let grab = path.grab(at: gesture.start) else { return false }
            model.stop()
            if case .node(let id) = grab {
                model.selectedKeyframes = [KeyframeReference(layerID: layer.id, propertyID: "position", keyframeID: id)]
            }
            pathDrag = MotionPathDrag(grab: grab, layer: layer, geometry: model.geometry,
                                      start: transform.toComposition(gesture.start))
        }
        guard let pathDrag else { return false }
        model.editLayer(pathDrag.layerID, "Edit Motion Path", mergeKey: "motion-path") {
            pathDrag.apply(at: transform.toComposition(gesture.location), to: &$0)
        }
        if gesture.phase == .ended {
            self.pathDrag = nil
            model.endGesture()
        }
        return true
    }

    private func dragLayer(_ gesture: PanGesture, _ transform: ViewerTransform) {
        if dragMotionPath(gesture, transform) { return }
        if gesture.phase == .began {
            model.stop()
            var layer = model.selectedLayer
            var handle = layer.flatMap { grab($0, at: gesture.start, transform) }
            if handle == nil {
                // Dragging an unselected layer selects and moves it in one go.
                select(at: gesture.start, transform)
                layer = model.selectedLayer
                handle = layer == nil ? nil : .body
            }
            guard let layer, let handle else { return }
            drag = LayerDrag(handle: handle, layer: layer, geometry: model.geometry,
                             start: transform.toComposition(gesture.start))
        }
        guard var current = drag else { return }
        model.editLayer(current.layerID, "Transform Layer", mergeKey: "viewer-drag") {
            current.apply(at: transform.toComposition(gesture.location), to: &$0)
        }
        drag = current
        if gesture.phase == .ended {
            drag = nil
            model.endGesture()
        }
    }

    private func grab(_ layer: Layer, at point: CGPoint, _ transform: ViewerTransform) -> SelectionBox.Handle? {
        guard !layer.isLocked else { return nil }
        return SelectionBox(layer: layer, model: model, transform: transform)?.handle(at: point)
    }
}

/// Shows through wherever the frame is transparent.
private struct CheckerGrid: View {
    @Environment(\.theme) private var theme

    var body: some View {
        Canvas { context, size in
            let side = 10.0
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(theme.checkerDark.color))
            var light = Path()
            for row in 0...Int(size.height / side) {
                for column in 0...Int(size.width / side) where (row + column).isMultiple(of: 2) {
                    light.addRect(CGRect(x: Double(column) * side, y: Double(row) * side, width: side, height: side))
                }
            }
            context.fill(light, with: .color(theme.checkerLight.color))
        }
    }
}
