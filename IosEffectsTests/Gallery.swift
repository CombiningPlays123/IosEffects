import Metal
import UIKit
import XCTest

/// Contact sheets of rendered frames. CI keeps them so they can be looked at.
enum Gallery {
    static func write(_ name: String, _ items: [(String, UIImage)], columns: Int = 4) throws {
        guard let folder = ProcessInfo.processInfo.environment["GALLERY"] else { return }
        let side = 240
        let rows = (items.count + columns - 1) / columns
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let sheet = UIGraphicsImageRenderer(size: CGSize(width: columns * side, height: rows * (side + 24)),
                                            format: format).image { _ in
            for (index, item) in items.enumerated() {
                let x = index % columns * side, y = index / columns * (side + 24)
                item.1.draw(in: CGRect(x: x, y: y + 24, width: side - 4, height: side - 4))
                (item.0 as NSString).draw(at: CGPoint(x: x + 4, y: y + 3), withAttributes: [
                    .font: UIFont.systemFont(ofSize: 15), .foregroundColor: UIColor.white
                ])
            }
        }
        try sheet.pngData()?.write(to: URL(fileURLWithPath: folder).appending(path: "\(name).png"))
    }

    static func image(_ texture: MTLTexture) throws -> UIImage {
        let row = texture.width * 4
        let provider = try XCTUnwrap(CGDataProvider(data: Data(pixels(texture)) as CFData))
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue).union(.byteOrder32Little)
        return UIImage(cgImage: try XCTUnwrap(CGImage(
            width: texture.width, height: texture.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: row,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info, provider: provider, decode: nil,
            shouldInterpolate: false, intent: .defaultIntent)))
    }

    /// Blue, green, red and alpha bytes, row by row.
    static func pixels(_ texture: MTLTexture) -> [UInt8] {
        let row = texture.width * 4
        var bytes = [UInt8](repeating: 0, count: row * texture.height)
        texture.getBytes(&bytes, bytesPerRow: row, from: MTLRegionMake2D(0, 0, texture.width, texture.height),
                         mipmapLevel: 0)
        return bytes
    }
}
