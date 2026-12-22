import ARKit
import ScanCore
import SceneKit
import UIKit

enum Neon {
    static let cyan = UIColor(red: 0.25, green: 0.95, blue: 1, alpha: 1)
    static let violet = UIColor(red: 0.72, green: 0.45, blue: 1, alpha: 1)
    static let amber = UIColor(red: 1, green: 0.72, blue: 0.25, alpha: 1)
    static let green = UIColor(red: 0.35, green: 1, blue: 0.6, alpha: 1)

    static func colour(_ kind: String) -> UIColor {
        switch kind {
        case "door", "opening": return amber
        case "window": return violet
        default: return cyan
        }
    }
}

/// A thin glowing rod from one point to another.
func rod(_ a: Vec3, _ b: Vec3, _ colour: UIColor, radius: CGFloat = 0.006) -> SCNNode {
    let long = simd_length(b - a)
    let shape = SCNCylinder(radius: radius, height: CGFloat(max(long, 0.001)))
    shape.radialSegmentCount = 6
    shape.firstMaterial = glow(colour)
    let node = SCNNode(geometry: shape)
    node.simdPosition = (a + b) / 2
    if long > 0.001 { node.simdOrientation = simd_quatf(from: Vec3(0, 1, 0), to: (b - a) / long) }
    return node
}

func glow(_ colour: UIColor) -> SCNMaterial {
    let m = SCNMaterial()
    m.lightingModel = .constant
    m.diffuse.contents = colour
    m.blendMode = .add
    m.writesToDepthBuffer = false
    m.readsFromDepthBuffer = false  // outlines and posts show through the furniture in front of them
    return m
}

/// Everything drawn over the camera.
@MainActor
final class Drawing {
    let root = SCNNode()
    private let meshes = SCNNode(), outlines = SCNNode(), posts = SCNNode(), pins = SCNNode()
    private var chunks: [UUID: (made: ObjectIdentifier, node: SCNNode)] = [:]
    private var locked: [Vec3] = []
    private var drawnOutline = Date.distantPast

    init() { [meshes, outlines, posts, pins].forEach(root.addChildNode) }

    /// Rooms already scanned stay as mesh; their outlines make way for the new room's.
    func newRoom() {
        locked = []
        [outlines, posts, pins].forEach { n in n.childNodes.forEach { $0.removeFromParentNode() } }
    }

    func clear() {
        newRoom()
        chunks.values.forEach { $0.node.removeFromParentNode() }
        chunks = [:]
    }

    // MARK: the wire mesh

    /// Light runs outwards from the phone over the wires, which are faint until it passes.
    private static let wire: SCNMaterial = {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.fillMode = .lines
        m.blendMode = .add
        m.isDoubleSided = true
        m.writesToDepthBuffer = false
        m.diffuse.contents = Neon.cyan
        m.shaderModifiers = [
            // off the surface a little, or the wires flicker against what hides them
            .geometry: "_geometry.position.xyz += _geometry.normal * 0.008;",
            .fragment: """
            float away = length(_surface.position);
            float behind = fract(scn_frame.time / 2.6) * 6.5 - away;
            float wave = behind > 0.0 ? exp(-behind * 2.2) : 0.0;
            float near = clamp(1.4 - away * 0.22, 0.15, 1.0);
            float3 hue = mix(float3(0.05, 0.45, 0.60), float3(0.75, 1.0, 1.0), wave);
            _output.color = float4(hue * (0.30 + 0.90 * wave) * near, 1.0);
            """,
        ]
        return m
    }()

    /// Drawn first and unseen: it hides the wires that are behind something.
    private static let hider: SCNMaterial = {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.colorBufferWriteMask = []
        m.isDoubleSided = true
        return m
    }()

    func mesh(_ anchors: [ARAnchor]) {
        var here = Set<UUID>()
        for case let a as ARMeshAnchor in anchors {
            here.insert(a.identifier)
            let made = ObjectIdentifier(a.geometry.vertices.buffer as AnyObject)
            if let old = chunks[a.identifier], old.made == made {
                old.node.simdTransform = a.transform
                continue
            }
            let node = Self.chunk(a.geometry)
            node.simdTransform = a.transform
            if let old = chunks[a.identifier] {
                old.node.removeFromParentNode()
            } else {
                node.opacity = 0
                node.runAction(.fadeIn(duration: 0.5))
            }
            meshes.addChildNode(node)
            chunks[a.identifier] = (made, node)
        }
        for (id, c) in chunks where !here.contains(id) {
            c.node.removeFromParentNode()
            chunks[id] = nil
        }
    }

    private static func chunk(_ g: ARMeshGeometry) -> SCNNode {
        func source(_ s: ARGeometrySource, _ kind: SCNGeometrySource.Semantic) -> SCNGeometrySource {
            SCNGeometrySource(buffer: s.buffer, vertexFormat: s.format, semantic: kind, vertexCount: s.count, dataOffset: s.offset, dataStride: s.stride)
        }
        let sources = [source(g.vertices, .vertex), source(g.normals, .normal)]
        let faces = SCNGeometryElement(buffer: g.faces.buffer, primitiveType: .triangles, primitiveCount: g.faces.count, bytesPerIndex: g.faces.bytesPerIndex)
        let node = SCNNode()
        for (material, order) in [(hider, -10), (wire, 0)] {
            let shape = SCNGeometry(sources: sources, elements: [faces])
            shape.firstMaterial = material
            let part = SCNNode(geometry: shape)
            part.renderingOrder = order
            node.addChildNode(part)
        }
        return node
    }

    // MARK: what RoomPlan recognises

    func outline(_ flat: [Surface]) {
        guard Date().timeIntervalSince(drawnOutline) > 0.4 else { return }
        drawnOutline = Date()
        outlines.childNodes.forEach { $0.removeFromParentNode() }
        for s in flat {
            for (a, b) in s.panel.edges { outlines.addChildNode(rod(a, b, Neon.colour(s.kind), radius: s.kind == "wall" ? 0.008 : 0.005)) }
        }
    }

    /// Posts in the corners: amber until both walls are read, green after. True when one has just locked.
    func corners(_ all: [Corner]) -> Bool {
        posts.childNodes.forEach { $0.removeFromParentNode() }
        var fresh = false
        for c in all {
            let half = Vec3(0, c.height / 2, 0)
            let post = rod(c.at - half, c.at + half, c.locked ? Neon.green : Neon.amber, radius: c.locked ? 0.014 : 0.007)
            posts.addChildNode(post)
            // corners move a little as RoomPlan thinks again: the same one is the one within half a metre
            if c.locked, !locked.contains(where: { simd_distance($0, c.at) < 0.5 }) {
                locked.append(c.at)
                fresh = true
                pulse(c.at - half)
            }
        }
        return fresh
    }

    private func pulse(_ at: Vec3) {
        let ring = SCNTorus(ringRadius: 0.1, pipeRadius: 0.006)
        ring.firstMaterial = glow(Neon.green)
        let node = SCNNode(geometry: ring)
        node.simdPosition = at
        pins.addChildNode(node)
        node.runAction(.sequence([.group([.scale(to: 9, duration: 1.1), .fadeOut(duration: 1.1)]), .removeFromParentNode()]))
    }

    // MARK: marks

    func pin(_ at: Vec3) {
        let ball = SCNSphere(radius: 0.015)
        ball.firstMaterial = glow(Neon.amber)
        let node = SCNNode(geometry: ball)
        node.simdPosition = at
        pins.addChildNode(node)
    }

    func line(_ a: Vec3, _ b: Vec3) { pins.addChildNode(rod(a, b, Neon.amber, radius: 0.004)) }
}
