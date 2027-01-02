import Accelerate
import AVFoundation

/// Reads a video's frames in order, turned upright. Use it from one thread at a time.
final class VideoReader: @unchecked Sendable {
    struct Frame {
        var time: Double
        var width: Int
        var height: Int
        var bytesPerRow: Int
        /// Blue, green, red and alpha. Only valid while the frame is being handled.
        var bytes: UnsafeRawPointer
    }

    private let asset: AVURLAsset
    private let track: AVAssetTrack
    private let settings: [String: Any]
    /// Quarter turns clockwise that bring the picture upright.
    private let turns: Int
    private var reader: AVAssetReader?
    private var output: AVAssetReaderTrackOutput?
    private var turned: [UInt8] = []

    /// Frames are scaled down until their longest side fits `maxSide`.
    init?(url: URL, maxSide: Double) async {
        asset = AVURLAsset(url: url)
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
              let (size, transform, traits) = try? await track.load(.naturalSize, .preferredTransform,
                                                                    .mediaCharacteristics) else { return nil }
        self.track = track
        turns = Self.quarterTurns(transform)
        settings = Self.settings(size, maxSide: maxSide, isHDR: traits.contains(.containsHDRVideo))
    }

    /// For rendering, which can't wait for another thread. The files are local, so this is quick.
    init?(blocking url: URL, maxSide: Double) {
        asset = AVURLAsset(url: url)
        guard let track = asset.tracks(withMediaType: .video).first else { return nil }
        self.track = track
        turns = Self.quarterTurns(track.preferredTransform)
        settings = Self.settings(track.naturalSize, maxSide: maxSide,
                                 isHDR: track.hasMediaCharacteristic(.containsHDRVideo))
    }

    static func quarterTurns(_ transform: CGAffineTransform) -> Int {
        let angle = atan2(transform.b, transform.a) / (.pi / 2)
        return (Int(angle.rounded()) + 4) % 4
    }

    private static func settings(_ size: CGSize, maxSide: Double, isHDR: Bool) -> [String: Any] {
        let scale = min(1, maxSide / max(size.width, size.height, 1))
        // Video sizes have to be even.
        func even(_ value: Double) -> Int { max(Int((value * scale / 2).rounded()) * 2, 2) }
        var settings: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: even(size.width),
            kCVPixelBufferHeightKey as String: even(size.height)
        ]
        // iPhones film in HDR. This brings it into the range the app works in. Other video is left alone: the
        // conversion would brighten files that don't say which colors they use.
        if isHDR {
            settings[AVVideoColorPropertiesKey] = [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
            ]
        }
        return settings
    }

    /// Gets ready to read on from `time`. The first frames can be a little earlier.
    func start(at time: Double) {
        stop()
        guard let reader = try? AVAssetReader(asset: asset) else { return }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { return }
        reader.add(output)
        reader.timeRange = CMTimeRange(start: CMTime(seconds: max(time, 0), preferredTimescale: 90_000),
                                       end: .positiveInfinity)
        guard reader.startReading() else { return }
        self.reader = reader
        self.output = output
    }

    func stop() {
        reader?.cancelReading()
        reader = nil
        output = nil
    }

    /// Hands the next frame to `body`. `nil` at the end, or when reading was interrupted.
    func next<Result>(_ body: (Frame) -> Result) -> Result? {
        while let sample = output?.copyNextSampleBuffer() {
            guard let pixels = CMSampleBufferGetImageBuffer(sample) else { continue }
            CVPixelBufferLockBaseAddress(pixels, .readOnly)
            defer { CVPixelBufferUnlockBaseAddress(pixels, .readOnly) }
            guard let base = CVPixelBufferGetBaseAddress(pixels) else { continue }
            let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
            let width = CVPixelBufferGetWidth(pixels), height = CVPixelBufferGetHeight(pixels)
            let row = CVPixelBufferGetBytesPerRow(pixels)
            guard turns != 0 else {
                return body(Frame(time: time, width: width, height: height, bytesPerRow: row, bytes: base))
            }
            let upright = turns == 2 ? (width, height) : (height, width)
            let count = upright.0 * 4 * upright.1
            if turned.count != count { turned = [UInt8](repeating: 0, count: count) }
            return turned.withUnsafeMutableBytes { target in
                var from = vImage_Buffer(data: base, height: vImagePixelCount(height), width: vImagePixelCount(width),
                                         rowBytes: row)
                var to = vImage_Buffer(data: target.baseAddress, height: vImagePixelCount(upright.1),
                                       width: vImagePixelCount(upright.0), rowBytes: upright.0 * 4)
                // vImage counts quarter turns the other way around.
                let clear: [UInt8] = [0, 0, 0, 0]
                vImageRotate90_ARGB8888(&from, &to, UInt8(4 - turns), clear, vImage_Flags(kvImageNoFlags))
                return body(Frame(time: time, width: upright.0, height: upright.1, bytesPerRow: upright.0 * 4,
                                  bytes: UnsafeRawPointer(target.baseAddress!)))
            }
        }
        return nil
    }
}
