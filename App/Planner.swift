import ScanCore
import SwiftUI
import UIKit
import WebKit

/// Nest Planner itself: the site, filling the screen, with the scanner a tap away on its front page.
struct PlannerScreen: View {
    @EnvironmentObject private var scanner: Scanner
    @StateObject private var page = PlannerPage()
    @State private var scanning = false
    let address: URL

    private static let sage = UIColor(red: 0.333, green: 0.439, blue: 0.357, alpha: 1)

    var body: some View {
        ZStack(alignment: .bottom) {
            // taken down while scanning: the 3D walk and the scanner together are too much for a phone's memory
            if scanning {
                Color.black.ignoresSafeArea()
            } else {
                PlannerSite(address: address, page: page).ignoresSafeArea()
            }
            VStack(spacing: 16) {
                if let problem = page.problem {
                    Text(problem)
                    pill("Open it again", "arrow.clockwise") { page.again() }
                }
                if page.atFront || page.problem != nil { pill("Scan a room", "viewfinder") { scanning = true } }
            }
            .padding(20)
        }
        .preferredColorScheme(.light)
        .onChange(of: scanning, initial: true) { _, now in Turning.allow(now ? .portrait : .allButUpsideDown) }
        .fullScreenCover(isPresented: $scanning, onDismiss: scanner.rest) { RoomsScreen { scanning = false } }
    }

    private func pill(_ name: String, _ icon: String, action: @escaping @MainActor () -> Void) -> some View {
        Button(action: action) {
            Label(name, systemImage: icon)
                .font(.headline)
                .foregroundStyle(.white)
                .padding(.horizontal, 24)
                .padding(.vertical, 14)
                .background(Color(Self.sage), in: .capsule)
                .shadow(color: .black.opacity(0.3), radius: 8)
        }
        .buttonStyle(.plain)
    }
}

struct PlannerSite: UIViewRepresentable {
    let address: URL
    let page: PlannerPage

    func makeUIView(context: Context) -> WKWebView { page.open(address) }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

/// What the web page needs from the app around it. The async forms of WebKit's callbacks are used on purpose: the ones
/// that take a handler are silently never called when the handler's type is written slightly wrong.
@MainActor
final class PlannerPage: NSObject, ObservableObject {
    @Published private(set) var atFront = false
    @Published private(set) var problem: String?

    private weak var web: WKWebView?
    private var address: URL?
    private var following: NSKeyValueObservation?

    func open(_ address: URL) -> WKWebView {
        let web = WKWebView()
        (self.web, self.address) = (web, address)
        web.navigationDelegate = self
        web.uiDelegate = self
        // the site changes its address without loading a page, so the address is watched, not the loading
        following = web.observe(\.url) { [weak self] web, _ in
            MainActor.assumeIsolated { self?.atFront = web.url?.path == "/" }
        }
        web.load(URLRequest(url: address))
        return web
    }

    func again() {
        guard let address else { return }
        web?.load(URLRequest(url: address))
    }
}

extension PlannerPage: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let address, let link = navigationAction.request.url, navigationAction.targetFrame?.isMainFrame != false,
              leaves(address, to: link) else { return .allow }
        _ = await UIApplication.shared.open(link)
        return .cancel
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { problem = nil }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        let e = error as NSError
        // a link sent on to Safari ends here too, as a loading that was called off
        guard e.domain == NSURLErrorDomain, e.code != NSURLErrorCancelled else { return }
        problem = "Nest Planner did not open. \(e.localizedDescription)"
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        problem = "The iPhone closed this page, most likely because it ran out of memory."
    }
}

extension PlannerPage: WKUIDelegate {
    /// A link that asks for a new tab. Those to other sites have already gone to Safari.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        webView.load(navigationAction.request)
        return nil
    }

    /// The site asks before it deletes. Without this the answer would always be no.
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async -> Bool {
        guard let root = webView.window?.rootViewController, root.presentedViewController == nil else { return false }
        return await withCheckedContinuation { answer in
            let ask = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            ask.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in answer.resume(returning: false) })
            ask.addAction(UIAlertAction(title: "OK", style: .default) { _ in answer.resume(returning: true) })
            root.present(ask, animated: true)
        }
    }
}

/// The planner turns with the phone. Scanning is upright only.
final class Turning: NSObject, UIApplicationDelegate {
    private static var allowed = UIInterfaceOrientationMask.portrait

    static func allow(_ ways: UIInterfaceOrientationMask) {
        allowed = ways
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            scene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: ways))
        }
    }

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        Self.allowed
    }
}
