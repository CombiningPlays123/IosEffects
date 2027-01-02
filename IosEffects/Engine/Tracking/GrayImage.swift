import Foundation

/// Brightness only, which is all tracking needs.
struct GrayImage: Sendable {
    var width: Int
    var height: Int
    var pixels: [Float]

    init(width: Int, height: Int, pixels: [Float]) {
        self.width = width
        self.height = height
        self.pixels = pixels
    }

    init(_ frame: VideoReader.Frame) {
        width = frame.width
        height = frame.height
        let width = width, height = height
        pixels = [Float](unsafeUninitializedCapacity: width * height) { target, count in
            for y in 0..<height {
                let row = frame.bytes.advanced(by: y * frame.bytesPerRow).assumingMemoryBound(to: UInt8.self)
                for x in 0..<width {
                    let blue = Float(row[x * 4]), green = Float(row[x * 4 + 1]), red = Float(row[x * 4 + 2])
                    target[y * width + x] = red * 0.299 + green * 0.587 + blue * 0.114
                }
            }
            count = width * height
        }
    }

    /// Half the size, each pixel the average of four.
    func halved() -> GrayImage {
        let w = width / 2, h = height / 2
        let result = [Float](unsafeUninitializedCapacity: w * h) { target, count in
            pixels.withUnsafeBufferPointer { source in
                for y in 0..<h {
                    let top = y * 2 * width, bottom = top + width
                    for x in 0..<w {
                        let sum = source[top + x * 2] + source[top + x * 2 + 1]
                            + source[bottom + x * 2] + source[bottom + x * 2 + 1]
                        target[y * w + x] = sum / 4
                    }
                }
            }
            count = w * h
        }
        return GrayImage(width: w, height: h, pixels: result)
    }

    /// Between pixels; the nearest edge beyond them.
    func sample(_ x: Double, _ y: Double) -> Float {
        let x = x.clamped(to: 0...Double(width - 1)), y = y.clamped(to: 0...Double(height - 1))
        let x0 = Int(x), y0 = Int(y)
        let x1 = min(x0 + 1, width - 1), y1 = min(y0 + 1, height - 1)
        let fx = Float(x - Double(x0)), fy = Float(y - Double(y0))
        let top = pixels[y0 * width + x0] * (1 - fx) + pixels[y0 * width + x1] * fx
        let bottom = pixels[y1 * width + x0] * (1 - fx) + pixels[y1 * width + x1] * fx
        return top * (1 - fy) + bottom * fy
    }
}

/// An image with smaller copies, to find large movements quickly.
struct ImagePyramid: Sendable {
    let levels: [GrayImage]

    init(_ image: GrayImage) {
        var levels = [image]
        while levels.count < 4, let last = levels.last, min(last.width, last.height) >= 64 { levels.append(last.halved()) }
        self.levels = levels
    }

    /// Where a full-size pixel position lands on a level. Pixel centers don't line up between levels.
    static func position(_ point: Vec2, onLevel level: Int) -> Vec2 {
        let scale = Double(1 << level)
        return Vec2(x: (point.x + 0.5) / scale - 0.5, y: (point.y + 0.5) / scale - 0.5)
    }
}
