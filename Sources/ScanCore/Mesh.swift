import Foundation

/// The room's mesh as a binary PLY file, each face with the kind of surface ARKit took it for.
public struct MeshFile {
    private var points = Data()
    private var faces = Data()
    public private(set) var pointCount = 0
    public private(set) var faceCount = 0

    public init() {}

    /// One anchor's mesh: `corners` holds three numbers a face, `kinds` one a face.
    public mutating func add(points p: [Vec3], corners: [UInt32], kinds: [UInt8]) {
        precondition(corners.count == kinds.count * 3)
        let base = UInt32(pointCount)
        for v in p { for n in [v.x, v.y, v.z] { append(n.bitPattern, to: &points) } }
        for (i, kind) in kinds.enumerated() {
            faces.append(3)
            for c in corners[(i * 3) ..< (i * 3 + 3)] { append(base + c, to: &faces) }
            faces.append(kind)
        }
        pointCount += p.count
        faceCount += kinds.count
    }

    private func append(_ v: UInt32, to d: inout Data) {
        withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) }
    }

    public var data: Data {
        let head = """
        ply
        format binary_little_endian 1.0
        element vertex \(pointCount)
        property float x
        property float y
        property float z
        element face \(faceCount)
        property list uchar uint vertex_indices
        property uchar kind
        end_header

        """
        return Data(head.utf8) + points + faces
    }
}
