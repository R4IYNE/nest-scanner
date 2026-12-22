import ARKit
import CoreImage
import RoomPlan
import ScanCore

/// Everything that takes time while scanning: writing files and working out coverage. Only ever used on its own queue.
final class Recorder: @unchecked Sendable {
    private let queue = DispatchQueue(label: "recorder", qos: .userInitiated)
    private let pictures = CIContext()
    private var writer: RoomWriter?
    private var coverage = Coverage()

    /// Runs on the queue; the answer comes back on the main one.
    private func run<T>(_ job: @escaping () throws -> T, then: @escaping @MainActor (Result<T, Error>) -> Void) {
        queue.async {
            let r = Result { try autoreleasepool { try job() } }
            DispatchQueue.main.async { MainActor.assumeIsolated { then(r) } }
        }
    }

    func start(visit: URL, room: String, then: @escaping @MainActor (Result<Void, Error>) -> Void) {
        run({
            self.coverage = Coverage()
            self.writer = nil
            self.writer = try RoomWriter(visit: visit, id: room)
        }, then: then)
    }

    struct Shot {
        var time: Double
        var picture: CVPixelBuffer?  // only for a frame to be kept
        var lens: Lens
        var depth: DepthMap
        var pose: Pose
        var extra: [String: Double]
    }

    /// Counts what the frame shows and, when it carries a picture, keeps it. Answers how many frames are kept.
    func take(_ s: Shot, then: @escaping @MainActor (Result<Int, Error>) -> Void) {
        run({
            self.coverage.add(s.depth.points(lens: s.lens, pose: s.pose))
            guard let w = self.writer else { return 0 }
            if let picture = s.picture {
                let image = CIImage(cvPixelBuffer: picture)
                let quality = CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String)
                let jpeg = self.pictures.jpegRepresentation(of: image, colorSpace: CGColorSpace(name: CGColorSpace.displayP3)!,
                                                            options: [quality: 0.9])
                try w.add(time: s.time, jpeg: jpeg, lens: s.lens, depth: s.depth, pose: s.pose, extra: s.extra)
            }
            return w.frames
        }, then: then)
    }

    func progress(walls: [Panel], then: @escaping @MainActor (Result<RoomProgress, Error>) -> Void) {
        run({ self.coverage.hold(self.coverage.progress(walls: walls)) }, then: then)
    }

    struct Ending {
        var room: CapturedRoom?
        var raw: CapturedRoomData?
        var mesh: [ARMeshAnchor]
        var map: ARWorldMap?
        var marks: [Mark]
        var home: String
    }

    func finish(_ e: Ending, mapFile: URL, then: @escaping @MainActor (Result<RoomShape, Error>) -> Void) {
        run({
            guard let w = self.writer else { throw CocoaError(.fileNoSuchFile) }
            let flat = e.room?.flat ?? []
            try w.save(["home": e.home], as: "home.json")
            // none of these may cost the room: the PC measures from the frames
            if let room = e.room { w.aside("roomplan.json") { try w.save(room, as: "roomplan.json") } }
            if let raw = e.raw { w.aside("roomplan-raw.json") { try w.save(raw, as: "roomplan-raw.json") } }
            w.aside("mesh.ply") {
                var mesh = MeshFile()
                for a in e.mesh { mesh.add(a) }
                try mesh.data.write(to: w.folder.appendingPathComponent("mesh.ply"))
            }
            if let map = e.map {
                w.aside("world map") {
                    let data = try NSKeyedArchiver.archivedData(withRootObject: map, requiringSecureCoding: true)
                    try data.write(to: mapFile, options: .atomic)
                }
            }
            let whole = self.coverage.hold(self.coverage.progress(walls: flat.filter { $0.kind == "wall" }.map(\.panel))).whole
            // last: this is what makes the room count as finished
            try w.finish(marks: e.marks, surfaces: flat.filter { $0.kind != "wall" })
            self.writer = nil
            return RoomShape(home: e.home, surfaces: flat, whole: whole)
        }, then: then)
    }

    func drop() { queue.async { self.writer = nil } }
}
