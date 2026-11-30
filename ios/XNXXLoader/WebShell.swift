import SwiftUI
import WebKit

/// Serves the bundled `Web` folder over a custom scheme so `fetch`, ES modules
/// and the GLB loader behave exactly as they do over HTTP. Loading the deck
/// with `loadFileURL` would block the manifest and model fetches.
struct WebShell: UIViewRepresentable {
    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.setURLSchemeHandler(
            BundleSchemeHandler(),
            forURLScheme: BundleSchemeHandler.scheme
        )
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.isOpaque = false
        webView.backgroundColor = .black
        webView.scrollView.backgroundColor = .black
        webView.scrollView.bounces = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.navigationDelegate = context.coordinator

        if let url = URL(string: "\(BundleSchemeHandler.scheme)://app/index.html") {
            webView.load(URLRequest(url: url))
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            let route = ExploitCompatibility.resolveCurrent()
            NSLog(
                "XNXXLoader ready · iOS %@ · %@ · %@",
                IOSVersion.current.description,
                route.chain,
                route.status.rawValue
            )
        }

        func webView(
            _ webView: WKWebView,
            didFail navigation: WKNavigation!,
            withError error: Error
        ) {
            NSLog("XNXXLoader navigation failed: %@", error.localizedDescription)
        }

        func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation!,
            withError error: Error
        ) {
            NSLog("XNXXLoader provisional navigation failed: %@", error.localizedDescription)
        }
    }
}

final class BundleSchemeHandler: NSObject, WKURLSchemeHandler {
    static let scheme = "xnxx-loader"

    private let root = Bundle.main.resourceURL?
        .appendingPathComponent("Web", isDirectory: true)
        .standardizedFileURL

    private static let mime: [String: String] = [
        "html": "text/html; charset=utf-8",
        "js": "text/javascript; charset=utf-8",
        "mjs": "text/javascript; charset=utf-8",
        "css": "text/css; charset=utf-8",
        "json": "application/json; charset=utf-8",
        "svg": "image/svg+xml",
        "png": "image/png",
        "jpg": "image/jpeg",
        "jpeg": "image/jpeg",
        "webp": "image/webp",
        "glb": "model/gltf-binary",
        "gltf": "model/gltf+json",
        "bin": "application/octet-stream",
        "xpatch": "application/octet-stream",
        "xsrc": "application/octet-stream",
        "sig": "text/plain; charset=utf-8",
        "pub": "text/plain; charset=utf-8",
        "woff2": "font/woff2",
    ]

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url else {
            task.didFailWithError(URLError(.badURL))
            return
        }
        guard let root else {
            task.didFailWithError(URLError(.fileDoesNotExist))
            return
        }

        var path = url.path
        if path.isEmpty || path == "/" {
            path = "/index.html"
        }
        let file = root
            .appendingPathComponent(String(path.dropFirst()))
            .standardizedFileURL

        guard file.path.hasPrefix(root.path) else {
            task.didFailWithError(URLError(.noPermissionsToReadFile))
            return
        }
        guard let data = try? Data(contentsOf: file) else {
            task.didFailWithError(URLError(.fileDoesNotExist))
            return
        }

        // WebKit ignores URLResponse.mimeType on custom schemes and falls back to
        // text/plain, which renders the deck as source. Only an HTTPURLResponse
        // with an explicit Content-Type header is honoured.
        let mime = Self.mime[file.pathExtension.lowercased()] ?? "application/octet-stream"
        guard let response = HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: [
                "Content-Type": mime,
                "Content-Length": String(data.count),
                "Cache-Control": "no-store",
            ]
        ) else {
            task.didFailWithError(URLError(.cannotParseResponse))
            return
        }
        task.didReceive(response)
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}
