import Metal

/// Finished preview frames kept in memory for smooth playback.
@MainActor
final class FrameCache {
    /// Everything besides the frame number that changes what a frame looks like.
    struct Key: Equatable {
        var revision: Int
        var compositionID: UUID
        var scale: Double
        var showsBackground: Bool
    }

    /// Well under the memory limit iOS enforces on 4 GB iPhones.
    private static let byteLimit = 600 * 1024 * 1024

    private var key: Key?
    private var frames: [Int: MTLTexture] = [:]
    private var bytes = 0

    func frame(_ number: Int, for key: Key) -> MTLTexture? {
        key == self.key ? frames[number] : nil
    }

    /// Returns `false` when the cache is full.
    @discardableResult
    func store(_ texture: MTLTexture, frame number: Int, for key: Key) -> Bool {
        if key != self.key {
            removeAll()
            self.key = key
        }
        let size = texture.width * texture.height * 4
        guard frames[number] == nil else { return true }
        guard bytes + size <= Self.byteLimit else { return false }
        frames[number] = texture
        bytes += size
        return true
    }

    func removeAll() {
        frames.removeAll()
        bytes = 0
        key = nil
    }
}
