import AppKit
import Foundation
import Observation
import PureEditorCore
import os

private let updateLogger = Logger(subsystem: "com.sampoy.PureEditor", category: "UpdateChecker")

@Observable
final class UpdateChecker {
    static let shared = UpdateChecker()

    static let manifestURL = URL(string: "https://pureeditor.pages.dev/version.json")!

    private enum Keys {
        static let lastCheckDate = "pureEditor.lastUpdateCheckDate"
        static let skippedVersion = "pureEditor.skippedUpdateVersion"
    }

    private let checkInterval: TimeInterval = 7 * 24 * 60 * 60 // 7 days

    var availableUpdate: UpdateManifest?
    var isChecking: Bool = false

    var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    var currentBuild: Int {
        if let raw = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
           let val = Int(raw) {
            return val
        }
        return 1
    }

    private init() {}

    func checkIfDue() {
        guard ThemeManager.shared.autoCheckUpdates else { return }
        let now = Date()
        if let lastCheck = UserDefaults.standard.object(forKey: Keys.lastCheckDate) as? Date,
           now.timeIntervalSince(lastCheck) < checkInterval {
            return
        }
        Task {
            await performCheck(userInitiated: false)
        }
    }

    func checkManually() {
        Task {
            await performCheck(userInitiated: true)
        }
    }

    func skipAvailableUpdate() {
        guard let version = availableUpdate?.version else { return }
        UserDefaults.standard.set(version, forKey: Keys.skippedVersion)
        availableUpdate = nil
    }

    func dismissBannerForSession() {
        availableUpdate = nil
    }

    func openDownloadLink() {
        guard let raw = availableUpdate?.downloadUrl, let url = URL(string: raw) else { return }
        NSWorkspace.shared.open(url)
    }

    private func performCheck(userInitiated: Bool) async {
        guard !isChecking else { return }
        isChecking = true
        defer { isChecking = false }

        var request = URLRequest(url: Self.manifestURL)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 6

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                if userInitiated {
                    showInfoAlert(title: "无法检查更新", message: "暂时无法连接到更新服务器，请稍后再试。")
                }
                return
            }

            let manifest = try JSONDecoder().decode(UpdateManifest.self, from: data)
            UserDefaults.standard.set(Date(), forKey: Keys.lastCheckDate)

            let isNewerVersion = VersionComparator.isNewer(manifest.version, than: currentVersion)
            let isSameVersionNewerBuild = VersionComparator.compare(manifest.version, currentVersion) == .orderedSame
                && manifest.build > currentBuild

            if isNewerVersion || isSameVersionNewerBuild {
                let skipped = UserDefaults.standard.string(forKey: Keys.skippedVersion)
                if userInitiated || skipped != manifest.version {
                    availableUpdate = manifest
                }
                if userInitiated {
                    showUpdateAlert(manifest)
                }
            } else if userInitiated {
                availableUpdate = nil
                showInfoAlert(
                    title: "当前已是最新版本",
                    message: "PureEditor v\(currentVersion)（构建 \(currentBuild)）已是最新版本。"
                )
            }
        } catch {
            updateLogger.debug("Update check failed: \(error.localizedDescription, privacy: .public)")
            if userInitiated {
                showInfoAlert(title: "检查更新失败", message: "请检查网络连接后重试。")
            }
        }
    }

    private func showInfoAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "好的")
        alert.runModal()
    }

    private func showUpdateAlert(_ manifest: UpdateManifest) {
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "发现新版本 PureEditor v\(manifest.version)"
        let notesText = manifest.releaseNotes.map { "• \($0)" }.joined(separator: "\n")
        alert.informativeText = "当前版本：v\(currentVersion)\n最新版本：v\(manifest.version)\n\n\(notesText)"
        alert.addButton(withTitle: "立即下载")
        alert.addButton(withTitle: "稍后提醒")
        alert.addButton(withTitle: "跳过此版本")

        let response = alert.runModal()
        switch response {
        case .alertFirstButtonReturn:
            openDownloadLink()
        case .alertThirdButtonReturn:
            skipAvailableUpdate()
        default:
            break
        }
    }
}
