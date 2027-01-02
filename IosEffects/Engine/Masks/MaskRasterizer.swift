import CoreGraphics
import Metal

/// Draws mask outlines as coverage, and remembers them while they stand still.
@MainActor
final class MaskRasterizer {
    private struct Key: Hashable {
        var path: PathShape
        var expansion: Double
        var width: Int
        var height: Int
        var padding: Double
    }

    private static let cacheLimit = 24

    private let device: MTLDevice
    private var cache: [Key: MTLTexture] = [:]

    init(device: MTLDevice) { self.device = device }

    /// A one-channel picture of the canvas, white inside the outline.
    func coverage(of path: PathShape, expansion: Double, on canvas: EffectCanvas) -> MTLTexture? {
        let key = Key(path: path, expansion: expansion, width: canvas.width, height: canvas.height,
                      padding: canvas.padding)
        if let cached = cache[key] { return cached }
        let width = canvas.width, height = canvas.height
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else { return nil }
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: Double(width) / canvas.size.x, y: -Double(height) / canvas.size.y)
        context.translateBy(x: canvas.padding, y: canvas.padding)

        let outline = path.cgPath
        context.setFillColor(gray: 1, alpha: 1)
        context.addPath(outline)
        context.fillPath()
        if expansion != 0 {
            context.setStrokeColor(gray: expansion > 0 ? 1 : 0, alpha: 1)
            context.setLineWidth(abs(expansion) * 2)
            context.setLineJoin(.round)
            context.addPath(outline)
            context.strokePath()
        }

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: width, height: height,
                                                                  mipmapped: false)
        guard let bytes = context.data, let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: bytes,
                        bytesPerRow: width)
        if cache.count >= Self.cacheLimit { cache.removeAll() }
        cache[key] = texture
        return texture
    }
}
