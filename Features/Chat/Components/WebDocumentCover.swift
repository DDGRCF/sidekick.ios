import WebKit
import UIKit

/// Render a single offline frame. The transcript only retains the resulting image.
@MainActor final class WebDocumentCover: NSObject, WKNavigationDelegate {
    private static var rendering = false
    private static var blocker: WKContentRuleList?
    private var finished = false

    static func render(_ source: String) async throws -> UIImage {
        while rendering { try await Task.sleep(for: .milliseconds(60)) }
        rendering = true
        defer { rendering = false }

        if blocker == nil {
            let rules = #"[{"trigger":{"url-filter":"^(https?|wss?|ftp|file):"},"action":{"type":"block"}}]"#
            blocker = try await WKContentRuleListStore.default().compileContentRuleList(
                forIdentifier: "SidekickLocalOnly", encodedContentRuleList: rules)
        }
        guard let blocker else { throw LinkError.invalid }
        try Task.checkCancellation()
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        config.userContentController.add(blocker)
        let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 400, height: 208), configuration: config)
        let delegate = WebDocumentCover()
        view.navigationDelegate = delegate
        defer { view.stopLoading(); view.navigationDelegate = nil }
        let policy = """
        <!doctype html><meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; img-src data:; base-uri 'none'; form-action 'none'">
        <meta name="viewport" content="width=device-width,initial-scale=1">
        <style>body{font:15px -apple-system;overflow:hidden}img,svg{max-width:100%;max-height:198px}</style>
        """
        view.loadHTMLString(policy + source, baseURL: nil)
        for _ in 0..<80 {
            try await Task.sleep(for: .milliseconds(50))
            if delegate.finished {
                let options = WKSnapshotConfiguration()
                options.snapshotWidth = 800
                return try await view.takeSnapshot(configuration: options)
            }
        }
        throw LinkError.timeout
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finished = true }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        navigationAction.request.url?.absoluteString == "about:blank" ? .allow : .cancel
    }
}
