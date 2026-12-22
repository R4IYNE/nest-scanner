import Foundation
import XCTest
@testable import ScanCore

final class GuideTests: XCTestCase {
    func at(_ walls: Float, _ ceiling: Float, _ floor: Float, locked: [Bool] = [true]) -> RoomProgress {
        var p = RoomProgress()
        (p.hasWalls, p.walls, p.ceiling, p.floor) = (true, walls, ceiling, floor)
        p.corners = locked.map { Corner(at: Vec3(0, 0, 0), height: 2, locked: $0) }
        return p
    }

    func testSaysWhatIsLeftInOrder() {
        XCTAssertTrue(Advice.next(RoomProgress()).text.contains("Point at a wall"))
        XCTAssertTrue(Advice.next(at(0.5, 0, 0)).text.contains("walls"))
        XCTAssertTrue(Advice.next(at(1, 0, 0)).text.contains("ceiling"))
        XCTAssertTrue(Advice.next(at(1, 1, 0)).text.contains("floor"))
        XCTAssertEqual(Advice.next(at(1, 1, 1, locked: [true, false])).text, "1 corner left: step back and turn slowly to it. Skip it if it is behind furniture")
        XCTAssertTrue(Advice.next(at(1, 1, 1, locked: [false, false])).text.hasPrefix("2 corners left: step back and turn slowly to each."))
        XCTAssertTrue(Advice.next(at(1, 1, 1)).text.contains("All covered"))
    }

    func testTroubleIsAWarningAndCalmIsNot() {
        XCTAssertNil(Advice.trouble(.same))
        XCTAssertEqual(Advice.trouble(.tooFast)?.warning, true)
        XCTAssertFalse(Advice.next(RoomProgress()).warning)
    }

    func testLinesHoldStillUntilTheyReallyMove() {
        func door(_ x: Float) -> Surface { Surface(kind: "door", size: [0.8, 2], pose: looking(0, at: Vec3(x, 1, 0)).columns) }
        var s = Steady()
        s.take([door(1)], time: 10)
        XCTAssertEqual(s.lines(time: 10).map(\.settled), [false])
        s.take([door(1.02)], time: 11)
        XCTAssertEqual(s.surfaces, [door(1)])  // a shiver is not a move
        XCTAssertEqual(s.lines(time: 12).map(\.settled), [true])
        s.take([door(1.2), door(1)], time: 12)
        XCTAssertEqual(s.lines(time: 12).map(\.settled), [false, true])
        s.take([], time: 13)
        XCTAssertTrue(s.surfaces.isEmpty)
    }

    func testAimIsTheWallAhead() {
        let map = DepthMap(width: 256, height: 192, metres: Array(repeating: 2, count: 256 * 192), confidence: Array(repeating: 2, count: 256 * 192))
        let lens = Lens(fx: 1400, fy: 1400, cx: 960, cy: 720, width: 1920, height: 1440)
        let p = map.aimed(lens: lens, pose: looking(0, at: Vec3(1, 1.5, 0)))!
        XCTAssertEqual(length(p - Vec3(3, 1.5, 0)), 0, accuracy: 0.01)
    }

    func testEdgesOfAPanel() {
        let e = Panel(pose: looking(0), width: 4, height: 2).edges
        XCTAssertEqual(e.map { length($0.1 - $0.0) }.sorted(), [2, 2, 4, 4])
        XCTAssertTrue(e.allSatisfy { $0.1.y >= $0.0.y })
    }
}
