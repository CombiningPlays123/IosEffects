import Foundation

enum Timecode {
    /// The frame showing at `time`. The small offset absorbs floating point error at frame edges.
    static func frame(at time: Double, frameRate: Double) -> Int {
        Int((time * frameRate + 0.0001).rounded(.down))
    }

    /// Non-drop `H:MM:SS:FF`.
    static func string(at time: Double, frameRate: Double) -> String {
        let total = frame(at: max(time, 0), frameRate: frameRate)
        let framesPerSecond = max(Int(frameRate.rounded()), 1)
        let seconds = total / framesPerSecond
        return String(format: "%d:%02d:%02d:%02d",
                      seconds / 3600, seconds / 60 % 60, seconds % 60, total % framesPerSecond)
    }
}
