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
        case .tooFast: return warn("Slow down. Nothing is kept at this speed")
        }
    }

    public static func next(_ p: RoomProgress) -> Advice {
        if !p.hasWalls { return Advice("Point at a wall and walk slowly along it") }
        if p.walls < 0.85 { return Advice("Keep following the walls, top to bottom") }
        if p.ceiling < 0.8 { return Advice("Tilt up and sweep the ceiling") }
        if p.floor < 0.7 { return Advice("Tilt down and sweep the floor") }
        let left = p.corners.count - p.locked
        if left > 0 {
            let (corners, each, any) = left == 1 ? ("corner", "it", "it if it is") : ("corners", "each", "any")
            return Advice("\(left) \(corners) left: step back and turn slowly to \(each). Skip \(any) behind furniture")
        }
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

/// RoomPlan shifts its lines several times a second. This holds each still until it has really moved, and tells those it
/// has stopped changing from those it is still guessing at.
public struct Steady: Sendable {
    static let same: Float = 0.04  // m
    static let wait = 1.5  // s
    private var held: [(surface: Surface, since: Double)] = []

    public init() {}

    public var surfaces: [Surface] { held.map(\.surface) }

    public mutating func take(_ now: [Surface], time: Double) {
        var left = held
        held = now.map { s in
            guard let i = left.firstIndex(where: { Self.alike($0.surface, s) }) else { return (s, time) }
            return left.remove(at: i)
        }
    }

    public func lines(time: Double) -> [(surface: Surface, settled: Bool)] {
        held.map { ($0.surface, time - $0.since >= Self.wait) }
    }

    private static func alike(_ a: Surface, _ b: Surface) -> Bool {
        let (p, q) = (a.panel, b.panel)
        func apart(_ side: Float) -> Float {
            length(p.at(side * p.width / 2, side * p.height / 2) - q.at(side * q.width / 2, side * q.height / 2))
        }
        return a.kind == b.kind && apart(-1) < same && apart(1) < same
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
