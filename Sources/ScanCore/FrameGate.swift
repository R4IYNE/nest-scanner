import Foundation

/// Which camera frames are worth keeping: steady ones, from places and directions not yet kept.
public struct FrameGate: Sendable {
    public enum Answer: Equatable, Sendable { case keep, same, tooFast, tooDark, lost }

    // Two scans of one real room, cut down to the third of their frames these keep (from 0.15 m and 10 degrees), still
    // measured the same: walls to about 2 cm, doorways to 4. Its walls and ceiling had no more gaps; one floor had some.
    public var step: Float = 0.3  // m moved since the last kept frame
    public var turn: Float = 25 * .pi / 180
    public var fastest: Float = 0.7  // m/s, over which the picture smears
    public var fastestTurn: Float = 60 * .pi / 180
    public var darkest: Float = 100  // ARKit's ambient estimate, about 1000 in a well lit room

    private var kept: Pose?
    private var last: (pose: Pose, time: Double)?

    public init() {}

    /// Call for every frame looked at, kept or not: speed comes from one to the next.
    public mutating func ask(_ pose: Pose, time: Double, light: Float?, tracking: Bool) -> Answer {
        guard tracking else {
            last = nil
            return .lost
        }
        defer { last = (pose, time) }
        guard let before = last, time > before.time, time - before.time < 1 else { return .same }
        let dt = Float(time - before.time)
        if length(pose.at - before.pose.at) / dt > fastest || pose.turned(from: before.pose) / dt > fastestTurn {
            return .tooFast
        }
        if let light, light < darkest { return .tooDark }
        if let k = kept, length(pose.at - k.at) < step, pose.turned(from: k) < turn { return .same }
        kept = pose
        return .keep
    }
}
