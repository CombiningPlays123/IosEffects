import CoreGraphics
import ImageIO
import Metal
import Vision

/// Turns imported media into textures, and keeps the most recent ones.
@MainActor
final class FootageStore {
    /// How carefully people are cut out.
    enum PersonQuality: Int {
        case fast, balanced, accurate

        var level: VNGeneratePersonSegmentationRequest.QualityLevel { [.fast, .balanced, .accurate][rawValue] }
    }

    /// One layer's place in a video.
    private final class Playhead {
        let reader: VideoReader
        /// The frame last read, and when the one after it starts.
        var times: [Double] = []
        var hasEnded = false
        var isStarted = false

        init(reader: VideoReader) { self.reader = reader }
    }

    private struct FrameKey: Hashable {
        var fileName: String
        var time: Double
        var maxSide: Double
    }

    private struct PersonKey: Hashable {
        var frame: FrameKey
        var quality: PersonQuality
    }

    private struct PlayheadKey: Hashable {
        var layerID: UUID
        var fileName: String
        var maxSide: Double
    }

    private static let memoryLimit = 220_000_000
    private static let maxPlayheads = 6
    /// Reading on is faster than starting over up to about this far ahead, in seconds.
    private static let longestSkip = 1.5

    /// The project's `Media` folder.
    var directory: URL?

    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private var playheads: [PlayheadKey: Playhead] = [:]
    private var playheadOrder: [PlayheadKey] = []
    private var frames: [FrameKey: MTLTexture] = [:]
    /// Oldest first.
    private var frameOrder: [FrameKey] = []
    private var people: [PersonKey: MTLTexture] = [:]
    private var personOrder: [PersonKey] = []

    init(device: MTLDevice, queue: MTLCommandQueue) {
        self.device = device
        self.queue = queue
    }

    func removeAll() {
        playheads.removeAll()
        playheadOrder.removeAll()
        frames.removeAll()
        frameOrder.removeAll()
        people.removeAll()
        personOrder.removeAll()
    }

    /// The picture at a moment of the source. `layerID` keeps layers that show the same video from getting in each
    /// other's way.
    func texture(for footage: FootageContent, at time: Double, layerID: UUID, scale: Double) -> MTLTexture? {
        frame(for: footage, at: time, layerID: layerID, scale: scale)?.texture
    }

    /// White where there's a person. `nil` when the device can't tell.
    func person(in footage: FootageContent, at time: Double, layerID: UUID, scale: Double,
                quality: PersonQuality) -> MTLTexture? {
        guard let frame = frame(for: footage, at: time, layerID: layerID, scale: scale) else { return nil }
        let key = PersonKey(frame: frame.key, quality: quality)
        if let known = people[key] { return known }
        guard let image = Self.image(frame.texture) else { return nil }
        let request = VNGeneratePersonSegmentationRequest()
        request.qualityLevel = quality.level
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8
        try? VNImageRequestHandler(cgImage: image).perform([request])
        guard let pixels = request.results?.first?.pixelBuffer else { return nil }
        CVPixelBufferLockBaseAddress(pixels, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixels, .readOnly) }
        let width = CVPixelBufferGetWidth(pixels), height = CVPixelBufferGetHeight(pixels)
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: width, height: height,
                                                                  mipmapped: false)
        guard let base = CVPixelBufferGetBaseAddress(pixels),
              let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: base,
                        bytesPerRow: CVPixelBufferGetBytesPerRow(pixels))
        people[key] = texture
        personOrder.append(key)
        if personOrder.count > 40 { people[personOrder.removeFirst()] = nil }
        return texture
    }

    private func frame(for footage: FootageContent, at time: Double, layerID: UUID,
                       scale: Double) -> (key: FrameKey, texture: MTLTexture)? {
        guard let url = directory?.appending(path: footage.fileName) else { return nil }
        // Previews at less than full size don't need every pixel of a 4K video.
        let maxSide = scale < 1 ? 1920.0 : 3840
        switch footage.kind {
        case .image:
            let key = FrameKey(fileName: footage.fileName, time: 0, maxSide: 4096)
            if let known = use(key) { return (key, known) }
            return Self.still(url, maxSide: 4096).flatMap(texture).map { (key, keep($0, as: key)) }
        case .video:
            return video(url, footage, at: time, PlayheadKey(layerID: layerID, fileName: footage.fileName,
                                                            maxSide: maxSide))
        }
    }

    // MARK: Video

    private func video(_ url: URL, _ footage: FootageContent, at time: Double,
                       _ key: PlayheadKey) -> (key: FrameKey, texture: MTLTexture)? {
        guard let playhead = playhead(for: key, url: url) else { return nil }
        func frameKey(_ time: Double) -> FrameKey {
            FrameKey(fileName: footage.fileName, time: time, maxSide: key.maxSide)
        }
        /// The frame on screen at `time`, once the one after it is known too.
        func shown() -> Double? {
            guard let index = playhead.times.lastIndex(where: { $0 <= time + 0.001 }) ?? playhead.times.indices.first,
                  index + 1 < playhead.times.count || playhead.hasEnded else { return nil }
            return playhead.times[index]
        }
        let frameLength = 1 / max(footage.frameRate, 1)
        for attempt in 0..<2 {
            let first = playhead.times.first ?? .infinity, last = playhead.times.last ?? -.infinity
            // The very first frame can start late, and nothing comes before it.
            let isBehind = time + 0.001 < first && first > 2 * frameLength
            if !playhead.isStarted || isBehind || time > last + Self.longestSkip || attempt == 1 {
                // Going backward, a few frames are read at once so the next steps are ready.
                playhead.reader.start(at: time - frameLength * (isBehind ? 8 : 1.5))
                playhead.times = []
                playhead.hasEnded = false
                playhead.isStarted = true
            }
            while shown() == nil {
                let time = playhead.reader.next { frame -> Double in
                    if let texture = self.texture(frame) { _ = self.keep(texture, as: frameKey(frame.time)) }
                    return frame.time
                }
                guard let time else {
                    playhead.hasEnded = true
                    break
                }
                playhead.times.append(time)
                if playhead.times.count > 24 { playhead.times.removeFirst() }
            }
            if let found = shown(), let texture = use(frameKey(found)) { return (frameKey(found), texture) }
            // Its texture was dropped to save memory, or reading was interrupted. One fresh start settles it.
        }
        return nil
    }

    private func playhead(for key: PlayheadKey, url: URL) -> Playhead? {
        playheadOrder.removeAll { $0 == key }
        playheadOrder.append(key)
        if let known = playheads[key] { return known }
        guard let reader = VideoReader(blocking: url, maxSide: key.maxSide) else { return nil }
        if playheads.count >= Self.maxPlayheads { playheads[playheadOrder.removeFirst()] = nil }
        let playhead = Playhead(reader: reader)
        playheads[key] = playhead
        return playhead
    }

    // MARK: Textures

    private func use(_ key: FrameKey) -> MTLTexture? {
        guard let texture = frames[key] else { return nil }
        frameOrder.removeAll { $0 == key }
        frameOrder.append(key)
        return texture
    }

    private func keep(_ texture: MTLTexture, as key: FrameKey) -> MTLTexture {
        frames[key] = texture
        frameOrder.removeAll { $0 == key }
        frameOrder.append(key)
        var used = frames.values.reduce(0) { $0 + $1.width * $1.height * 4 }
        // Two are always needed: the frame on screen and the one that follows it.
        while used > Self.memoryLimit, frameOrder.count > 2 {
            if let old = frames.removeValue(forKey: frameOrder.removeFirst()) { used -= old.width * old.height * 4 }
        }
        return texture
    }

    private func texture(_ frame: VideoReader.Frame) -> MTLTexture? {
        makeTexture(width: frame.width, height: frame.height, bytesPerRow: frame.bytesPerRow, frame.bytes)
    }

    private func texture(_ image: CGImage) -> MTLTexture? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: image.width * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context.data.flatMap {
            makeTexture(width: image.width, height: image.height, bytesPerRow: image.width * 4, $0)
        }
    }

    private func makeTexture(width: Int, height: Int, bytesPerRow: Int, _ bytes: UnsafeRawPointer) -> MTLTexture? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width,
                                                                  height: height, mipmapped: true)
        descriptor.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: bytes,
                        bytesPerRow: bytesPerRow)
        if texture.mipmapLevelCount > 1, let buffer = queue.makeCommandBuffer(),
           let encoder = buffer.makeBlitCommandEncoder() {
            encoder.generateMipmaps(for: texture)
            encoder.endEncoding()
            buffer.commit()
        }
        return texture
    }

    /// Reads a picture upright, no larger than needed.
    nonisolated static func still(_ url: URL, maxSide: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxSide
        ] as CFDictionary)
    }

    private static func image(_ texture: MTLTexture) -> CGImage? {
        let row = texture.width * 4
        var bytes = [UInt8](repeating: 0, count: row * texture.height)
        texture.getBytes(&bytes, bytesPerRow: row, from: MTLRegionMake2D(0, 0, texture.width, texture.height),
                         mipmapLevel: 0)
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue).union(.byteOrder32Little)
        return CGImage(width: texture.width, height: texture.height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: row, space: space, bitmapInfo: info, provider: provider, decode: nil,
                       shouldInterpolate: false, intent: .defaultIntent)
    }
}
