import AppKit
import Foundation
import WebKit

@MainActor
final class PDFExporter: NSObject, WKNavigationDelegate {
    private static var activeExporters: [ObjectIdentifier: PDFExporter] = [:]

    private let webView: WKWebView
    private let destinationURL: URL
    private let completion: (Result<URL, Error>) -> Void

    static func export(
        html: String,
        baseURL: URL?,
        to destinationURL: URL,
        completion: @escaping (Result<URL, Error>) -> Void
    ) {
        let exporter = PDFExporter(destinationURL: destinationURL, completion: completion)
        let key = ObjectIdentifier(exporter)
        activeExporters[key] = exporter
        exporter.webView.loadHTMLString(html, baseURL: baseURL)
    }

    private init(destinationURL: URL, completion: @escaping (Result<URL, Error>) -> Void) {
        self.destinationURL = destinationURL
        self.completion = completion
        let config = WKWebViewConfiguration()
        // Standard A4-width viewport for clean, consistent PDF typography
        self.webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 794, height: 1123), configuration: config)
        super.init()
        self.webView.navigationDelegate = self
    }

    private func finish(_ result: Result<URL, Error>) {
        let key = ObjectIdentifier(self)
        Self.activeExporters.removeValue(forKey: key)
        completion(result)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        // Give WebKit one layout pass before capturing PDF
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            guard let self else { return }
            let pdfConfig = WKPDFConfiguration()
            self.webView.createPDF(configuration: pdfConfig) { result in
                Task { @MainActor in
                    switch result {
                    case .success(let data):
                        do {
                            try data.write(to: self.destinationURL, options: .atomic)
                            self.finish(.success(self.destinationURL))
                        } catch {
                            self.finish(.failure(error))
                        }
                    case .failure(let error):
                        self.finish(.failure(error))
                    }
                }
            }
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finish(.failure(error))
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finish(.failure(error))
    }
}
