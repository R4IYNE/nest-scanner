import ARKit
import CryptoKit
import RoomPlan
import ScanCore

// Apple's types into ScanCore's.

extension Pose {
    init(_ m: simd_float4x4) {
        func xyz(_ c: SIMD4<Float>) -> Vec3 { Vec3(c.x, c.y, c.z) }
        self.init(right: xyz(m.columns.0), up: xyz(m.columns.1), back: xyz(m.columns.2), at: xyz(m.columns.3))
    }
}

extension Lens {
    init(_ c: ARCamera) {
        let k = c.intrinsics
        self.init(fx: k.columns.0.x, fy: k.columns.1.y, cx: k.columns.2.x, cy: k.columns.2.y,
                  width: Int(c.imageResolution.width), height: Int(c.imageResolution.height))
    }
}

extension DepthMap {
    /// Copies the reading out: ARKit stops sending frames if the app holds on to them.
    init?(_ d: ARDepthData) {
        guard let sure = d.confidenceMap else { return nil }
        let w = CVPixelBufferGetWidth(d.depthMap), h = CVPixelBufferGetHeight(d.depthMap)
        let metres = Self.copy(d.depthMap, of: Float.self), confidence = Self.copy(sure, of: UInt8.self)
        guard metres.count == w * h, confidence.count == w * h else { return nil }
        self.init(width: w, height: h, metres: metres, confidence: confidence)
    }

    private static func copy<T>(_ b: CVPixelBuffer, of: T.Type) -> [T] {
        CVPixelBufferLockBaseAddress(b, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(b) else { return [] }
        let w = CVPixelBufferGetWidth(b), row = CVPixelBufferGetBytesPerRow(b)
        var out: [T] = []
        out.reserveCapacity(w * CVPixelBufferGetHeight(b))
        for y in 0 ..< CVPixelBufferGetHeight(b) {
            out.append(contentsOf: UnsafeBufferPointer(start: (base + y * row).assumingMemoryBound(to: T.self), count: w))
        }
        return out
    }
}

extension MeshFile {
    mutating func add(_ a: ARMeshAnchor) {
        let g = a.geometry, pose = Pose(a.transform)
        guard g.faces.bytesPerIndex == 4, g.faces.indexCountPerPrimitive == 3 else { return }
        let v = g.vertices.buffer.contents() + g.vertices.offset
        let points = (0 ..< g.vertices.count).map { i -> Vec3 in
            let p = (v + i * g.vertices.stride).assumingMemoryBound(to: Float.self)
            return pose.world(Vec3(p[0], p[1], p[2]))
        }
        let corners = Array(UnsafeBufferPointer(start: g.faces.buffer.contents().assumingMemoryBound(to: UInt32.self),
                                                count: g.faces.count * 3))
        var kinds = [UInt8](repeating: 0, count: g.faces.count)
        if let c = g.classification {
            let k = c.buffer.contents() + c.offset
            for i in 0 ..< min(c.count, kinds.count) { kinds[i] = (k + i * c.stride).load(as: UInt8.self) }
        }
        add(points: points, corners: corners, kinds: kinds)
    }
}

extension CapturedRoom {
    /// Everything flat it found, by kind, in ScanCore's form.
    var flat: [ScanCore.Surface] {
        func all(_ list: [CapturedRoom.Surface], _ kind: String) -> [ScanCore.Surface] {
            list.map { ScanCore.Surface(kind: kind, size: [$0.dimensions.x, $0.dimensions.y], pose: Pose($0.transform).columns) }
        }
        return (all(walls, "wall") + all(doors, "door") + all(windows, "window") + all(openings, "opening")).filter(\.isReal)
    }
}

func checksum(_ url: URL) throws -> String {
    let file = try FileHandle(forReadingFrom: url)
    defer { try? file.close() }
    var sum = CryptoKit.SHA256()
    while let part = try file.read(upToCount: 1 << 20), !part.isEmpty { sum.update(data: part) }
    return sum.finalize().map { String(format: "%02x", $0) }.joined()
}
