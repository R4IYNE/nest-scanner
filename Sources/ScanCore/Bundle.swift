import Foundation

/// Checksum of a file, in lower case hex. The app gives CryptoKit's; the tests bring their own.
public typealias Checksum = (URL) throws -> String

public struct Manifest: Codable, Equatable, Sendable {
    public struct Room: Codable, Equatable, Sendable {
        public var id, dir: String
        public init(id: String, dir: String) { (self.id, self.dir) = (id, dir) }
    }

    public struct File: Codable, Equatable, Sendable {
        public var path: String
        public var bytes: Int
        public var sha256: String
        public init(path: String, bytes: Int, sha256: String) {
            (self.path, self.bytes, self.sha256) = (path, bytes, sha256)
        }
    }

    public static let format = 1
    public var format = Manifest.format
    public var visit, device: String
    public var rooms: [Room]
    public var files: [File]
}

/// What was marked by hand, in ARKit's axes.
public struct Mark: Codable, Equatable, Sendable {
    public var type, id: String
    public var answer: String?
    public var at, from, to: [Float]?
    public var axis: Int?
    /// When `at`, or `from` and `to`, were read: the PC moves them as it mends the frames of that moment.
    public var times: [Double]?

    public static func found(_ id: String, _ p: Vec3, time: Double) -> Mark {
        Mark(type: "blank", id: id, answer: "here", at: [p.x, p.y, p.z], times: [time])
    }

    public static func notHere(_ id: String) -> Mark { Mark(type: "blank", id: id, answer: "not_here") }

    public static func piece(_ id: String, axis: Int, _ a: Vec3, _ b: Vec3, times: [Double]) -> Mark {
        Mark(type: "piece", id: id, from: [a.x, a.y, a.z], to: [b.x, b.y, b.z], axis: axis, times: times)
    }
}

/// A door, window or opening RoomPlan found: its size, and its pose at its centre.
public struct Surface: Codable, Equatable, Sendable {
    public var kind: String
    public var size, pose: [Float]
    public init(kind: String, size: [Float], pose: [Float]) { (self.kind, self.size, self.pose) = (kind, size, pose) }

    /// False for one with a size or place that is not a number, which could be neither drawn nor written.
    public var isReal: Bool { (size + pose).allSatisfy(\.isFinite) }
}

/// One room's files, written as they come so that a crash loses nothing already kept.
public final class RoomWriter {
    public let id: String
    public let folder: URL
    public private(set) var frames = 0
    private let log: FileHandle
    private var missing: [String: String] = [:]

    static let unit = 0.0005  // m a step of the 16 bit depth: 32 m at most

    private struct Line: Encodable {
        var i: Int, t: Double, image: String?, depth: String, conf: String, size: [Int], K: [Float]
        var depth_size: [Int], depth_unit: Double, pose: [Float], extra: [String: Double]
    }

    /// Starting a room again throws its earlier attempt away.
    public init(visit: URL, id: String) throws {
        self.id = id
        folder = visit.appendingPathComponent(id)
        let fm = FileManager.default
        if fm.fileExists(atPath: folder.path) { try fm.removeItem(at: folder) }
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let path = folder.appendingPathComponent("frames.jsonl")
        try Data().write(to: path)
        log = try FileHandle(forWritingTo: path)
    }

    deinit { try? log.close() }

    /// `extra` is what the camera did (exposure, white balance), for judging colours later.
    public func add(time: Double, jpeg: Data?, lens: Lens, depth: DepthMap, pose: Pose, extra: [String: Double] = [:]) throws {
        let name = String(format: "%05d", frames)
        var steps = Data(capacity: depth.metres.count * 2)
        for z in depth.metres {
            let v = z.isFinite && z > 0 ? UInt16(min(65535, (Double(z) / Self.unit).rounded())) : 0
            steps.append(UInt8(v & 0xFF))
            steps.append(UInt8(v >> 8))
        }
        try steps.write(to: folder.appendingPathComponent("\(name).depth"))
        try Data(depth.confidence).write(to: folder.appendingPathComponent("\(name).conf"))
        if let jpeg { try jpeg.write(to: folder.appendingPathComponent("\(name).jpg")) }
        // the line goes in last: a frame without all its files is never listed
        let line = Line(i: frames, t: time, image: jpeg == nil ? nil : "\(name).jpg", depth: "\(name).depth", conf: "\(name).conf",
                        size: [lens.width, lens.height], K: [lens.fx, lens.fy, lens.cx, lens.cy],
                        depth_size: [depth.width, depth.height], depth_unit: Self.unit, pose: pose.columns, extra: extra)
        try log.write(contentsOf: JSONEncoder().encode(line) + Data("\n".utf8))
        frames += 1
    }

    public func save<T: Encodable>(_ value: T, as name: String) throws {
        let json = JSONEncoder()
        json.nonConformingFloatEncodingStrategy = .convertToString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        try json.encode(value).write(to: folder.appendingPathComponent(name), options: .atomic)
    }

    /// For what the PC can measure without: when it cannot be written, the room is kept and missing.json says why.
    public func aside(_ name: String, _ write: () throws -> Void) {
        do { try write() } catch { missing[name] = "\(error)" }
    }

    /// Marks the room whole; `finishedRooms` counts only these.
    public func finish(marks: [Mark], surfaces: [Surface]) throws {
        try log.synchronize()
        try save(marks, as: "marks.json")
        try save(surfaces, as: "surfaces.json")
        if !missing.isEmpty { try save(missing, as: "missing.json") }
        try save(["frames": frames], as: "room.json")
    }
}

public enum Visit {
    /// A name made of the date, that the PC and Windows both accept.
    public static func name(_ date: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB_POSIX")
        f.dateFormat = "yyyy-MM-dd-HHmmss"
        return f.string(from: date)
    }

    public static func finishedRooms(_ visit: URL) -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: visit.path)) ?? []
        return names.filter {
            FileManager.default.fileExists(atPath: visit.appendingPathComponent($0).appendingPathComponent("room.json").path)
        }.sorted()
    }

    /// Lists the finished rooms' files with their sizes and checksums, and writes it as manifest.json.
    @discardableResult
    public static func close(_ visit: URL, device: String, checksum: Checksum) throws -> Manifest {
        let rooms = finishedRooms(visit)
        var files: [Manifest.File] = []
        for room in rooms {
            let folder = visit.appendingPathComponent(room)
            for name in try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() {
                let url = folder.appendingPathComponent(name)
                files.append(.init(path: "\(room)/\(name)", bytes: try size(url), sha256: try checksum(url)))
            }
        }
        let m = Manifest(visit: visit.lastPathComponent, device: device, rooms: rooms.map { .init(id: $0, dir: $0) }, files: files)
        try JSONEncoder().encode(m).write(to: visit.appendingPathComponent("manifest.json"), options: .atomic)
        return m
    }

    static func size(_ url: URL) throws -> Int {
        (try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue ?? 0
    }
}
