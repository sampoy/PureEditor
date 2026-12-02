import AppKit
import Foundation
import Observation
import UniformTypeIdentifiers

@Observable
final class DefaultAppManager {
    static let shared = DefaultAppManager()

    var isDefaultForMarkdown: Bool = false
    var currentMarkdownHandlerName: String = "未知"
    var isDefaultForHTML: Bool = false
    var currentHTMLHandlerName: String = "未知"
    var isDefaultForCertificate: Bool = false
    var currentCertificateHandlerName: String = "未知"
    var feedbackMessage: String?
    var isUpdating: Bool = false

    var isRunningFromApplications: Bool {
        Bundle.main.bundleURL.path.hasPrefix("/Applications/")
            || Bundle.main.bundleURL.path.hasPrefix(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path)
    }

    private var markdownTypes: [UTType] {
        deduplicatedTypes([
            UTType("net.daringfireball.markdown"),
            UTType(filenameExtension: "md"),
            UTType(filenameExtension: "markdown"),
            UTType(filenameExtension: "mdown"),
            UTType(filenameExtension: "mkd")
        ])
    }

    private var certificateTypes: [UTType] {
        deduplicatedTypes([
            UTType("public.x509-certificate"),
            UTType(filenameExtension: "crt"),
            UTType(filenameExtension: "pem"),
            UTType("com.sampoy.pureeditor.pem")
        ])
    }

    private func deduplicatedTypes(_ candidates: [UTType?]) -> [UTType] {
        var seen = Set<String>()
        return candidates.compactMap { type in
            guard let type, !seen.contains(type.identifier) else { return nil }
            seen.insert(type.identifier)
            return type
        }
    }

    private init() {
        refreshStatus()
    }

    func refreshStatus() {
        let primaryMDType = UTType("net.daringfireball.markdown") ?? UTType(filenameExtension: "md")
        if let mdType = primaryMDType,
           let handlerURL = NSWorkspace.shared.urlForApplication(toOpen: mdType) {
            currentMarkdownHandlerName = appDisplayName(for: handlerURL)
            isDefaultForMarkdown = matchesCurrentApp(handlerURL)
        } else {
            currentMarkdownHandlerName = "未设置"
            isDefaultForMarkdown = false
        }

        if let htmlHandler = NSWorkspace.shared.urlForApplication(toOpen: .html) {
            currentHTMLHandlerName = appDisplayName(for: htmlHandler)
            isDefaultForHTML = matchesCurrentApp(htmlHandler)
        } else {
            currentHTMLHandlerName = "未设置"
            isDefaultForHTML = false
        }

        let primaryCertType = UTType("public.x509-certificate") ?? UTType(filenameExtension: "crt")
        let pemType = UTType("com.sampoy.pureeditor.pem") ?? UTType(filenameExtension: "pem")
        if let certType = primaryCertType,
           let certHandler = NSWorkspace.shared.urlForApplication(toOpen: certType) {
            currentCertificateHandlerName = appDisplayName(for: certHandler)
            let crtMatches = matchesCurrentApp(certHandler)
            let pemMatches: Bool
            if let pemType, let pemHandler = NSWorkspace.shared.urlForApplication(toOpen: pemType) {
                pemMatches = matchesCurrentApp(pemHandler)
            } else {
                pemMatches = true
            }
            isDefaultForCertificate = crtMatches && pemMatches
        } else {
            currentCertificateHandlerName = "未设置"
            isDefaultForCertificate = false
        }
    }

    func setAsDefaultForMarkdown() {
        applyDefault(for: markdownTypes, label: "Markdown (.md)")
    }

    func setAsDefaultForHTML() {
        applyDefault(for: [.html], label: "HTML (.html)")
    }

    func setAsDefaultForCertificate() {
        applyDefault(for: certificateTypes, label: "证书文件 (.crt / .pem)")
    }

    private func applyDefault(for types: [UTType], label: String) {
        guard !isUpdating else { return }
        let appURL = Bundle.main.bundleURL
        guard appURL.pathExtension == "app" else {
            feedbackMessage = "请从打包好的 PureEditor.app 运行后再设置默认关联。"
            return
        }

        isUpdating = true
        feedbackMessage = nil

        Task {
            defer {
                self.isUpdating = false
                self.refreshStatus()
            }
            var lastError: Error?
            for type in types {
                do {
                    try await NSWorkspace.shared.setDefaultApplication(at: appURL, toOpen: type)
                } catch {
                    lastError = error
                }
            }
            self.refreshStatus()
            let succeeded: Bool = if label.contains("Markdown") {
                self.isDefaultForMarkdown
            } else if label.contains("HTML") {
                self.isDefaultForHTML
            } else {
                self.isDefaultForCertificate
            }
            if let lastError, !succeeded {
                self.feedbackMessage = "设置失败：\(lastError.localizedDescription)"
            } else {
                self.feedbackMessage = "已将 PureEditor 设为 \(label) 的默认打开方式"
            }
        }
    }

    private func matchesCurrentApp(_ url: URL) -> Bool {
        if url.standardizedFileURL == Bundle.main.bundleURL.standardizedFileURL {
            return true
        }
        if let targetBundleID = Bundle(url: url)?.bundleIdentifier,
           let ownBundleID = Bundle.main.bundleIdentifier,
           targetBundleID == ownBundleID {
            return true
        }
        return false
    }

    private func appDisplayName(for url: URL) -> String {
        url.deletingPathExtension().lastPathComponent
    }
}
