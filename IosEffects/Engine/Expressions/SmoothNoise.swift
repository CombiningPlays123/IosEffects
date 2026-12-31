import Foundation

/// Repeatable random values that change smoothly over time.
enum SmoothNoise {
    /// Between -1 and 1. The same time and seed always give the same result.
    static func value(at time: Double, seed: UInt64) -> Double {
        guard time.isFinite, abs(time) < 1e15 else { return 0 }
        let whole = time.rounded(.down)
        let fraction = time - whole
        let blend = fraction * fraction * (3 - 2 * fraction)
        let a = random(Int64(whole), seed)
        let b = random(Int64(whole) + 1, seed)
        return a + (b - a) * blend
    }

    private static func random(_ step: Int64, _ seed: UInt64) -> Double {
        Double(mix(UInt64(bitPattern: step) ^ mix(seed)) >> 11) / Double(1 << 53) * 2 - 1
    }

    /// The finishing step of SplitMix64.
    static func mix(_ input: UInt64) -> UInt64 {
        var x = input &+ 0x9E37_79B9_7F4A_7C15
        x = (x ^ (x >> 30)) &* 0xBF58_476D_1CE4_E5B9
        x = (x ^ (x >> 27)) &* 0x94D0_49BB_1331_11EB
        return x ^ (x >> 31)
    }
}
