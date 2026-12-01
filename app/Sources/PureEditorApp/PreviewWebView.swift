import AppKit
import PureEditorCore
import SwiftUI
import WebKit

private final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var delegate: WKScriptMessageHandler?

    init(delegate: WKScriptMessageHandler) {
        self.delegate = delegate
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        delegate?.userContentController(userContentController, didReceive: message)
    }
}

struct PreviewWebView: NSViewRepresentable {
    let fileKind: FileKind
    let rawText: String
    let renderedMarkdownBody: String
    let documentTitle: String
    let baseURL: URL?
    let theme: AppTheme
    let syncLine: Int
    let jumpRequest: JumpRequest?
    let onPreviewTopLineChanged: (Int) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.preferences.setValue(true, forKey: "developerExtrasEnabled")
        let handler = WeakScriptMessageHandler(delegate: context.coordinator)
        config.userContentController.add(handler, name: "previewScroll")

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.setValue(false, forKey: "drawsBackground")

        context.coordinator.webView = webView
        context.coordinator.loadInitialContent()
        return webView
    }

    static func dismantleNSView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "previewScroll")
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.syncContent()

        if let req = jumpRequest, req.id != context.coordinator.lastJumpID {
            context.coordinator.lastJumpID = req.id
            if let headingID = req.headingID {
                context.coordinator.scrollToHeading(headingID)
            } else {
                context.coordinator.scrollToLine(req.line)
            }
        } else if syncLine != context.coordinator.lastSyncedLine {
            context.coordinator.lastSyncedLine = syncLine
            context.coordinator.scrollToLine(syncLine)
        }
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var parent: PreviewWebView
        weak var webView: WKWebView?
        var lastJumpID: UUID?
        var lastSyncedLine: Int = 1

        private var loadedTheme: AppTheme?
        private var loadedFileKind: FileKind?
        private var loadedBaseURL: URL?
        private var lastRenderedPayload: String = ""
        private var isShellReady = false

        init(parent: PreviewWebView) {
            self.parent = parent
        }

        func loadInitialContent() {
            guard let webView else { return }
            loadedTheme = parent.theme
            loadedFileKind = parent.fileKind
            loadedBaseURL = parent.baseURL

            if parent.fileKind == .html {
                isShellReady = false
                lastRenderedPayload = parent.rawText
                webView.loadHTMLString(parent.rawText, baseURL: parent.baseURL)
            } else {
                isShellReady = false
                lastRenderedPayload = parent.renderedMarkdownBody
                let fullHTML = parent.theme.previewDocumentHTML(
                    bodyHTML: parent.renderedMarkdownBody,
                    title: parent.documentTitle
                )
                webView.loadHTMLString(fullHTML, baseURL: parent.baseURL)
            }
        }

        func syncContent() {
            guard let webView else { return }

            let needsFullReload = loadedTheme != parent.theme
                || loadedFileKind != parent.fileKind
                || loadedBaseURL != parent.baseURL

            if needsFullReload {
                loadInitialContent()
                return
            }

            if parent.fileKind == .html {
                guard parent.rawText != lastRenderedPayload else { return }
                lastRenderedPayload = parent.rawText
                webView.loadHTMLString(parent.rawText, baseURL: parent.baseURL)
            } else {
                guard parent.renderedMarkdownBody != lastRenderedPayload else { return }
                lastRenderedPayload = parent.renderedMarkdownBody
                guard isShellReady else {
                    loadInitialContent()
                    return
                }
                if let jsonData = try? JSONEncoder().encode(parent.renderedMarkdownBody),
                   let jsonString = String(data: jsonData, encoding: .utf8) {
                    webView.evaluateJavaScript("window.updateContent(\(jsonString));", completionHandler: nil)
                }
            }
        }

        func scrollToLine(_ line: Int) {
            guard parent.fileKind == .markdown, isShellReady else { return }
            webView?.evaluateJavaScript("window.scrollToLine(\(line));", completionHandler: nil)
        }

        func scrollToHeading(_ headingID: String) {
            guard parent.fileKind == .markdown, isShellReady else { return }
            if let data = try? JSONEncoder().encode(headingID),
               let encoded = String(data: data, encoding: .utf8) {
                webView?.evaluateJavaScript("window.scrollToHeading(\(encoded));", completionHandler: nil)
            }
        }

        // MARK: - WKScriptMessageHandler

        func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {
            guard message.name == "previewScroll" else { return }
            if let num = message.body as? NSNumber {
                let line = max(1, num.intValue)
                parent.onPreviewTopLineChanged(line)
            }
        }

        // MARK: - WKNavigationDelegate

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isShellReady = true
            if parent.fileKind == .markdown, parent.renderedMarkdownBody != lastRenderedPayload {
                syncContent()
            }
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction
        ) async -> WKNavigationActionPolicy {
            if navigationAction.navigationType == .linkActivated,
               let url = navigationAction.request.url {
                if url.scheme == "http" || url.scheme == "https" || url.scheme == "mailto" {
                    NSWorkspace.shared.open(url)
                    return .cancel
                }
            }
            return .allow
        }
    }
}
