import ARKit
import AVFoundation
import Combine
import RoomPlan
import ScanCore
import UIKit

/// One AR session for the whole visit, so that rooms share a coordinate frame, with RoomPlan run on it a room at a time.
@MainActor
final class Scanner: NSObject, ObservableObject {
    enum Stage: Equatable { case idle, findingPlace, scanning, saving, done(RoomShape), failed(String) }

    @Published private(set) var stage = Stage.idle
    @Published private(set) var progress = RoomProgress()
    @Published private(set) var advice = Advice.next(RoomProgress())
    @Published private(set) var kept = 0
    /// Where the circle in the middle of the screen is, when the sensor is sure of it.
    @Published private(set) var aim: Vec3?
    @Published private(set) var marks: [Mark] = []
    /// The first end of a known piece, waiting for the second.
    @Published private(set) var firstEnd: Vec3?
    /// Why the scan ended before Finish was pressed, if it did.
    @Published private(set) var endedEarly: String?

    let view = ARSCNView()
    private let drawing = Drawing()
    private let recorder = Recorder()
    private lazy var capture = RoomCaptureSession(arSession: view.session)

    private var running = false
    private var home = UUID().uuidString
    private var visit: URL?
    private var room = ""
    private var timer: Timer?
    private var gate = FrameGate()
    private var steady = Steady()
    private var latest: CapturedRoom?
    private var lastTime = 0.0
    private var aimTime = 0.0
    private var firstTime = 0.0
    private var ticks = 0
    private var blind = 0
    private var waiting = 0
    private var saving = false
    /// Rooms given up on, whose results RoomPlan has yet to hand over. They must not land in the next room.
    private var unwanted = 0
    /// Which scan this is, so that an answer that comes late is not taken for the one under way.
    private var scan = 0
    /// RoomPlan has handed over this scan's result.
    private var answered = false
    private var troubleUntil = Date.distantPast

    private static let mapFile = URL.documentsDirectory.appendingPathComponent("last.worldmap")

    override init() {
        super.init()
        view.delegate = self
        view.automaticallyUpdatesLighting = false
        view.scene.rootNode.addChildNode(drawing.root)
    }

    // MARK: starting

    func start(room: String, visit: URL) async {
        (self.room, self.visit) = (room, visit)
        guard RoomCaptureSession.isSupported else { return fail("This phone has no depth sensor, so it cannot scan.") }
        guard await AVCaptureDevice.requestAccess(for: .video) else {
            return fail("The camera is off for this app. Turn it on in Settings, Nest Planner, Camera.")
        }
        let free = try? visit.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage
        if let free, free < 2_000_000_000 {
            return fail("The phone has under 2 GB free. Send the rooms you have and delete the phone's copy first.")
        }
        UIApplication.shared.isIdleTimerDisabled = true
        tickEvery()
        if running { return begin() }
        running = true
        if let map = Self.savedMap(), let name = UserDefaults.standard.string(forKey: "home") {
            home = name
            run(from: map)
            stage = .findingPlace
        } else {
            startFresh()
        }
    }

    /// A new coordinate frame: rooms from before are still good, but are no longer drawn joined to the new ones.
    func startFresh() {
        home = UUID().uuidString
        UserDefaults.standard.set(home, forKey: "home")
        try? FileManager.default.removeItem(at: Self.mapFile)
        drawing.clear()
        run(from: nil)
        begin()
    }

    private func run(from map: ARWorldMap?) {
        let c = ARWorldTrackingConfiguration()
        Self.wantDepth(c)
        c.planeDetection = [.horizontal, .vertical]
        c.initialWorldMap = map
        view.session.run(c, options: [.resetTracking, .removeExistingAnchors, .resetSceneReconstruction])
    }

    private static func wantDepth(_ c: ARWorldTrackingConfiguration) {
        c.frameSemantics.insert(.sceneDepth)
        if ARWorldTrackingConfiguration.supportsSceneReconstruction(.meshWithClassification) {
            c.sceneReconstruction = .meshWithClassification
        }
    }

    private static func savedMap() -> ARWorldMap? {
        guard let data = try? Data(contentsOf: mapFile) else { return nil }
        return try? NSKeyedUnarchiver.unarchivedObject(ofClass: ARWorldMap.self, from: data)
    }

    private func begin() {
        guard let visit else { return }
        (progress, kept, marks, firstEnd, steady, latest, gate) = (RoomProgress(), 0, [], nil, Steady(), nil, FrameGate())
        (blind, saving, aim, endedEarly) = (0, false, nil, nil)
        (scan, answered) = (scan + 1, false)
        advice = Advice.next(progress)
        drawing.newRoom()
        recorder.start(visit: visit, room: room) { [weak self] r in
            if case let .failure(e) = r { self?.fail("Could not start the room's files: \(e.localizedDescription)") }
        }
        capture.delegate = self
        capture.run(configuration: RoomCaptureSession.Configuration())
        stage = .scanning
    }

    // MARK: while scanning

    /// Frames are asked for ten times a second instead of taken from the session's delegate, which RoomPlan may want.
    private func tickEvery() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    private func tick() {
        guard let frame = view.session.currentFrame, frame.timestamp > lastTime else { return }
        lastTime = frame.timestamp
        ticks += 1
        var tracking = false
        if case .normal = frame.camera.trackingState { tracking = true }
        if stage == .findingPlace, tracking { return begin() }
        guard stage == .scanning else { return }

        if ticks % 4 == 0 { drawing.mesh(frame.anchors) }
        guard let reading = frame.sceneDepth, let depth = DepthMap(reading) else { return noDepth() }
        let lens = Lens(frame.camera), pose = Pose(frame.camera.transform)
        // if the two were cut differently out of the sensor, every point would be put in the wrong place
        let shapes = Float(lens.width) / Float(lens.height) - Float(depth.width) / Float(depth.height)
        guard abs(shapes) < 0.02 else { return fail("The depth picture and the photo do not line up on this phone. Nothing was kept.") }
        blind = 0
        aim = tracking ? depth.aimed(lens: lens, pose: pose) : nil
        aimTime = frame.timestamp

        guard waiting < 4 else { return }  // the files are behind: leave the gate alone, so this view is asked for again
        let answer = gate.ask(pose, time: frame.timestamp, light: frame.lightEstimate.map { Float($0.ambientIntensity) }, tracking: tracking)
        say(answer)
        if tracking, answer == .keep || (answer == .same && ticks % 3 == 0) {
            waiting += 1
            let shot = Recorder.Shot(time: frame.timestamp, picture: answer == .keep ? frame.capturedImage : nil,
                                     lens: lens, depth: depth, pose: pose, extra: Self.camera(frame))
            recorder.take(shot) { [weak self] r in
                self?.waiting -= 1
                switch r {
                case let .success(n): self?.kept = n
                case let .failure(e): self?.fail("Could not save a frame: \(e.localizedDescription)")
                }
            }
        }
        if ticks % 5 == 0 {
            drawing.outline(steady.lines(time: frame.timestamp))
            recorder.progress(walls: steady.surfaces.filter { $0.kind == "wall" }.map(\.panel)) { [weak self] r in
                guard let self, case let .success(p) = r, self.stage == .scanning else { return }
                self.progress = p
                if self.drawing.corners(p.corners) { UIImpactFeedbackGenerator(style: .rigid).impactOccurred() }
            }
        }
    }

    /// RoomPlan can switch the depth readings off when it starts on a session of ours. Asking again keeps its settings.
    private func noDepth() {
        blind += 1
        if blind % 10 == 5, let c = view.session.configuration?.copy() as? ARWorldTrackingConfiguration {
            Self.wantDepth(c)
            c.initialWorldMap = nil
            view.session.run(c)
        }
        if blind > 60 { advice = Advice("The depth sensor is not answering, so nothing is being kept. Close the room and start it again", warning: true) }
    }

    private func say(_ a: FrameGate.Answer) {
        if let trouble = Advice.trouble(a) {
            advice = trouble
            troubleUntil = Date().addingTimeInterval(1.2)  // long enough to read
        } else if Date() > troubleUntil {
            advice = Advice.next(progress)
        }
    }

    /// What the camera was set to, for judging paint and materials later.
    private static func camera(_ f: ARFrame) -> [String: Double] {
        var out = f.exifData.compactMapValues { ($0 as? NSNumber)?.doubleValue }
        out["exposureDuration"] = f.camera.exposureDuration
        out["exposureOffset"] = Double(f.camera.exposureOffset)
        if let l = f.lightEstimate {
            out["ambientIntensity"] = Double(l.ambientIntensity)
            out["ambientColorTemperature"] = Double(l.ambientColorTemperature)
        }
        return out.filter { $0.value.isFinite }  // a number JSON cannot hold would lose the frame
    }

    // MARK: marking

    func markFound(_ b: Tasks.Blank) {
        guard let aim else { return }
        put(.found(b.id, aim, time: aimTime), at: [aim])
    }

    func markNotHere(_ b: Tasks.Blank) { put(.notHere(b.id), at: []) }

    /// The first call takes one end, the second the other; answers true when the piece is done.
    func markEnd(of p: Tasks.Piece) -> Bool {
        guard let aim else { return false }
        guard let from = firstEnd else {
            (firstEnd, firstTime) = (aim, aimTime)
            drawing.pin(aim)
            return false
        }
        firstEnd = nil
        put(.piece(p.id, axis: p.axis, from, aim, times: [firstTime, aimTime]), at: [aim])
        drawing.line(from, aim)
        return true
    }

    func forgetFirstEnd() { firstEnd = nil }

    private func put(_ m: Mark, at places: [Vec3]) {
        marks.append(m)
        places.forEach(drawing.pin)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    // MARK: ending

    func finish() {
        guard stage == .scanning else { return }
        stage = .saving
        capture.stop(pauseARSession: false)
        let mine = scan
        Task {
            try? await Task.sleep(nanoseconds: 20_000_000_000)
            guard stage == .saving, scan == mine else { return }
            // RoomPlan is stuck: the frames are what the PC measures, so keep them without its opinion
            if !answered { unwanted += 1 }
            save(latest, raw: nil)
        }
    }

    private func save(_ found: CapturedRoom?, raw: CapturedRoomData?) {
        guard !saving else { return }
        saving = true
        stage = .saving
        let anchors = (view.session.currentFrame?.anchors ?? []).compactMap { $0 as? ARMeshAnchor }
        let near = Self.near(anchors, found?.walls.map { Pose($0.transform).at } ?? [])
        let (marks, home) = (self.marks, self.home)
        view.session.getCurrentWorldMap { [weak self] map, _ in
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                let end = Recorder.Ending(room: found, raw: raw, mesh: near, map: map, marks: marks, home: home)
                self.recorder.finish(end, mapFile: Self.mapFile) { r in
                    switch r {
                    case let .success(shape):
                        self.stage = .done(shape)
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                    case let .failure(e): self.fail("Could not save the room: \(e.localizedDescription)")
                    }
                }
            }
        }
    }

    /// The session's mesh holds every room so far; a room's file wants its own.
    private static func near(_ anchors: [ARMeshAnchor], _ walls: [Vec3]) -> [ARMeshAnchor] {
        guard let first = walls.first else { return anchors }
        var (low, high) = (first, first)
        for w in walls { (low, high) = (simd_min(low, w), simd_max(high, w)) }
        return anchors.filter { a in
            let p = Pose(a.transform).at
            return p.x > low.x - 1.5 && p.x < high.x + 1.5 && p.z > low.z - 1.5 && p.z < high.z + 1.5
        }
    }

    /// Back to the list. An unfinished room is not kept; the session goes on, so the next room joins up.
    func leave() {
        if stage == .scanning { giveUp() }
        if stage == .findingPlace { rest() }  // or the next room would begin lost, with no way to start fresh
        timer?.invalidate()
        stage = .idle
        UIApplication.shared.isIdleTimerDisabled = false
    }

    /// Camera off, for when only sending is left. The next room starts by finding its place again.
    func rest() {
        view.session.pause()
        running = false
    }

    private func giveUp() {
        unwanted += 1
        capture.stop(pauseARSession: false)
        recorder.drop()
    }

    private func fail(_ why: String) {
        if stage == .scanning { giveUp() }
        timer?.invalidate()
        stage = .failed(why)
    }
}

extension Scanner: RoomCaptureSessionDelegate {
    nonisolated func captureSession(_ session: RoomCaptureSession, didUpdate room: CapturedRoom) {
        Task { @MainActor in
            guard self.stage == .scanning else { return }
            self.latest = room
            self.steady.take(room.flat, time: self.lastTime)
        }
    }

    nonisolated func captureSession(_ session: RoomCaptureSession, didEndWith data: CapturedRoomData, error: (any Error)?) {
        Task { @MainActor in
            if self.unwanted > 0 {
                self.unwanted -= 1
                return
            }
            guard self.stage == .saving || self.stage == .scanning else { return }
            self.answered = true
            let mine = self.scan
            if self.stage == .scanning {
                self.endedEarly = error?.localizedDescription ?? "The room recogniser stopped by itself."
                self.stage = .saving
            }
            let built = try? await RoomBuilder(options: []).capturedRoom(from: data)
            guard self.stage == .saving, self.scan == mine else { return }
            self.save(built ?? self.latest, raw: data)
        }
    }
}

extension Scanner: ARSCNViewDelegate {
    /// After a call or a trip to another app: go on in the same coordinate frame once the place is recognised.
    nonisolated func sessionShouldAttemptRelocalization(_ session: ARSession) -> Bool { true }

    nonisolated func session(_ session: ARSession, didFailWithError error: any Error) {
        Task { @MainActor in
            self.running = false
            self.fail("The camera session stopped: \(error.localizedDescription)")
        }
    }
}
