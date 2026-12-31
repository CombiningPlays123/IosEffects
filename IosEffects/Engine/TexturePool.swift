import Metal

/// Reuses intermediate render targets. Every user shares one command queue, so Metal's hazard tracking
/// orders the GPU work and a texture can be handed back as soon as its last use has been encoded.
@MainActor
final class TexturePool {
    private let device: MTLDevice
    private var free: [MTLTexture] = []

    init(device: MTLDevice) { self.device = device }

    func take(width: Int, height: Int) -> MTLTexture? {
        if let index = free.firstIndex(where: { $0.width == width && $0.height == height }) {
            return free.remove(at: index)
        }
        // A new size means the old ones are probably finished with.
        if free.count > 24 { free.removeAll() }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Renderer.workingFormat, width: width, height: height, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .private
        return device.makeTexture(descriptor: descriptor)
    }

    func give(_ texture: MTLTexture) { free.append(texture) }
}
