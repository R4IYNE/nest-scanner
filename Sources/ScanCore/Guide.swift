import Foundation

/// The one line under the bars: what is going wrong now, or else what to do next.
public struct Advice: Equatable, Sendable {
    public var text: String
    public var warning: Bool

    public init(_ text: String, warning: Bool = false) { (self.text, self.warning) = (text, warning) }

    static func warn(_ text: String) -> Advice { Advice(text, warning: true) }

    public static func trouble(_ a: FrameGate.Answer) -> Advice? {
        switch a {
        case .keep, .same: return nil
        case .lost: return warn("Lost my place. Point back at something already scanned")
        case .tooDark: return warn("Too dark to see. Put the lights on")
        case .tooFast: return warn("Slow down")
        }
    }

    public static func next(_ p: RoomProgress) -> Advice {
        if !p.hasWalls { return Advice("Point at a wall and walk slowly along it") }
        if p.walls < 0.85 { return Advice("Keep following the walls, top to bottom") }
        if p.ceiling < 0.8 { return Advice("Tilt up and sweep the ceiling") }
        if p.floor < 0.7 { return Advice("Tilt down and sweep the floor") }
        let left = p.corners.count - p.locked
        if left > 0 { return Advice("\(left) \(left == 1 ? "corner" : "corners") left: stand back and look into \(left == 1 ? "it" : "each")") }
        return Advice("All covered. Finish when you like")
    }
}

/// A scanned room as the app remembers it, for the hologram and the list.
public struct RoomShape: Codable, Equatable, Sendable {
    /// Rooms scanned in one unbroken session share a coordinate frame, and only those can be drawn together.
    public var home: String
    /// Kinds wall, door, window and opening.
    public var surfaces: [Surface]
    public var whole: Float
    public var sent = false

    public init(home: String, surfaces: [Surface], whole: Float) { (self.home, self.surfaces, self.whole) = (home, surfaces, whole) }
}

extension Surface {
    public var panel: Panel { Panel(pose: Pose(columns: pose), width: size[0], height: size[1]) }
}

extension Panel {
    /// Its four edges, each running up or level, for drawing.
    public var edges: [(Vec3, Vec3)] {
        let (w, h) = (width / 2, height / 2)
        return [(at(-w, -h), at(-w, h)), (at(w, -h), at(w, h)), (at(-w, -h), at(w, -h)), (at(-w, h), at(w, h))]
    }
}

extension DepthMap {
    /// The point in the world the middle of the picture is on, or nil where the sensor is not sure of it.
    public func aimed(lens: Lens, pose: Pose) -> Vec3? {
        guard let z = centre() else { return nil }
        let l = lens.scaled(to: width, height)
        return pose.world(l.point(width / 2, height / 2, z))
    }
}
