import Foundation

/// Converts between composition pixels and points in the viewer panel.
struct ViewerTransform: Equatable {
    var viewSize: CGSize
    var compositionSize: CGSize
    /// 1 fits the whole frame in the panel.
    var zoom = 1.0
    var pan = CGSize.zero

    /// View points per composition pixel.
    var scale: Double {
        let fit = min((viewSize.width - 24) / compositionSize.width, (viewSize.height - 24) / compositionSize.height)
        return max(fit, 0.001) * zoom
    }

    /// The composition's frame in the panel.
    var frame: CGRect {
        let size = CGSize(width: compositionSize.width * scale, height: compositionSize.height * scale)
        return CGRect(x: (viewSize.width - size.width) / 2 + pan.width,
                      y: (viewSize.height - size.height) / 2 + pan.height,
                      width: size.width, height: size.height)
    }

    func toView(_ point: SIMD2<Double>) -> CGPoint {
        CGPoint(x: frame.minX + point.x * scale, y: frame.minY + point.y * scale)
    }

    func toComposition(_ point: CGPoint) -> SIMD2<Double> {
        SIMD2((point.x - frame.minX) / scale, (point.y - frame.minY) / scale)
    }

    /// Zooms while keeping whatever is under `center` in place.
    mutating func zoom(by factor: Double, around center: CGPoint) {
        let anchor = toComposition(center)
        zoom = (zoom * factor).clamped(to: 0.2...16)
        let moved = toView(anchor)
        pan.width += center.x - moved.x
        pan.height += center.y - moved.y
    }
}
