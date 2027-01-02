import AVFoundation
import UIKit
import XCTest
@testable import IosEffects

/// Makes small videos with known contents.
enum TestVideo {
    /// Blobs of many sizes and grays, the same every time.
    static func pattern(side: Int) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        var state: UInt64 = 42
        func random() -> Double {
            state = SmoothNoise.mix(state &+ 1)
            return Double(state % 10_000) / 10_000
        }
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            UIColor(white: 0.5, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: side, height: side))
            for _ in 0..<(side * side / 500) {
                UIColor(white: random(), alpha: 1).setFill()
                let size = 6 + random() * 22
                let box = CGRect(x: random() * Double(side), y: random() * Double(side), width: size, height: size)
                if random() > 0.5 { context.cgContext.fillEllipse(in: box) } else { context.fill(box) }
            }
        }
    }

    /// Writes one frame per index. `draw` gets a context with the origin at the top left.
    static func write(width: Int = 320, height: Int = 240, frames: Int, rate: Int32 = 30,
                      transform: CGAffineTransform = .identity, draw: (CGContext, Int) -> Void) async throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).mov")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 8_000_000]
        ])
        input.transform = transform
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height
        ])
        writer.add(input)
        XCTAssertTrue(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        for index in 0..<frames {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            var made: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, try XCTUnwrap(adaptor.pixelBufferPool), &made)
            let pixels = try XCTUnwrap(made)
            CVPixelBufferLockBaseAddress(pixels, [])
            let context = try XCTUnwrap(CGContext(
                data: CVPixelBufferGetBaseAddress(pixels), width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: CVPixelBufferGetBytesPerRow(pixels), space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue))
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: 1, y: -1)
            draw(context, index)
            CVPixelBufferUnlockBaseAddress(pixels, [])
            XCTAssertTrue(adaptor.append(pixels, withPresentationTime: CMTime(value: CMTimeValue(index), timescale: rate)))
        }
        input.markAsFinished()
        await writer.finishWriting()
        XCTAssertNil(writer.error)
        return url
    }

    /// A camera moving over the pattern. `motion` takes a place in the first frame to its place in each one.
    static func moving(frames: Int, width: Int = 320, height: Int = 240,
                       motion: @escaping (Int) -> Affine) async throws -> URL {
        let picture = try XCTUnwrap(pattern(side: 900).cgImage)
        return try await write(width: width, height: height, frames: frames) { context, index in
            context.saveGState()
            context.concatenate(motion(index).cgTransform)
            context.interpolationQuality = .high
            context.draw(picture, in: CGRect(x: -300, y: -300, width: 900, height: 900))
            context.restoreGState()
        }
    }
}
