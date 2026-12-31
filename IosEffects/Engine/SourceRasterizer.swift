import Metal
import UIKit

/// Draws text and shapes into textures, and remembers them until their content changes.
@MainActor
final class SourceRasterizer {
    /// Extra resolution so layers can be scaled up a little before looking soft.
    private static let oversampling = 2.0
    private static let maxTextureSize = 4096.0
    private static let cacheLimit = 48

    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private var cache: [LayerContent: MTLTexture] = [:]

    init(device: MTLDevice, queue: MTLCommandQueue) {
        self.device = device
        self.queue = queue
    }

    func texture(for content: LayerContent) -> MTLTexture? {
        if let cached = cache[content] { return cached }
        guard let size = content.intrinsicSize, size.width > 0, size.height > 0 else { return nil }
        let scale = min(Self.oversampling, Self.maxTextureSize / max(size.width, size.height))
        let texture = draw(width: Int((size.width * scale).rounded(.up)),
                           height: Int((size.height * scale).rounded(.up))) { context in
            context.scaleBy(x: scale, y: scale)
            switch content {
            case .shape(let shape):
                context.addPath(shape.path)
                context.setFillColor(shape.fill.cgColor)
                context.fillPath()
            case .text(let text):
                UIGraphicsPushContext(context)
                text.attributedString.draw(at: CGPoint(x: TextContent.margin, y: TextContent.margin))
                UIGraphicsPopContext()
            default:
                break
            }
        }
        if cache.count >= Self.cacheLimit { cache.removeAll() }
        cache[content] = texture
        return texture
    }

    private func draw(width: Int, height: Int, _ body: (CGContext) -> Void) -> MTLTexture? {
        guard width > 0, height > 0,
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        body(context)

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: true)
        guard let bytes = context.data, let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0,
                        withBytes: bytes, bytesPerRow: width * 4)
        if texture.mipmapLevelCount > 1, let buffer = queue.makeCommandBuffer(),
           let encoder = buffer.makeBlitCommandEncoder() {
            encoder.generateMipmaps(for: texture)
            encoder.endEncoding()
            buffer.commit()
        }
        return texture
    }
}

extension RGBA {
    var cgColor: CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
}

extension LayerContent {
    /// Size in layer pixels of content that knows its own size.
    var intrinsicSize: CGSize? {
        switch self {
        case .solid(_, let width, let height): CGSize(width: width, height: height)
        case .shape(let shape): CGSize(width: shape.width, height: shape.height)
        case .text(let text): text.size
        case .null: CGSize(width: 100, height: 100)
        case .adjustment, .precomp, .camera: nil
        }
    }
}

extension Project {
    /// Size of a layer's box in its own pixels. Cameras have none.
    func size(of layer: Layer, in composition: Composition) -> CGSize? {
        switch layer.content {
        case .camera:
            nil
        case .adjustment:
            CGSize(width: composition.settings.width, height: composition.settings.height)
        case .precomp(let id):
            self.composition(id).map { CGSize(width: $0.settings.width, height: $0.settings.height) }
        default:
            layer.content.intrinsicSize
        }
    }
}

extension TextContent {
    /// Room around the glyphs for strokes and overhanging letters.
    static let margin = 8.0

    var attributedString: NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        return NSAttributedString(string: string.isEmpty ? " " : string, attributes: [
            .font: UIFont.systemFont(ofSize: fontSize, weight: .bold),
            .foregroundColor: UIColor(cgColor: color.cgColor),
            .paragraphStyle: paragraph
        ])
    }

    var size: CGSize {
        let bounds = attributedString.size()
        return CGSize(width: bounds.width.rounded(.up) + Self.margin * 2,
                      height: bounds.height.rounded(.up) + Self.margin * 2)
    }
}

extension ShapeContent {
    var path: CGPath {
        let box = CGRect(x: 0, y: 0, width: width, height: height)
        switch kind {
        case .rectangle:
            return CGPath(rect: box, transform: nil)
        case .roundedRectangle:
            let radius = min(width, height) * 0.2
            return CGPath(roundedRect: box, cornerWidth: radius, cornerHeight: radius, transform: nil)
        case .ellipse:
            return CGPath(ellipseIn: box, transform: nil)
        case .polygon:
            return radialPath(in: box, points: 6, innerRatio: nil)
        case .star:
            return radialPath(in: box, points: 5, innerRatio: 0.45)
        }
    }

    private func radialPath(in box: CGRect, points: Int, innerRatio: Double?) -> CGPath {
        let path = CGMutablePath()
        let count = innerRatio == nil ? points : points * 2
        path.addLines(between: (0..<count).map { index in
            let radius = index % 2 == 1 ? innerRatio ?? 1 : 1
            let angle = Double(index) / Double(count) * 2 * .pi - .pi / 2
            return CGPoint(x: box.midX + cos(angle) * radius * box.width / 2,
                           y: box.midY + sin(angle) * radius * box.height / 2)
        })
        path.closeSubpath()
        return path
    }
}
