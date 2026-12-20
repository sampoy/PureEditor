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
    let readingWidth: ReadingWidth
    let syncLine: Int
    let jumpRequest: JumpRequest?
    let isSearchVisible: Bool
    let searchQuery: String
    let searchNavigationRequest: PreviewSearchNavigationRequest?
    let onPreviewTopLineChanged: (Int) -> Void
    let onSearchResultChanged: (Int, Int) -> Void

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
        context.coordinator.syncReadingWidth()
        context.coordinator.syncSearchState()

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
        private var appliedReadingWidth: ReadingWidth?
        private var lastRenderedPayload: String = ""
        private var isShellReady = false
        private var lastAppliedSearchQuery: String = ""
        private var lastAppliedSearchVisible: Bool = false
        private var lastSearchNavID: UUID?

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
                    title: parent.documentTitle,
                    readingWidth: parent.readingWidth
                )
                appliedReadingWidth = parent.readingWidth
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

        func syncReadingWidth() {
            guard parent.fileKind == .markdown, isShellReady else { return }
            guard appliedReadingWidth != parent.readingWidth else { return }
            appliedReadingWidth = parent.readingWidth
            let cssWidth = parent.readingWidth.cssMaxWidth(for: parent.theme)
            if let data = try? JSONEncoder().encode(cssWidth),
               let encoded = String(data: data, encoding: .utf8) {
                webView?.evaluateJavaScript("window.setReadingWidth(\(encoded));", completionHandler: nil)
            }
        }

        func syncSearchState() {
            guard let webView, isShellReady else { return }

            let visible = parent.isSearchVisible
            let query = visible ? parent.searchQuery : ""

            if !visible {
                if lastAppliedSearchVisible || !lastAppliedSearchQuery.isEmpty {
                    lastAppliedSearchVisible = false
                    lastAppliedSearchQuery = ""
                    clearSearch(in: webView)
                }
                return
            }

            if !lastAppliedSearchVisible || query != lastAppliedSearchQuery {
                lastAppliedSearchVisible = true
                lastAppliedSearchQuery = query
                performSearch(query, in: webView)
                return
            }

            if let nav = parent.searchNavigationRequest, nav.id != lastSearchNavID {
                lastSearchNavID = nav.id
                navigateSearch(forward: nav.forward, query: query, in: webView)
            }
        }

        private func performSearch(_ query: String, in webView: WKWebView) {
            if parent.fileKind == .markdown {
                guard let data = try? JSONEncoder().encode(query),
                      let encoded = String(data: data, encoding: .utf8) else { return }
                webView.evaluateJavaScript("window.peSearch(\(encoded));") { [weak self] result, _ in
                    self?.handleJSSearchResult(result)
                }
            } else {
                guard !query.isEmpty else {
                    clearSearch(in: webView)
                    return
                }
                let config = WKFindConfiguration()
                config.caseSensitive = false
                config.wraps = true
                webView.find(query, configuration: config) { [weak self] result in
                    Task { @MainActor in
                        if result.matchFound {
                            self?.parent.onSearchResultChanged(1, 1)
                        } else {
                            self?.parent.onSearchResultChanged(0, 0)
                        }
                    }
                }
            }
        }

        private func navigateSearch(forward: Bool, query: String, in webView: WKWebView) {
            guard !query.isEmpty else { return }
            if parent.fileKind == .markdown {
                let flag = forward ? "true" : "false"
                webView.evaluateJavaScript("window.peSearchNavigate(\(flag));") { [weak self] result, _ in
                    self?.handleJSSearchResult(result)
                }
            } else {
                let config = WKFindConfiguration()
                config.caseSensitive = false
                config.wraps = true
                config.backwards = !forward
                webView.find(query, configuration: config) { [weak self] result in
                    Task { @MainActor in
                        if result.matchFound {
                            self?.parent.onSearchResultChanged(1, 1)
                        } else {
                            self?.parent.onSearchResultChanged(0, 0)
                        }
                    }
                }
            }
        }

        private func clearSearch(in webView: WKWebView) {
            if parent.fileKind == .markdown {
                webView.evaluateJavaScript("window.peSearchClear();", completionHandler: nil)
            } else {
                webView.evaluateJavaScript("window.getSelection()?.removeAllRanges();", completionHandler: nil)
            }
            parent.onSearchResultChanged(0, 0)
        }

        private func handleJSSearchResult(_ result: Any?) {
            guard let dict = result as? [String: Any] else { return }
            let index = (dict["index"] as? NSNumber)?.intValue ?? 0
            let count = (dict["count"] as? NSNumber)?.intValue ?? 0
            parent.onSearchResultChanged(index, count)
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
            syncReadingWidth()
            if parent.isSearchVisible, !parent.searchQuery.isEmpty {
                lastAppliedSearchQuery = ""
                syncSearchState()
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
