// Empty stand-ins for the parts of Apple's libraries that App/ uses, signatures as in Apple's documentation, so that
// check.cmd can type-check the app on a computer without them. They do nothing and are never part of the app. Passing
// the check does not prove the app builds on a Mac: a signature here may be wrong.
import Dispatch
@_exported import Foundation
@_exported import FoundationNetworking  // URLRequest, which is in Foundation itself on Apple's systems

extension URL { public static var documentsDirectory: URL { fatalError() } }
extension URLResourceKey { public static var volumeAvailableCapacityForImportantUsageKey: URLResourceKey { fatalError() } }
extension URLResourceValues { public var volumeAvailableCapacityForImportantUsage: Int64? { nil } }

// MARK: C, simd, Metal, CoreVideo, CoreGraphics

public struct utsname { public init() {}; public var machine: (CChar, CChar, CChar, CChar) = (0, 0, 0, 0) }
@discardableResult public func uname(_: UnsafeMutablePointer<utsname>!) -> Int32 { 0 }
public func autoreleasepool<R>(invoking body: () throws -> R) rethrows -> R { try body() }

public struct simd_float4x4 { public var columns: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>) }
public struct simd_float3x3 { public var columns: (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>) }
public typealias simd_float3 = SIMD3<Float>
public struct simd_quatf { public init(from: SIMD3<Float>, to: SIMD3<Float>) {} }
public func simd_length(_: SIMD3<Float>) -> Float { 0 }
public func simd_distance(_: SIMD3<Float>, _: SIMD3<Float>) -> Float { 0 }
public func simd_min(_ a: SIMD3<Float>, _: SIMD3<Float>) -> SIMD3<Float> { a }
public func simd_max(_ a: SIMD3<Float>, _: SIMD3<Float>) -> SIMD3<Float> { a }
public func length(_: SIMD3<Float>) -> Float { 0 }
public func dot(_: SIMD3<Float>, _: SIMD3<Float>) -> Float { 0 }

public protocol MTLBuffer: AnyObject { func contents() -> UnsafeMutableRawPointer }
public enum MTLVertexFormat { case float3 }

public final class CVBuffer {}
public typealias CVPixelBuffer = CVBuffer
public struct CVPixelBufferLockFlags: OptionSet {
    public let rawValue: UInt64
    public init(rawValue: UInt64) { self.rawValue = rawValue }
    public static let readOnly = CVPixelBufferLockFlags(rawValue: 1)
}
@discardableResult public func CVPixelBufferLockBaseAddress(_: CVPixelBuffer, _: CVPixelBufferLockFlags) -> Int32 { 0 }
@discardableResult public func CVPixelBufferUnlockBaseAddress(_: CVPixelBuffer, _: CVPixelBufferLockFlags) -> Int32 { 0 }
public func CVPixelBufferGetBaseAddress(_: CVPixelBuffer) -> UnsafeMutableRawPointer? { nil }
public func CVPixelBufferGetWidth(_: CVPixelBuffer) -> Int { 0 }
public func CVPixelBufferGetHeight(_: CVPixelBuffer) -> Int { 0 }
public func CVPixelBufferGetBytesPerRow(_: CVPixelBuffer) -> Int { 0 }

public final class CGColorSpace { public init?(name: String) {}; public static let displayP3 = "" }
public let kCGImageDestinationLossyCompressionQuality = ""
public final class CIImage { public init(cvPixelBuffer: CVPixelBuffer) {} }
public struct CIImageRepresentationOption: Hashable, RawRepresentable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
}
public final class CIContext {
    public init() {}
    public func jpegRepresentation(of: CIImage, colorSpace: CGColorSpace, options: [CIImageRepresentationOption: Any] = [:]) -> Data? { nil }
}

public struct AVMediaType { public static let video = AVMediaType() }
public final class AVCaptureDevice { public class func requestAccess(for: AVMediaType) async -> Bool { true } }

// MARK: UIKit

@MainActor open class UIView {
    public init() {}
    public var backgroundColor: UIColor?
    public var isUserInteractionEnabled = true
    public var window: UIWindow? { nil }
}
@MainActor public final class UIWindow: UIView { public var rootViewController: UIViewController? }
@MainActor open class UIViewController {
    public init() {}
    public var presentedViewController: UIViewController? { nil }
    public func present(_: UIViewController, animated: Bool, completion: (() -> Void)? = nil) {}
    public func setNeedsUpdateOfSupportedInterfaceOrientations() {}
}
@MainActor public final class UIAlertAction {
    public enum Style { case `default`, cancel, destructive }
    public init(title: String?, style: Style, handler: ((UIAlertAction) -> Void)? = nil) {}
}
@MainActor public final class UIAlertController: UIViewController {
    public enum Style { case actionSheet, alert }
    public init(title: String?, message: String?, preferredStyle: Style) {}
    public func addAction(_: UIAlertAction) {}
}
public struct UIInterfaceOrientationMask: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let portrait = Self(rawValue: 1), landscape = Self(rawValue: 2), allButUpsideDown = Self(rawValue: 3)
}
open class UIScene: NSObject, @unchecked Sendable {}
public final class UIWindowScene: UIScene, @unchecked Sendable {
    public class GeometryPreferences {
        public final class iOS: GeometryPreferences { public init(interfaceOrientations: UIInterfaceOrientationMask? = nil) {} }
    }
    @MainActor public var keyWindow: UIWindow? { nil }
    @MainActor public func requestGeometryUpdate(_: GeometryPreferences, errorHandler: ((any Error) -> Void)? = nil) {}
}
@MainActor public protocol UIApplicationDelegate: NSObjectProtocol {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask
}
public final class UIColor: @unchecked Sendable {
    public init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {}
    public static let clear = UIColor(red: 0, green: 0, blue: 0, alpha: 0)
}
@MainActor public final class UIApplication {
    public static let shared = UIApplication()
    public var isIdleTimerDisabled = false
    public var connectedScenes: Set<UIScene> { [] }
    public func open(_ url: URL, options: [String: Any] = [:], completionHandler completion: (@MainActor @Sendable (Bool) -> Void)? = nil) {}
    public func open(_ url: URL, options: [String: Any] = [:]) async -> Bool { true }
}
@MainActor public final class UIImpactFeedbackGenerator {
    public enum FeedbackStyle { case light, medium, heavy, soft, rigid }
    public init(style: FeedbackStyle) {}
    public func impactOccurred() {}
}
@MainActor public final class UINotificationFeedbackGenerator {
    public enum FeedbackType { case success, warning, error }
    public init() {}
    public func notificationOccurred(_: FeedbackType) {}
}

// MARK: WebKit

public final class NSKeyValueObservation {}
public struct NSKeyValueObservedChange<T> {}
public enum WKNavigationActionPolicy { case cancel, allow, download }
@MainActor public final class WKNavigation {}
@MainActor public final class WKFrameInfo { public var isMainFrame: Bool { true } }
@MainActor public final class WKNavigationAction {
    public var request: URLRequest { fatalError() }
    public var targetFrame: WKFrameInfo? { nil }
}
@MainActor public final class WKWebViewConfiguration {}
@MainActor public final class WKWindowFeatures {}
@MainActor public final class WKWebView: UIView {
    public weak var navigationDelegate: (any WKNavigationDelegate)?
    public weak var uiDelegate: (any WKUIDelegate)?
    public var url: URL? { nil }
    @discardableResult public func load(_: URLRequest) -> WKNavigation? { nil }
    public func observe<T>(_: KeyPath<WKWebView, T>, changeHandler: @escaping @Sendable (WKWebView, NSKeyValueObservedChange<T>) -> Void)
        -> NSKeyValueObservation { NSKeyValueObservation() }
}
// Apple's are optional. Here they are required, so that one written slightly wrong is caught.
@MainActor public protocol WKNavigationDelegate: NSObjectProtocol {
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!)
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error)
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView)
}
@MainActor public protocol WKUIDelegate: NSObjectProtocol {
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView?
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async -> Bool
}

// MARK: SceneKit

public struct SCNColorMask: OptionSet { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue } }
public enum SCNFillMode { case fill, lines }
public enum SCNBlendMode { case alpha, add }
public enum SCNShaderModifierEntryPoint: Hashable { case geometry, surface, lightingModel, fragment }
public final class SCNMaterialProperty { public var contents: Any? }
public final class SCNMaterial {
    public struct LightingModel { public static let constant = LightingModel() }
    public init() {}
    public var lightingModel = LightingModel(), fillMode = SCNFillMode.fill, blendMode = SCNBlendMode.alpha
    public var isDoubleSided = false, writesToDepthBuffer = true, readsFromDepthBuffer = true
    public var colorBufferWriteMask = SCNColorMask()
    public let diffuse = SCNMaterialProperty()
    public var shaderModifiers: [SCNShaderModifierEntryPoint: String]?
}
public final class SCNGeometrySource {
    public struct Semantic { public static let vertex = Semantic(), normal = Semantic() }
    public init(buffer: any MTLBuffer, vertexFormat: MTLVertexFormat, semantic: Semantic, vertexCount: Int, dataOffset: Int, dataStride: Int) {}
}
public enum SCNGeometryPrimitiveType { case triangles, line }
public final class SCNGeometryElement {
    public init(buffer: any MTLBuffer, primitiveType: SCNGeometryPrimitiveType, primitiveCount: Int, bytesPerIndex: Int) {}
}
open class SCNGeometry {
    init() {}
    public init(sources: [SCNGeometrySource], elements: [SCNGeometryElement]?) {}
    public var firstMaterial: SCNMaterial?
}
public final class SCNCylinder: SCNGeometry { public init(radius: CGFloat, height: CGFloat) { super.init() }; public var radialSegmentCount = 48 }
public final class SCNSphere: SCNGeometry { public init(radius: CGFloat) { super.init() } }
public final class SCNTorus: SCNGeometry { public init(ringRadius: CGFloat, pipeRadius: CGFloat) { super.init() } }
public final class SCNAction {
    public class func fadeIn(duration: TimeInterval) -> SCNAction { SCNAction() }
    public class func fadeOut(duration: TimeInterval) -> SCNAction { SCNAction() }
    public class func scale(to: CGFloat, duration: TimeInterval) -> SCNAction { SCNAction() }
    public class func wait(duration: TimeInterval) -> SCNAction { SCNAction() }
    public class func group(_: [SCNAction]) -> SCNAction { SCNAction() }
    public class func sequence(_: [SCNAction]) -> SCNAction { SCNAction() }
    public class func removeFromParentNode() -> SCNAction { SCNAction() }
    public class func repeatForever(_: SCNAction) -> SCNAction { SCNAction() }
    public class func rotateBy(x: CGFloat, y: CGFloat, z: CGFloat, duration: TimeInterval) -> SCNAction { SCNAction() }
}
public final class SCNCamera { public init() {}; public var fieldOfView: CGFloat = 60, zNear = 1.0, zFar = 100.0 }
open class SCNNode {
    public init() {}
    public init(geometry: SCNGeometry?) {}
    public var simdPosition = SIMD3<Float>(), simdOrientation = simd_quatf(from: SIMD3(), to: SIMD3())
    public var simdTransform = simd_float4x4(columns: (SIMD4(), SIMD4(), SIMD4(), SIMD4()))
    public var opacity: CGFloat = 1, renderingOrder = 0, camera: SCNCamera?
    public var childNodes: [SCNNode] { [] }
    public func addChildNode(_: SCNNode) {}
    public func removeFromParentNode() {}
    public func runAction(_: SCNAction) {}
    public func simdLook(at: SIMD3<Float>) {}
}
open class SCNScene { public init() {}; public var rootNode: SCNNode { SCNNode() } }
public enum SCNAntialiasingMode { case none, multisampling2X, multisampling4X }
@MainActor open class SCNView: UIView { public var scene: SCNScene?; public var antialiasingMode = SCNAntialiasingMode.none, rendersContinuously = false }

// MARK: ARKit

open class ARAnchor: NSObject { public var identifier: UUID { UUID() }; public var transform: simd_float4x4 { fatalError() } }
public final class ARGeometrySource {
    public var buffer: any MTLBuffer { fatalError() }
    public var count: Int { 0 }; public var offset: Int { 0 }; public var stride: Int { 0 }; public var format: MTLVertexFormat { .float3 }
}
public final class ARGeometryElement {
    public var buffer: any MTLBuffer { fatalError() }
    public var count: Int { 0 }; public var bytesPerIndex: Int { 0 }; public var indexCountPerPrimitive: Int { 0 }
}
public final class ARMeshGeometry {
    public var vertices: ARGeometrySource { fatalError() }; public var normals: ARGeometrySource { fatalError() }
    public var faces: ARGeometryElement { fatalError() }; public var classification: ARGeometrySource? { nil }
}
public final class ARMeshAnchor: ARAnchor { public var geometry: ARMeshGeometry { fatalError() } }
public final class ARCamera {
    public enum TrackingState {
        public enum Reason { case initializing, relocalizing, excessiveMotion, insufficientFeatures }
        case notAvailable, limited(Reason), normal
    }
    public var trackingState: TrackingState { .normal }; public var transform: simd_float4x4 { fatalError() }; public var intrinsics: simd_float3x3 { fatalError() }
    public var imageResolution: CGSize { .zero }; public var exposureDuration: TimeInterval { 0 }; public var exposureOffset: Float { 0 }
}
public final class ARDepthData { public var depthMap: CVPixelBuffer { fatalError() }; public var confidenceMap: CVPixelBuffer? { nil } }
public final class ARLightEstimate { public var ambientIntensity: CGFloat { 0 }; public var ambientColorTemperature: CGFloat { 0 } }
public final class ARFrame {
    public var camera: ARCamera { fatalError() }; public var capturedImage: CVPixelBuffer { fatalError() }; public var timestamp: TimeInterval { 0 }
    public var sceneDepth: ARDepthData? { nil }; public var lightEstimate: ARLightEstimate? { nil }; public var anchors: [ARAnchor] { [] }; public var exifData: [String: Any] { [:] }
}
public final class ARWorldMap: NSObject, NSSecureCoding, @unchecked Sendable {
    public static var supportsSecureCoding: Bool { true }
    public func encode(with: NSCoder) {}
    public init?(coder: NSCoder) {}
}
open class ARConfiguration: NSObject, NSCopying {
    public struct FrameSemantics: OptionSet {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let sceneDepth = FrameSemantics(rawValue: 8)
    }
    public struct SceneReconstruction: OptionSet {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let meshWithClassification = SceneReconstruction(rawValue: 2)
    }
    public var frameSemantics = FrameSemantics()
    public func copy(with: NSZone? = nil) -> Any { self }
}
public final class ARWorldTrackingConfiguration: ARConfiguration {
    public struct PlaneDetection: OptionSet {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let horizontal = PlaneDetection(rawValue: 1), vertical = PlaneDetection(rawValue: 2)
    }
    public class func supportsSceneReconstruction(_: SceneReconstruction) -> Bool { true }
    public var sceneReconstruction = SceneReconstruction(), planeDetection = PlaneDetection(), initialWorldMap: ARWorldMap?
}
public final class ARSession: NSObject {
    public struct RunOptions: OptionSet {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let resetTracking = RunOptions(rawValue: 1), removeExistingAnchors = RunOptions(rawValue: 2), resetSceneReconstruction = RunOptions(rawValue: 8)
    }
    public func run(_: ARConfiguration, options: RunOptions = []) {}
    public func pause() {}
    public var configuration: ARConfiguration? { nil }; public var currentFrame: ARFrame? { nil }
    public func getCurrentWorldMap(completionHandler: @escaping @Sendable (ARWorldMap?, (any Error)?) -> Void) {}
}
public protocol ARSessionObserver: NSObjectProtocol {
    func sessionShouldAttemptRelocalization(_ session: ARSession) -> Bool
    func session(_ session: ARSession, didFailWithError error: any Error)
}
public protocol ARSCNViewDelegate: ARSessionObserver {}
@MainActor public final class ARSCNView: SCNView {
    public var session = ARSession(), automaticallyUpdatesLighting = true
    public weak var delegate: (any ARSCNViewDelegate)?
    override public var scene: SCNScene! { get { SCNScene() } set {} }
}

// MARK: RoomPlan

public struct CapturedRoomData: Codable {}
public struct CapturedRoom: Codable {
    public struct Surface {
        public var transform: simd_float4x4 { fatalError() }; public var dimensions: simd_float3 { SIMD3() }
    }
    public var walls: [Surface] { [] }; public var doors: [Surface] { [] }; public var windows: [Surface] { [] }; public var openings: [Surface] { [] }
}
public final class RoomBuilder {
    public struct ConfigurationOptions: OptionSet { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue } }
    public init(options: ConfigurationOptions) {}
    public func capturedRoom(from: CapturedRoomData) async throws -> CapturedRoom { CapturedRoom() }
}
public protocol RoomCaptureSessionDelegate: AnyObject {
    func captureSession(_ session: RoomCaptureSession, didUpdate room: CapturedRoom)
    func captureSession(_ session: RoomCaptureSession, didEndWith data: CapturedRoomData, error: (any Error)?)
}
public final class RoomCaptureSession {
    public struct Configuration { public init() {} }
    public init(arSession: ARSession? = nil) {}
    public static var isSupported: Bool { true }
    public func run(configuration: Configuration) {}
    public func stop(pauseARSession: Bool) {}
    public weak var delegate: (any RoomCaptureSessionDelegate)?
}
