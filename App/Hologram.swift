import ScanCore
import SceneKit
import SwiftUI

/// Rooms as slowly turning lines of light, building themselves wall by wall.
struct Hologram: UIViewRepresentable {
    var rooms: [RoomShape]

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView()
        v.backgroundColor = .clear
        v.isUserInteractionEnabled = false
        v.antialiasingMode = .multisampling4X
        v.rendersContinuously = true
        return v
    }

    func makeCoordinator() -> Shown { Shown() }

    final class Shown { var rooms: [RoomShape] = [] }

    func updateUIView(_ v: SCNView, context: Context) {
        guard v.scene == nil || context.coordinator.rooms != rooms else { return }
        context.coordinator.rooms = rooms
        v.scene = Self.scene(rooms)
    }

    private static func scene(_ rooms: [RoomShape]) -> SCNScene {
        let scene = SCNScene(), turntable = SCNNode(), model = SCNNode()
        let flat = rooms.flatMap(\.surfaces)
        let points = flat.flatMap { $0.panel.edges.flatMap { [$0.0, $0.1] } }
        guard let first = points.first else { return scene }
        var (low, high) = (first, first)
        for p in points { (low, high) = (simd_min(low, p), simd_max(high, p)) }
        let size = max(simd_length(high - low), 0.1)
        for (i, s) in flat.enumerated() {
            for (a, b) in s.panel.edges {
                let line = rod(a, b, Neon.colour(s.kind), radius: CGFloat(size) * 0.0022)
                line.opacity = 0
                line.runAction(.sequence([.wait(duration: Double(i) * 0.05), .fadeIn(duration: 0.35)]))
                model.addChildNode(line)
            }
        }
        model.simdPosition = -(low + high) / 2
        turntable.addChildNode(model)
        turntable.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 24)))
        scene.rootNode.addChildNode(turntable)

        let eye = SCNNode()
        eye.camera = SCNCamera()
        eye.camera?.fieldOfView = 40
        eye.camera?.zNear = 0.01
        eye.camera?.zFar = Double(size) * 10
        eye.simdPosition = Vec3(0, size * 0.85, size * 1.25)
        eye.simdLook(at: Vec3(0, 0, 0))
        scene.rootNode.addChildNode(eye)
        return scene
    }
}
