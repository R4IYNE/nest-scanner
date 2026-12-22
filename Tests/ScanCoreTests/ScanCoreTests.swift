import Foundation
import XCTest
@testable import ScanCore

func looking(_ yaw: Float, at: Vec3 = Vec3(0, 1.4, 0)) -> Pose {
    let ahead = Vec3(cosf(yaw), 0, sinf(yaw))
    return Pose(right: Vec3(-ahead.z, 0, ahead.x), up: Vec3(0, 1, 0), back: -ahead, at: at)
}

final class GeometryTests: XCTestCase {
    func testPoseColumnsRoundTrip() {
        let p = looking(0.7, at: Vec3(1, 2, 3))
        XCTAssertEqual(Pose(columns: p.columns), p)
        XCTAssertEqual(p.columns[12], 1)
    }

    func testTurn() {
        XCTAssertEqual(looking(0.5).turned(from: looking(0.2)), 0.3, accuracy: 0.001)
    }

    func testCentreRefusesAnEdge() {
        var z = [Float](repeating: 1, count: 100)
        let sure = [UInt8](repeating: 2, count: 100)
        XCTAssertEqual(DepthMap(width: 10, height: 10, metres: z, confidence: sure).centre(), 1)
        for i in 0 ..< 100 where i % 10 >= 5 { z[i] = 2 }
        XCTAssertNil(DepthMap(width: 10, height: 10, metres: z, confidence: sure).centre())
        XCTAssertNil(DepthMap(width: 10, height: 10, metres: z, confidence: [UInt8](repeating: 1, count: 100)).centre())
    }
}

final class FrameGateTests: XCTestCase {
    func testKeepsNewViewsAndSaysWhyNot() {
        var g = FrameGate()
        XCTAssertEqual(g.ask(looking(0), time: 0, light: 900, tracking: true), .same)  // no speed known yet
        XCTAssertEqual(g.ask(looking(0), time: 0.1, light: 900, tracking: true), .keep)
        XCTAssertEqual(g.ask(looking(0.01), time: 0.2, light: 900, tracking: true), .same)
        XCTAssertEqual(g.ask(looking(0.05), time: 0.3, light: 900, tracking: true), .same)
        XCTAssertEqual(g.ask(looking(0.5), time: 0.4, light: 900, tracking: true), .tooFast)
        XCTAssertEqual(g.ask(looking(0.5), time: 0.5, light: 20, tracking: true), .tooDark)
        XCTAssertEqual(g.ask(looking(0.5), time: 0.6, light: 900, tracking: true), .keep)
        XCTAssertEqual(g.ask(looking(0.5), time: 0.7, light: 900, tracking: false), .lost)
        XCTAssertEqual(g.ask(looking(3), time: 0.8, light: 900, tracking: true), .same)  // a jump after losing its place
    }
}

extension FrameGateTests {
    /// A slow turn on the spot and a walk across the room: a dozen photos or so for each, not one a step.
    func testARoomTakesTensOfPhotosNotHundreds() {
        var g = FrameGate(), kept = 0
        for i in 0 ..< 200 {  // once round in 20 seconds
            if g.ask(looking(Float(i) * 2 * .pi / 200), time: Double(i) / 10, light: 900, tracking: true) == .keep { kept += 1 }
        }
        XCTAssertTrue((13 ... 15).contains(kept), "\(kept)")
        g = FrameGate()
        kept = 0
        for i in 0 ..< 100 {  // 4 m in 10 seconds
            let at = Vec3(Float(i) * 0.04, 1.4, 0)
            if g.ask(looking(0, at: at), time: Double(i) / 10, light: 900, tracking: true) == .keep { kept += 1 }
        }
        XCTAssertTrue((12 ... 14).contains(kept), "\(kept)")
    }
}

final class CoverageTests: XCTestCase {
    /// A room 4 x 3 x 2.4 m.
    let walls: [Panel] = {
        func wall(_ x: Float, _ z: Float, _ along: Vec3, _ w: Float) -> Panel {
            Panel(pose: Pose(right: along, up: Vec3(0, 1, 0), back: Vec3(-along.z, 0, along.x), at: Vec3(x, 1.2, z)), width: w, height: 2.4)
        }
        return [wall(2, 0, Vec3(1, 0, 0), 4), wall(2, 3, Vec3(1, 0, 0), 4), wall(0, 1.5, Vec3(0, 0, 1), 3), wall(4, 1.5, Vec3(0, 0, 1), 3)]
    }()

    func points(on p: Panel) -> [Vec3] {
        stride(from: -p.width / 2, through: p.width / 2, by: 0.1).flatMap { x in
            stride(from: -p.height / 2, through: p.height / 2, by: 0.1).map { p.at(x, $0) }
        }
    }

    func testNothingReadIsNothing() {
        XCTAssertEqual(Coverage().progress(walls: []).whole, 0)
        let p = Coverage().progress(walls: walls)
        XCTAssertEqual(p.whole, 0)
        XCTAssertEqual(p.corners.count, 4)
    }

    func testOneWallReadLocksNoCorner() {
        var c = Coverage()
        c.add(points(on: walls[0]))
        let p = c.progress(walls: walls)
        XCTAssertEqual(p.walls, 4.0 / 14, accuracy: 0.05)
        XCTAssertEqual(p.locked, 0)
        XCTAssertLessThan(p.floor, 0.15)
    }

    func testACornerLocksWhenBothItsWallsAreRead() {
        var c = Coverage()
        c.add(points(on: walls[0]) + points(on: walls[2]))
        XCTAssertEqual(c.progress(walls: walls).locked, 1)
    }

    func testACornerOnceReadStaysReadWhileItsWallsMove() {
        var c = Coverage()
        c.add(points(on: walls[0]) + points(on: walls[2]))
        XCTAssertEqual(c.hold(c.progress(walls: walls)).locked, 1)
        var moved = walls
        for i in moved.indices { moved[i].pose.at += Vec3(0.17, 0, 0.17) }  // out of reach of what was read
        XCTAssertEqual(c.progress(walls: moved).locked, 0)
        XCTAssertEqual(c.hold(c.progress(walls: moved)).locked, 1)
    }

    func testAWholeRoomIsWhole() {
        var c = Coverage()
        for w in walls { c.add(points(on: w)) }
        for x in stride(from: Float(0), through: 4, by: 0.1) {
            for z in stride(from: Float(0), through: 3, by: 0.1) { c.add([Vec3(x, 0, z), Vec3(x, 2.4, z)]) }
        }
        XCTAssertEqual(c.progress(walls: walls).whole, 1, accuracy: 0.001)
    }

    func testTheFloorOfAnLShapedRoomStopsAtItsWalls() {
        func wall(_ ax: Float, _ az: Float, _ bx: Float, _ bz: Float) -> Panel {
            let d = Vec3(bx - ax, 0, bz - az), w = length(d), r = d / w
            return Panel(pose: Pose(right: r, up: Vec3(0, 1, 0), back: Vec3(-r.z, 0, r.x), at: Vec3((ax + bx) / 2, 1.2, (az + bz) / 2)),
                         width: w, height: 2.4)
        }
        let l = [wall(0, 0, 4, 0), wall(4, 0, 4, 2), wall(4, 2, 2, 2), wall(2, 2, 2, 4), wall(2, 4, 0, 4), wall(0, 4, 0, 0)]
        XCTAssertEqual(Float(Coverage.inside(l).count) * 0.0625, 12, accuracy: 0.5)
    }
}

final class BundleTests: XCTestCase {
    var home = URL(fileURLWithPath: NSTemporaryDirectory())

    override func setUpWithError() throws {
        home = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: home) }

    let lens = Lens(fx: 8, fy: 8, cx: 4, cy: 4, width: 8, height: 8)
    let map = DepthMap(width: 2, height: 2, metres: [1, .nan, 2.5, 100], confidence: [2, 0, 1, 2])

    func testKnownChecksums() {
        XCTAssertEqual(SHA256.hex(Data()), "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        XCTAssertEqual(SHA256.hex(Data("abc".utf8)), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        XCTAssertEqual(SHA256.hex(Data(repeating: 97, count: 1_000)), "41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3")
    }

    func testDepthIsWrittenInHalfMillimetresAndNoReadingAsNothing() throws {
        let r = try RoomWriter(visit: home, id: "a")
        try r.add(time: 0, jpeg: Data([1]), lens: lens, depth: map, pose: looking(0))
        let d = [UInt8](try Data(contentsOf: home.appendingPathComponent("a/00000.depth")))
        let got = stride(from: 0, to: 8, by: 2).map { Int(d[$0]) + 256 * Int(d[$0 + 1]) }
        XCTAssertEqual(got, [2000, 0, 5000, 65535])
        XCTAssertEqual(r.frames, 1)
    }

    func testOnlyFinishedRoomsAreListed() throws {
        let a = try RoomWriter(visit: home, id: "a"), b = try RoomWriter(visit: home, id: "b")
        try a.add(time: 0, jpeg: nil, lens: lens, depth: map, pose: looking(0))
        try b.add(time: 0, jpeg: nil, lens: lens, depth: map, pose: looking(0))
        try a.finish(marks: [.found("x", Vec3(1, 2, 3), time: 4), .notHere("y")], surfaces: [])
        let m = try Visit.close(home, device: "t", checksum: SHA256.hex)
        XCTAssertEqual(m.rooms.map(\.id), ["a"])
        XCTAssertEqual(Set(m.files.map(\.path)), ["a/00000.conf", "a/00000.depth", "a/frames.jsonl", "a/marks.json", "a/room.json", "a/surfaces.json"])
    }

    func testAFileThatCannotBeWrittenDoesNotCostTheRoom() throws {
        let r = try RoomWriter(visit: home, id: "a")
        try r.add(time: 0, jpeg: nil, lens: lens, depth: map, pose: looking(0))
        try r.save([Float.nan, .infinity, 1], as: "odd.json")  // plain JSON refuses these
        r.aside("raw.json") { throw CocoaError(.fileWriteUnknown) }
        try r.finish(marks: [], surfaces: [])
        let files = try Visit.close(home, device: "t", checksum: SHA256.hex).files.map(\.path)
        XCTAssertTrue(files.contains("a/room.json") && files.contains("a/odd.json"))
        let why = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: home.appendingPathComponent("a/missing.json")))
        XCTAssertEqual(Array(why.keys), ["raw.json"])
        XCTAssertFalse(Surface(kind: "door", size: [1, .nan], pose: looking(0).columns).isReal)
    }

    func testARoomScannedAgainReplacesItself() throws {
        for _ in 0 ..< 2 {
            let r = try RoomWriter(visit: home, id: "a")
            try r.add(time: 0, jpeg: nil, lens: lens, depth: map, pose: looking(0))
            try r.finish(marks: [], surfaces: [])
        }
        let text = try String(contentsOf: home.appendingPathComponent("a/frames.jsonl"), encoding: .utf8)
        XCTAssertEqual(text.split(separator: "\n").count, 1)
    }

    func testMeshFileSaysWhatItHolds() {
        var m = MeshFile()
        m.add(points: [Vec3(0, 0, 0), Vec3(1, 0, 0), Vec3(0, 1, 0)], corners: [0, 1, 2], kinds: [1])
        m.add(points: [Vec3(0, 0, 0), Vec3(1, 0, 0), Vec3(0, 1, 0)], corners: [0, 1, 2], kinds: [2])
        let head = String(decoding: m.data.prefix(260), as: UTF8.self)
        XCTAssertTrue(head.contains("element vertex 6"))
        let body = m.data.count - (m.data.range(of: Data("end_header\n".utf8))!.upperBound)
        XCTAssertEqual(body, 6 * 12 + 2 * 14)
        XCTAssertEqual([UInt8](m.data.suffix(14))[1], 3)  // the second mesh's corners come after the first's
    }

    func testTheVisitNameIsOneThePCTakes() {
        XCTAssertNotNil(Visit.name().range(of: "^[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{6}$", options: .regularExpression))
    }
}

/// A PC that can lose an answer or spoil a file.
final class PretendPC: Wire, @unchecked Sendable {
    var files: [String: Data] = [:]
    var manifest: Manifest?
    var loseAnswerOnce = false
    var spoilOnce: String?
    var alwaysSpoil = false
    var puts = 0

    func json(_ s: String) -> (status: Int, data: Data) { (200, Data(s.utf8)) }

    func ask(_ method: String, _ path: String, body: Data?) async throws -> (status: Int, data: Data) {
        if method == "PUT" {
            puts += 1
            let u = URLComponents(string: path)!
            let name = String(u.path.dropFirst("/visits/v/files/".count)), at = Int(u.queryItems![0].value!)!
            let have = files[name]?.count ?? 0
            if at != have { return (409, Data("{\"have\":\(have)}".utf8)) }
            var b = body!
            if alwaysSpoil || spoilOnce == name { b = Data(repeating: 0, count: b.count); spoilOnce = nil }
            files[name, default: Data()].append(b)
            // the answer is lost, so the phone sends the same part again
            if loseAnswerOnce { loseAnswerOnce = false; return (409, Data("{\"have\":\(files[name]!.count)}".utf8)) }
            return json("{\"have\":\(files[name]!.count)}")
        }
        if path.hasSuffix("/finish") {
            let bad = manifest!.files.filter { SHA256.hex(files[$0.path] ?? Data()) != $0.sha256 || files[$0.path] == nil }.map(\.path)
            for b in bad { files[b] = nil }
            return json("{\"ok\":\(bad.isEmpty),\"bad\":[\(bad.map { "\"\($0)\"" }.joined(separator: ","))]}")
        }
        if path == "/pair" { return (403, Data("{\"error\":\"wrong code\"}".utf8)) }
        manifest = try JSONDecoder().decode(Manifest.self, from: body!)
        let have = files.map { "\"\($0.key)\":\($0.value.count)" }.joined(separator: ",")
        return json("{\"done\":false,\"have\":{\(have)}}")
    }
}

final class SenderTests: XCTestCase {
    var home = URL(fileURLWithPath: NSTemporaryDirectory())

    override func setUpWithError() throws {
        home = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString).appendingPathComponent("v")
        let r = try RoomWriter(visit: home, id: "a")
        try r.add(time: 0, jpeg: Data((0 ..< 5000).map { UInt8($0 % 251) }), lens: Lens(fx: 1, fy: 1, cx: 1, cy: 1, width: 2, height: 2),
                  depth: DepthMap(width: 1, height: 1, metres: [1], confidence: [2]), pose: looking(0))
        try r.finish(marks: [], surfaces: [])
        try Data().write(to: r.folder.appendingPathComponent("empty.bin"))
        try Visit.close(home, device: "t", checksum: SHA256.hex)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: home.deletingLastPathComponent()) }

    func arrived(_ pc: PretendPC) throws {
        XCTAssertEqual(pc.files["a/00000.jpg"], try Data(contentsOf: home.appendingPathComponent("a/00000.jpg")))
        XCTAssertEqual(pc.files["a/empty.bin"], Data())
        XCTAssertEqual(pc.files.count, pc.manifest!.files.count)
    }

    func testSendsEverythingInParts() async throws {
        let pc = PretendPC()
        try await Sender(wire: pc, piece: 700).send(home)
        try arrived(pc)
    }

    func testGoesOnFromWhatThePCHas() async throws {
        let pc = PretendPC()
        pc.files["a/00000.jpg"] = try Data(contentsOf: home.appendingPathComponent("a/00000.jpg")).prefix(4500)
        try await Sender(wire: pc, piece: 10_000).send(home)
        try arrived(pc)
    }

    func testALostAnswerIsNotSentTwice() async throws {
        let pc = PretendPC()
        pc.loseAnswerOnce = true
        try await Sender(wire: pc, piece: 700).send(home)
        try arrived(pc)
    }

    func testASpoiltFileIsSentAgain() async throws {
        let pc = PretendPC()
        pc.spoilOnce = "a/00000.jpg"
        try await Sender(wire: pc, piece: 10_000).send(home)
        try arrived(pc)
    }

    func testGivesUpAndSaysSoWhenItNeverArrivesWhole() async throws {
        let pc = PretendPC()
        pc.alwaysSpoil = true
        do {
            try await Sender(wire: pc, piece: 10_000).send(home)
            XCTFail("it said it had sent it")
        } catch let SendError.keepsFailing(files) {
            XCTAssertFalse(files.isEmpty)
        }
    }

    func testAWrongCodeIsSaidInWords() async throws {
        do {
            _ = try await Sender.pair(wire: PretendPC(), code: "1", device: "t")
            XCTFail("paired")
        } catch let e as SendError {
            XCTAssertEqual(e.errorDescription, "The PC said: wrong code.")
        }
    }

    func testThePlannerOpensOnlyAtASecureAddress() throws {
        func site(_ planner: String) throws -> String? {
            let list = #"{"rooms": [], "blanks": [], "pieces": []\#(planner)}"#
            return try JSONDecoder().decode(Tasks.self, from: Data(list.utf8)).site?.absoluteString
        }
        XCTAssertEqual(try site(#", "planner": "https://planner.example""#), "https://planner.example")
        XCTAssertNil(try site(#", "planner": "http://planner.example""#))
        XCTAssertNil(try site(#", "planner": "https://""#))
        XCTAssertNil(try site(""), "a PC that does not send one")
    }

    func testOnlyOtherSitesLeaveTheApp() {
        let site = URL(string: "https://planner.example")!
        for (link, out) in [("https://planner.example/flat?layout=1", false), ("https://shop.example/chair", true),
                            ("http://shop.example", true), ("https://planner.example.shop.example", true), ("about:blank", false)] {
            XCTAssertEqual(leaves(site, to: URL(string: link)!), out, link)
        }
    }

    func testAddresses() {
        XCTAssertNoThrow(try HTTPWire(address: " 192.168.1.20:8737 "))
        for bad in ["", "192.168.1.20", "http://x:1", "x:1/path", "a b:1"] { XCTAssertThrowsError(try HTTPWire(address: bad), bad) }
    }
}
