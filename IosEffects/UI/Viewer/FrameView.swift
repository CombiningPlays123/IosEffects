import MetalKit
import SwiftUI

/// Shows the current frame. Draws only when something changed.
struct FrameView: UIViewRepresentable {
    var model: EditorModel
    var renderer: Renderer
    // Passed as plain values so SwiftUI updates this view when they change.
    var frame: Int
    var key: FrameCache.Key

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: renderer.device)
        view.colorPixelFormat = Renderer.outputFormat
        view.isPaused = true
        view.enableSetNeedsDisplay = true
        view.autoResizeDrawable = false
        view.isOpaque = false
        view.layer.isOpaque = false
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        view.delegate = context.coordinator
        return view
    }

    func updateUIView(_ view: MTKView, context: Context) {
        context.coordinator.content = self
        let settings = model.settings
        let size = CGSize(width: max((Double(settings.width) * key.scale).rounded(), 1),
                          height: max((Double(settings.height) * key.scale).rounded(), 1))
        if view.drawableSize != size { view.drawableSize = size }
        view.setNeedsDisplay()
    }

    @MainActor
    final class Coordinator: NSObject, MTKViewDelegate {
        var content: FrameView

        init(_ content: FrameView) { self.content = content }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        func draw(in view: MTKView) {
            let model = content.model
            let renderer = content.renderer
            guard let buffer = renderer.queue.makeCommandBuffer() else { return }
            let texture = model.cache.frame(content.frame, for: content.key) ?? renderer.renderFrame(
                of: content.key.compositionID, in: model.project,
                at: Double(content.frame) / model.settings.frameRate, scale: content.key.scale,
                showsBackground: content.key.showsBackground, using: buffer)
            guard let texture, let drawable = view.currentDrawable else { return }
            renderer.resolve(texture, to: drawable.texture, using: buffer)
            buffer.present(drawable)
            buffer.commit()
        }
    }
}
