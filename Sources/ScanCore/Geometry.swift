import Foundation

public typealias Vec3 = SIMD3<Float>

// not public: the app has Apple's own under these names
func dot(_ a: Vec3, _ b: Vec3) -> Float { (a * b).sum() }
func length(_ a: Vec3) -> Float { dot(a, a).squareRoot() }

/// Where something stands: a right-handed frame, in ARKit's world (metres, y up).
public struct Pose: Equatable, Sendable {
    public var right, up, back, at: Vec3

    public init(right: Vec3, up: Vec3, back: Vec3, at: Vec3) {
        (self.right, self.up, self.back, self.at) = (right, up, back, at)
    }

    /// 16 numbers by column, as ARKit keeps them.
    public init(columns c: [Float]) {
        precondition(c.count == 16)
        self.init(right: Vec3(c[0], c[1], c[2]), up: Vec3(c[4], c[5], c[6]),
                  back: Vec3(c[8], c[9], c[10]), at: Vec3(c[12], c[13], c[14]))
    }

    public var columns: [Float] {
        [right.x, right.y, right.z, 0, up.x, up.y, up.z, 0, back.x, back.y, back.z, 0, at.x, at.y, at.z, 1]
    }

    public func world(_ p: Vec3) -> Vec3 { at + right * p.x + up * p.y + back * p.z }

    /// The angle between two frames, in radians.
    public func turned(from o: Pose) -> Float {
        let trace = dot(right, o.right) + dot(up, o.up) + dot(back, o.back)
        return acosf(max(-1, min(1, (trace - 1) / 2)))
    }
}

/// A camera's focal lengths and centre, in pixels of a picture `width` across.
public struct Lens: Equatable, Sendable {
    public var fx, fy, cx, cy: Float
    public var width, height: Int

    public init(fx: Float, fy: Float, cx: Float, cy: Float, width: Int, height: Int) {
        (self.fx, self.fy, self.cx, self.cy, self.width, self.height) = (fx, fy, cx, cy, width, height)
    }

    public func scaled(to w: Int, _ h: Int) -> Lens {
        let sx = Float(w) / Float(width), sy = Float(h) / Float(height)
        return Lens(fx: fx * sx, fy: fy * sy, cx: cx * sx, cy: cy * sy, width: w, height: h)
    }

    /// The point `z` metres ahead of the camera that is drawn at this pixel's middle.
    public func point(_ x: Int, _ y: Int, _ z: Float) -> Vec3 {
        Vec3((Float(x) + 0.5 - cx) / fx * z, -(Float(y) + 0.5 - cy) / fy * z, -z)
    }
}

/// One reading of the depth sensor: metres, 0 for none; confidence 0 to 2.
public struct DepthMap: Sendable {
    public let width, height: Int
    public let metres: [Float]
    public let confidence: [UInt8]

    public init(width: Int, height: Int, metres: [Float], confidence: [UInt8]) {
        precondition(metres.count == width * height && confidence.count == width * height)
        (self.width, self.height, self.metres, self.confidence) = (width, height, metres, confidence)
    }

    /// The middle of the confident readings in a small window at the picture's centre, for marking what is aimed at.
    public func centre(window: Int = 5) -> Float? {
        var got: [Float] = []
        for y in (height - window) / 2 ..< (height + window) / 2 {
            for x in (width - window) / 2 ..< (width + window) / 2 {
                let i = y * width + x
                if confidence[i] == 2, metres[i].isFinite, metres[i] > 0 { got.append(metres[i]) }
            }
        }
        guard got.count * 2 >= window * window else { return nil }
        got.sort()
        // the window straddles an edge: the middle would be neither the thing nor what is behind it
        guard got[got.count - 1] - got[0] < 0.10 else { return nil }
        return got[got.count / 2]
    }

    /// Confident readings as world points, every `step` pixels, none further than `range`.
    public func points(lens: Lens, pose: Pose, step: Int = 6, range: Float = 4.5) -> [Vec3] {
        let l = lens.scaled(to: width, height)
        var out: [Vec3] = []
        for y in stride(from: step / 2, to: height, by: step) {
            for x in stride(from: step / 2, to: width, by: step) {
                let i = y * width + x, z = metres[i]
                if confidence[i] == 2, z.isFinite, z > 0.2, z < range { out.append(pose.world(l.point(x, y, z))) }
            }
        }
        return out
    }
}
