import Foundation

/// A wall, floor or ceiling as RoomPlan has it: a flat rectangle standing at its centre, `right` across and `up` up.
public struct Panel: Equatable, Sendable {
    public var pose: Pose
    public var width, height: Float

    public init(pose: Pose, width: Float, height: Float) {
        (self.pose, self.width, self.height) = (pose, width, height)
    }

    public func at(_ x: Float, _ y: Float) -> Vec3 { pose.at + pose.right * x + pose.up * y }

    /// The middles of its cells, a list for each column from left to right.
    func columns(_ cell: Float) -> [[Vec3]] {
        let nx = max(1, Int((width / cell).rounded())), ny = max(1, Int((height / cell).rounded()))
        return (0 ..< nx).map { i in
            (0 ..< ny).map { j in
                at(width * ((Float(i) + 0.5) / Float(nx) - 0.5), height * ((Float(j) + 0.5) / Float(ny) - 0.5))
            }
        }
    }
}

public struct Corner: Equatable, Sendable {
    public var at: Vec3  // half way up
    public var height: Float
    public var locked: Bool
}

/// What the progress bars show: real readings only, never time.
public struct RoomProgress: Equatable, Sendable {
    public var walls: Float = 0
    public var floor: Float = 0
    public var ceiling: Float = 0
    public var corners: [Corner] = []
    public var hasWalls = false

    public init() {}

    public var locked: Int { corners.filter(\.locked).count }
    public var whole: Float {
        guard hasWalls else { return 0 }
        let c = corners.isEmpty ? 0 : Float(locked) / Float(corners.count)
        return 0.4 * walls + 0.2 * floor + 0.2 * ceiling + 0.2 * c
    }
}

/// Remembers which small cubes of the room the depth sensor has read. RoomPlan keeps moving its walls, so progress is
/// worked out afresh from the cubes each time instead of being kept on the walls.
public struct Coverage: Sendable {
    struct Cube: Hashable, Sendable { var x, y, z: Int32 }

    // with its neighbours a reading counts for 6 to 12 cm around: less than half a cell, so one wall cannot lock a corner
    static let size: Float = 0.06
    static let cell: Float = 0.25
    private var seen: Set<Cube> = []
    private var done: [Vec3] = []  // corners read so far

    public init() {}

    public var isEmpty: Bool { seen.isEmpty }

    static func cube(_ p: Vec3) -> Cube {
        Cube(x: Int32((p.x / size).rounded(.down)), y: Int32((p.y / size).rounded(.down)), z: Int32((p.z / size).rounded(.down)))
    }

    public mutating func add(_ points: [Vec3]) {
        for p in points { seen.insert(Self.cube(p)) }
    }

    func has(_ p: Vec3) -> Bool {
        let c = Self.cube(p)
        for dx: Int32 in -1 ... 1 { for dy: Int32 in -1 ... 1 { for dz: Int32 in -1 ... 1 {
            if seen.contains(Cube(x: c.x + dx, y: c.y + dy, z: c.z + dz)) { return true }
        } } }
        return false
    }

    func share(_ cells: [Vec3]) -> Float {
        cells.isEmpty ? 0 : Float(cells.filter(has).count) / Float(cells.count)
    }

    public func progress(walls: [Panel]) -> RoomProgress {
        var out = RoomProgress()
        guard !walls.isEmpty else { return out }
        out.hasWalls = true
        out.walls = share(walls.flatMap { $0.columns(Self.cell).flatMap { $0 } })

        let low = walls.map { $0.pose.at.y - $0.height / 2 }.min()!
        let high = walls.map { $0.pose.at.y + $0.height / 2 }.max()!
        let inside = Self.inside(walls)
        out.floor = share(inside.map { Vec3($0.x, low, $0.y) })
        out.ceiling = share(inside.map { Vec3($0.x, high, $0.y) })

        for (i, a) in walls.enumerated() {
            for b in walls[(i + 1)...] where abs(dot(a.pose.right, b.pose.right)) < 0.95 {
                for (sa, sb) in [(-1, -1), (-1, 1), (1, -1), (1, 1)] as [(Float, Float)] {
                    let p = a.at(sa * a.width / 2, 0), q = b.at(sb * b.width / 2, 0)
                    let gap = Vec3(p.x - q.x, 0, p.z - q.z)
                    guard length(gap) < 0.25 else { continue }
                    let ca = a.columns(Self.cell), cb = b.columns(Self.cell)
                    let ends = (sa < 0 ? ca.first! : ca.last!, sb < 0 ? cb.first! : cb.last!)
                    // both walls read, most of the way up, right where they meet
                    let locked = share(ends.0) >= 0.6 && share(ends.1) >= 0.6
                    out.corners.append(Corner(at: (p + q) / 2, height: min(a.height, b.height), locked: locked))
                }
            }
        }
        return out
    }

    /// A corner once read stays read, though RoomPlan goes on moving its walls about.
    public mutating func hold(_ p: RoomProgress) -> RoomProgress {
        var p = p
        for i in p.corners.indices {
            let c = p.corners[i].at
            let known = done.contains { length(Vec3($0.x - c.x, 0, $0.z - c.z)) < Self.cell }
            if p.corners[i].locked, !known { done.append(c) }
            p.corners[i].locked = p.corners[i].locked || known
        }
        return p
    }

    /// Points on the floor (x, z) a cell apart with the walls around them: a ray each way meets a wall both ways.
    static func inside(_ walls: [Panel]) -> [SIMD2<Float>] {
        let ends = walls.map { ($0.at(-$0.width / 2, 0), $0.at($0.width / 2, 0)) }
        let xs = ends.flatMap { [$0.0.x, $0.1.x] }, zs = ends.flatMap { [$0.0.z, $0.1.z] }
        var out: [SIMD2<Float>] = []
        for x in stride(from: xs.min()! + cell / 2, to: xs.max()!, by: cell) {
            for z in stride(from: zs.min()! + cell / 2, to: zs.max()!, by: cell) {
                var left = false, right = false, near = false, far = false
                for (a, b) in ends {
                    if (a.z > z) != (b.z > z) {
                        if a.x + (z - a.z) / (b.z - a.z) * (b.x - a.x) > x { right = true } else { left = true }
                    }
                    if (a.x > x) != (b.x > x) {
                        if a.z + (x - a.x) / (b.x - a.x) * (b.z - a.z) > z { far = true } else { near = true }
                    }
                }
                if left && right && near && far { out.append(SIMD2(x, z)) }
            }
        }
        return out
    }
}
