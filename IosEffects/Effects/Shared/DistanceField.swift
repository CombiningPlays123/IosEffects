import Metal

extension EffectContext {
    /// How far each pixel is from the picture's outline, up to `limit` layer pixels away. Red is the distance in
    /// layer pixels (negative inside); green and blue lead to the nearest covered pixel, in texture pixels.
    func distanceField(_ texture: MTLTexture, limit: Double) -> MTLTexture {
        var field = run("distanceSeedEffect", [texture], [])
        // Jump flooding: every pass halves the reach, and one extra pass cleans up stray pixels.
        var step = 1.0
        while step < limit * canvas.scale { step *= 2 }
        while step >= 1 {
            let next = run("distanceFloodEffect", [field], step)
            release(field)
            field = next
            step /= 2
        }
        field = run("distanceFloodEffect", [field], 1)
        return run("distanceFinishEffect", [field, texture], [])
    }
}
