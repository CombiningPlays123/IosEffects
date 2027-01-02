import SwiftUI
import UIKit

struct PanGesture {
    enum Phase { case began, changed, ended }

    var phase: Phase
    /// Where the finger first touched, in the surface's own coordinates.
    var start: CGPoint
    var translation: CGSize

    var location: CGPoint { CGPoint(x: start.x + translation.width, y: start.y + translation.height) }
}

/// An invisible layer that reports touches through UIKit recognizers. SwiftUI's gestures can't tell one finger
/// from two, and compete badly with a surrounding scroll view.
struct TouchSurface: UIViewRepresentable {
    /// Leaves vertical drags to the scroll view around this one.
    var isHorizontalOnly = false
    /// Turn off while single taps have to act at once.
    var allowsDoubleTap = true
    var onTap: ((CGPoint) -> Void)?
    var onDoubleTap: ((CGPoint) -> Void)?
    var onPan: ((PanGesture) -> Void)?
    var onTwoFingerPan: ((PanGesture) -> Void)?
    /// Zoom since the last call, and the point between the fingers.
    var onPinch: ((Double, CGPoint) -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        let coordinator = context.coordinator

        func add(_ recognizer: UIGestureRecognizer) {
            recognizer.delegate = coordinator
            view.addGestureRecognizer(recognizer)
        }
        let tap = UITapGestureRecognizer(target: coordinator, action: #selector(Coordinator.tapped))
        if onDoubleTap != nil {
            let double = UITapGestureRecognizer(target: coordinator, action: #selector(Coordinator.doubleTapped))
            double.numberOfTapsRequired = 2
            tap.require(toFail: double)
            coordinator.doubleTap = double
            add(double)
        }
        if onTap != nil { add(tap) }
        if onPan != nil {
            let pan = UIPanGestureRecognizer(target: coordinator, action: #selector(Coordinator.panned))
            pan.maximumNumberOfTouches = 1
            coordinator.pan = pan
            add(pan)
        }
        if onTwoFingerPan != nil {
            let pan = UIPanGestureRecognizer(target: coordinator, action: #selector(Coordinator.twoFingerPanned))
            pan.minimumNumberOfTouches = 2
            add(pan)
        }
        if onPinch != nil {
            add(UIPinchGestureRecognizer(target: coordinator, action: #selector(Coordinator.pinched)))
        }
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.surface = self
        context.coordinator.doubleTap?.isEnabled = allowsDoubleTap
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var surface: TouchSurface
        weak var pan: UIPanGestureRecognizer?
        weak var doubleTap: UITapGestureRecognizer?
        private var starts: [ObjectIdentifier: CGPoint] = [:]

        init(_ surface: TouchSurface) { self.surface = surface }

        @objc func tapped(_ recognizer: UITapGestureRecognizer) {
            surface.onTap?(recognizer.location(in: recognizer.view))
        }

        @objc func doubleTapped(_ recognizer: UITapGestureRecognizer) {
            surface.onDoubleTap?(recognizer.location(in: recognizer.view))
        }

        @objc func panned(_ recognizer: UIPanGestureRecognizer) { report(recognizer, to: surface.onPan) }

        @objc func twoFingerPanned(_ recognizer: UIPanGestureRecognizer) {
            report(recognizer, to: surface.onTwoFingerPan)
        }

        @objc func pinched(_ recognizer: UIPinchGestureRecognizer) {
            guard recognizer.state == .changed else { return }
            surface.onPinch?(recognizer.scale, recognizer.location(in: recognizer.view))
            recognizer.scale = 1
        }

        private func report(_ recognizer: UIPanGestureRecognizer, to handler: ((PanGesture) -> Void)?) {
            let phase: PanGesture.Phase
            switch recognizer.state {
            case .began: phase = .began
            case .changed: phase = .changed
            case .ended, .cancelled, .failed: phase = .ended
            default: return
            }
            let translation = recognizer.translation(in: recognizer.view)
            let id = ObjectIdentifier(recognizer)
            if phase == .began {
                // The recognizer waits for some movement, so work back to the first touch.
                let location = recognizer.location(in: recognizer.view)
                starts[id] = CGPoint(x: location.x - translation.x, y: location.y - translation.y)
            }
            guard let start = starts[id] else { return }
            handler?(PanGesture(phase: phase, start: start,
                                translation: CGSize(width: translation.x, height: translation.y)))
        }

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard surface.isHorizontalOnly, let pan = recognizer as? UIPanGestureRecognizer, pan === self.pan
            else { return true }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y)
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer,
                               shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            // The scroll view waits until we know the drag isn't horizontal.
            recognizer === pan && other.view is UIScrollView && other is UIPanGestureRecognizer
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            // Pinching and two-finger panning happen together.
            recognizer.view === other.view
                && (recognizer is UIPinchGestureRecognizer || other is UIPinchGestureRecognizer)
        }
    }
}
