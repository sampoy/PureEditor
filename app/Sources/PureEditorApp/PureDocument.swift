import AppKit
import Foundation
import Observation
import PureEditorCore
import UniformTypeIdentifiers

enum SidebarTab: String, CaseIterable, Identifiable {
    case outline
    case files

    var id: String { rawValue }

    var label: String {
        switch self {
        case .outline: "大纲"
        case .files: "文件"
        }
    }
}

struct SiblingFileItem: Identifiable, Equatable {
    let url: URL
    let name: String
    let fileKind: FileKind
    let isCurrent: Bool

    var id: URL { url }
}

struct JumpRequest: Equatable {
    let id = UUID()
    let line: Int
    let headingID: String?
    let anchor: String?

    init(line: Int, headingID: String? = nil, anchor: String? = nil) {
        self.line = line
        self.headingID = headingID
        self.anchor = anchor
    }
}

struct PreviewScrollSync: Equatable {
    let id = UUID()
    let line: Int
}

enum FormatAction: Equatable {
    case bold
    case italic
    case inlineCode
    case link
    case table
}

struct FormatRequest: Equatable {
    let id = UUID()
    let action: FormatAction
}

struct PreviewSearchNavigationRequest: Equatable {
    let id = UUID()
    let forward: Bool
}

@Observable
final class DocumentViewModel {
    var text: String {
        didSet {
            guard text != oldValue else { return }
            if !suppressChangeCallback {
                onTextEdited?()
            }
            refreshDerivedState()
        }
    }

    var fileURL: URL? {
        didSet {
            if let fileURL {
                fileKind = FileKind.detect(from: fileURL)
            } else {
                fileKind = FileKind.detect(fileExtension: (customUntitledName as NSString).pathExtension)
            }
            refreshDerivedState()
            refreshSiblingFiles()
        }
    }

    var customUntitledName: String = "未命名.md" {
        didSet {
            if fileURL == nil {
                let ext = (customUntitledName as NSString).pathExtension
                let detected = ext.isEmpty ? FileKind.markdown : FileKind.detect(fileExtension: ext)
                if detected != fileKind {
                    fileKind = detected
                    if !detected.supportsPreview {
                        viewMode = .sourceOnly
                    }
                    refreshDerivedState()
                }
            }
        }
    }

    var directoryOverrideURL: URL? {
        didSet {
            refreshSiblingFiles()
        }
    }

    var fileKind: FileKind
    var viewMode: ViewMode
    var sidebarVisible: Bool = true
    var sidebarTab: SidebarTab = .outline
    var tocItems: [TOCItem] = []
    var activeHeadingID: String?
    var siblingFiles: [SiblingFileItem] = []
    var isEdited: Bool = false
    var topVisibleLine: Int = 1 {
        didSet {
            updateActiveHeading(forLine: topVisibleLine)
        }
    }

    var jumpRequest: JumpRequest?
    var previewScrollSync: PreviewScrollSync?
    var formatRequest: FormatRequest?
    var focusEditorRequestID: UUID?
    var beginRenameTitleRequestID: UUID?
    var isPreviewSearchVisible: Bool = false
    var previewSearchQuery: String = ""
    var previewSearchMatchIndex: Int = 0
    var previewSearchMatchCount: Int = 0
    var previewSearchFocusRequestID: UUID?
    var previewSearchNavigationRequest: PreviewSearchNavigationRequest?
    var statusMessage: String?
    var externalChangeNotice: String?
    var derNoticeMessage: String?
    var isBinaryReadOnly: Bool = false
    var isWelcomeDocument: Bool = false

    var renderedHTMLBody: String = ""
    var lineCount: Int = 1
    var characterCount: Int = 0
    var cursorLine: Int = 1
    var cursorColumn: Int = 1

    var onTextEdited: (() -> Void)?
    var onOpenFile: ((URL, Bool) -> Void)?
    var onOpenLocalLink: ((URL, Bool, String?) -> Void)?
    var onCreateSiblingFile: (() -> Void)?
    var onRenameDocument: ((String) -> Void)?
    var onSaveRequested: (() -> Void)?
    var onSaveAsRequested: (() -> Void)?
    var onExportHTML: (() -> Void)?
    var onExportPDF: (() -> Void)?
    var onReloadFromDisk: (() -> Void)?
    var onDismissExternalChangeNotice: (() -> Void)?

    private var suppressChangeCallback = false
    private var statusClearWorkItem: DispatchWorkItem?

    init(
        text: String,
        fileURL: URL?,
        untitledName: String = "未命名.md",
        initialViewMode: ViewMode? = nil
    ) {
        self.text = text
        self.fileURL = fileURL
        self.customUntitledName = untitledName
        let detected: FileKind
        if let fileURL {
            detected = FileKind.detect(from: fileURL)
        } else {
            let ext = (untitledName as NSString).pathExtension
            detected = ext.isEmpty ? .markdown : FileKind.detect(fileExtension: ext)
        }
        self.fileKind = detected
        self.viewMode = initialViewMode ?? detected.defaultViewMode
        self.sidebarTab = detected.supportsOutline ? .outline : .files
        refreshDerivedState()
        refreshSiblingFiles()
    }

    var displayTitle: String {
        fileURL?.lastPathComponent ?? customUntitledName
    }

    var currentDirectoryURL: URL? {
        fileURL?.deletingLastPathComponent() ?? directoryOverrideURL
    }

    var estimatedReadingMinutes: Int {
        max(1, Int(ceil(Double(max(1, characterCount)) / 380.0)))
    }

    func loadExternalText(
        _ newText: String,
        url: URL?,
        overrideViewMode: ViewMode? = nil,
        derNoticeMessage: String? = nil,
        isBinaryReadOnly: Bool = false
    ) {
        suppressChangeCallback = true
        self.isWelcomeDocument = false
        self.fileURL = url
        let detected = FileKind.detect(from: url)
        self.fileKind = detected
        let preferredMode: ViewMode = (detected == .markdown) ? ThemeManager.shared.defaultOpenViewMode : .sourceOnly
        self.viewMode = overrideViewMode ?? preferredMode
        self.sidebarTab = detected.supportsOutline ? .outline : .files
        self.derNoticeMessage = derNoticeMessage
        self.isBinaryReadOnly = isBinaryReadOnly
        self.text = newText
        suppressChangeCallback = false
        refreshDerivedState()
        refreshSiblingFiles()
    }

    func refreshDerivedState() {
        characterCount = text.count
        lineCount = max(1, text.reduce(into: 1) { count, ch in
            if ch == "\n" { count += 1 }
        })

        if fileKind == .markdown {
            tocItems = TOCExtractor.extract(from: text)
            renderedHTMLBody = MarkdownParser.renderHTMLBody(from: text)
            updateActiveHeading(forLine: topVisibleLine)
        } else {
            tocItems = []
            activeHeadingID = nil
            renderedHTMLBody = ""
        }
    }

    func refreshSiblingFiles() {
        guard let dirURL = currentDirectoryURL else {
            siblingFiles = []
            return
        }
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(
            at: dirURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isHiddenKey],
            options: [.skipsHiddenFiles]
        ) else {
            siblingFiles = []
            return
        }

        let currentStandardized = fileURL?.standardizedFileURL
        let items: [SiblingFileItem] = urls.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey]),
                  values.isRegularFile == true else {
                return nil
            }
            let ext = url.pathExtension.lowercased()
            guard FileKind.supportedExtensions.contains(ext) else {
                return nil
            }
            return SiblingFileItem(
                url: url,
                name: url.lastPathComponent,
                fileKind: FileKind.detect(fileExtension: ext),
                isCurrent: url.standardizedFileURL == currentStandardized
            )
        }
        .sorted { lhs, rhs in
            lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }

        siblingFiles = items
    }

    func jumpTo(item: TOCItem) {
        activeHeadingID = item.id
        jumpRequest = JumpRequest(line: item.line, headingID: item.id)
    }

    func jumpToFragment(_ rawFragment: String) {
        let decoded = (rawFragment.removingPercentEncoding ?? rawFragment)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !decoded.isEmpty else { return }

        if let lineNum = Self.parseLineNumber(from: decoded) {
            let clamped = max(1, min(lineNum, lineCount))
            previewScrollSync = PreviewScrollSync(line: clamped)
            jumpRequest = JumpRequest(line: clamped)
            return
        }

        if let matchedTOC = matchHeading(forFragment: decoded) {
            activeHeadingID = matchedTOC.id
            previewScrollSync = PreviewScrollSync(line: matchedTOC.line)
            jumpRequest = JumpRequest(line: matchedTOC.line, headingID: matchedTOC.id, anchor: decoded)
        } else {
            jumpRequest = JumpRequest(line: 1, headingID: nil, anchor: decoded)
        }
    }

    private static func parseLineNumber(from fragment: String) -> Int? {
        let trimmed = fragment.trimmingCharacters(in: .whitespaces)
        guard let regex = try? NSRegularExpression(pattern: #"^[lL](\d+)(?:-[lL]?\d+)?$"#),
              let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
              let range = Range(match.range(at: 1), in: trimmed) else {
            return nil
        }
        return Int(trimmed[range])
    }

    private func matchHeading(forFragment fragment: String) -> TOCItem? {
        if let byID = tocItems.first(where: { $0.id == fragment }) {
            return byID
        }
        let targetSlug = MarkdownParser.githubSlug(for: fragment)
        let lowerFrag = fragment.lowercased()
        var seen: [String: Int] = [:]
        for item in tocItems {
            let base = MarkdownParser.githubSlug(for: item.title)
            let count = seen[base, default: 0]
            seen[base] = count + 1
            let slug = count == 0 ? base : "\(base)-\(count)"
            if slug == targetSlug || slug == lowerFrag {
                return item
            }
        }
        return nil
    }

    func syncEditorFromPreview(line: Int) {
        updateActiveHeading(forLine: line)
        previewScrollSync = PreviewScrollSync(line: line)
    }

    func requestFormat(_ action: FormatAction) {
        formatRequest = FormatRequest(action: action)
    }

    func requestEditorFocus() {
        focusEditorRequestID = UUID()
    }

    func openPreviewSearch() {
        isPreviewSearchVisible = true
        previewSearchFocusRequestID = UUID()
    }

    func closePreviewSearch() {
        isPreviewSearchVisible = false
        previewSearchMatchIndex = 0
        previewSearchMatchCount = 0
    }

    func navigatePreviewSearch(forward: Bool) {
        guard isPreviewSearchVisible else {
            openPreviewSearch()
            return
        }
        guard !previewSearchQuery.isEmpty else {
            previewSearchFocusRequestID = UUID()
            return
        }
        previewSearchNavigationRequest = PreviewSearchNavigationRequest(forward: forward)
    }

    func requestBeginRenameTitle() {
        beginRenameTitleRequestID = UUID()
    }

    func showStatusMessage(_ message: String) {
        statusClearWorkItem?.cancel()
        statusMessage = message
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.statusMessage = nil
            }
        }
        statusClearWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4, execute: item)
    }

    func chooseFolderForSidebar() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "选择文件夹"
        if panel.runModal() == .OK, let url = panel.url {
            directoryOverrideURL = url
        }
    }

    private func updateActiveHeading(forLine line: Int) {
        guard !tocItems.isEmpty else {
            activeHeadingID = nil
            return
        }
        var active = tocItems.first?.id
        for item in tocItems {
            if item.line <= line + 1 {
                active = item.id
            } else {
                break
            }
        }
        activeHeadingID = active
    }
}

@objc(PureDocument)
final class PureDocument: NSDocument {
    let viewModel: DocumentViewModel

    nonisolated(unsafe) private var fileMonitorSource: DispatchSourceFileSystemObject?
    private var fileMonitorFD: Int32 = -1
    private var monitoredFilePath: String?
    private var fileMonitorDebounceWorkItem: DispatchWorkItem?
    private var lastKnownDiskModificationDate: Date?
    private var isInternalFileMutation = false

    nonisolated static let allSupportedTypes: [String] = [
        "net.daringfireball.markdown",
        "public.html",
        "public.x509-certificate",
        "com.sampoy.pureeditor.pem",
        "com.sampoy.pureeditor.key",
        "com.sampoy.pureeditor.csr",
        "com.sampoy.pureeditor.pub",
        "public.css",
        "public.php-script",
        "public.plain-text",
        "public.source-code",
        "public.json",
        "public.xml"
    ]

    static let welcomeMarkdown = """
    # 欢迎使用 PureEditor

    **PureEditor** 是一款轻量、原生的 macOS Markdown 与代码编辑器，支持**左源码 + 右实时预览**双向同步体验。

    ## 核心特性

    - **左右分栏实时预览**：边写边看，支持双向同步滚动与一键切换视图（`⌘ 1 / 2 / 3`）
    - **三套内置主题**：苹果原生极简（默认）、类 Bear 精致阅读、类 Linear 现代极客
    - **可折叠侧边栏**：支持标题大纲跳转与同目录文件智能切换（`⌘ \\`）
    - **多文件智能适配**：`.md` 支持默认预览/分栏，`.html` / `.crt` / `.pem` / `.key` / `.php` / `.css` / `.js` 默认直进源码模式轻编辑
    - **点击文件名直接改名**：点击左上角文件名可直接修改名称和后缀，自动切换语法高亮

    ## 排版示例

    > 简洁、顺手、启动秒开。按下 `⌘ N` 即可新建一张纯空白文档开始写作。

    ### 任务列表

    - [x] 原生 macOS 统一标题栏与文件关联
    - [x] Markdown 语法高亮、双向同步滚动与一键导出 HTML / PDF
    - [x] 支持 `.crt` / `.pem` / `.cer` / `.key` / `.csr` / `.pub` 证书与密钥文件打开和 PEM 语法高亮
    - [ ] 按 `⌘ ,` 打开设置，一键将 PureEditor 设为 `.md` 或 `.crt`/`.pem` 默认打开方式

    ### 代码高亮

    ```swift
    struct PureEditor {
        let name = "PureEditor"
        let version = "1.3"
        let themes = ["Apple", "Bear", "Linear"]
    }
    ```

    ### 表格支持

    | 文件类型 | 默认视图 | 特色功能 |
    | :--- | :---: | :--- |
    | Markdown (`.md`) | 纯预览 / 分栏 | 实时预览、目录大纲、导出 HTML/PDF |
    | HTML (`.html`) | 源码模式（可切预览） | 语法高亮、随时切分栏实时网页预览 |
    | 证书 / 密钥 (`.crt` / `.pem` / `.key`) | 源码模式 | PEM 语法高亮、DER 二进制安全防护 |
    | PHP / CSS / JS | 源码模式 | 语法高亮、行号、原生查找替换 |

    ---

    ## 关于作者与反馈

    PureEditor 由 **[@sampoy](https://sampoy.cn)** 独立设计与开发。如果你在使用过程中有任何建议、问题反馈或交流想法，欢迎访问个人主页联系我：[https://sampoy.cn](https://sampoy.cn)
    """

    /// Default new document (`⌘ N`): clean blank `.md` in source-only mode ready for immediate typing
    override init() {
        self.viewModel = DocumentViewModel(
            text: "",
            fileURL: nil,
            untitledName: "未命名.md",
            initialViewMode: .sourceOnly
        )
        super.init()
        wireCallbacks()
        viewModel.requestEditorFocus()
    }

    static func makeWelcomeDocument() -> PureDocument {
        let doc = PureDocument(
            initialText: welcomeMarkdown,
            untitledName: "欢迎使用 PureEditor.md",
            viewMode: ThemeManager.shared.defaultOpenViewMode
        )
        doc.viewModel.isWelcomeDocument = true
        return doc
    }

    private init(initialText: String, untitledName: String, viewMode: ViewMode) {
        self.viewModel = DocumentViewModel(
            text: initialText,
            fileURL: nil,
            untitledName: untitledName,
            initialViewMode: viewMode
        )
        super.init()
        wireCallbacks()
        updateChangeCount(.changeCleared)
        viewModel.isEdited = false
    }

    private func wireCallbacks() {
        viewModel.onTextEdited = { [weak self] in
            guard let self else { return }
            self.updateChangeCount(.changeDone)
            self.viewModel.isEdited = self.isDocumentEdited
        }
        viewModel.onOpenFile = { [weak self] url, forceNewTab in
            self?.openSiblingFile(url, forceNewTab: forceNewTab)
        }
        viewModel.onOpenLocalLink = { [weak self] url, forceNewTab, fragment in
            self?.openSiblingFile(url, forceNewTab: forceNewTab, fragment: fragment)
        }
        viewModel.onCreateSiblingFile = { [weak self] in
            self?.createSiblingFile()
        }
        viewModel.onRenameDocument = { [weak self] newName in
            self?.renameDocument(to: newName)
        }
        viewModel.onSaveRequested = { [weak self] in
            self?.saveDocumentNow()
        }
        viewModel.onSaveAsRequested = { [weak self] in
            self?.saveAs(nil)
        }
        viewModel.onExportHTML = { [weak self] in
            self?.exportHTMLDocument()
        }
        viewModel.onExportPDF = { [weak self] in
            self?.exportPDFDocument()
        }
        viewModel.onReloadFromDisk = { [weak self] in
            self?.reloadFromDisk(userInitiated: true)
        }
        viewModel.onDismissExternalChangeNotice = { [weak self] in
            self?.viewModel.externalChangeNotice = nil
        }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleWindowDidBecomeKey(_:)),
            name: NSWindow.didBecomeKeyNotification,
            object: nil
        )
    }

    @objc private func handleWindowDidBecomeKey(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
              windowControllers.contains(where: { $0.window === window }) else {
            return
        }
        checkExternalFileModification()
    }

    deinit {
        fileMonitorSource?.cancel()
    }

    override func close() {
        stopMonitoringFileChanges()
        NotificationCenter.default.removeObserver(self, name: NSWindow.didBecomeKeyNotification, object: nil)
        super.close()
    }

    nonisolated override class var autosavesInPlace: Bool { false }

    nonisolated override class var readableTypes: [String] { allSupportedTypes }

    nonisolated override class var writableTypes: [String] { allSupportedTypes }

    nonisolated override func writableTypes(for saveOperation: NSDocument.SaveOperationType) -> [String] {
        Self.allSupportedTypes
    }

    nonisolated override var fileURL: URL? {
        get { super.fileURL }
        set {
            super.fileURL = newValue
            let updatedURL = newValue
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.viewModel.fileURL = updatedURL
                self.syncWindowTitles()
                self.startMonitoringFileChanges(for: updatedURL)
            }
        }
    }

    override var displayName: String! {
        get { viewModel.displayTitle }
        set { super.displayName = newValue }
    }

    private func syncWindowTitles() {
        for wc in windowControllers {
            wc.window?.representedURL = fileURL
            wc.window?.title = viewModel.displayTitle
        }
    }

    override func makeWindowControllers() {
        let controller = EditorWindowController(document: self)
        addWindowController(controller)
    }

    private var defaultSaveDirectoryURL: URL? {
        viewModel.currentDirectoryURL
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
    }

    override func prepareSavePanel(_ savePanel: NSSavePanel) -> Bool {
        savePanel.nameFieldStringValue = viewModel.displayTitle
        if let dir = defaultSaveDirectoryURL {
            savePanel.directoryURL = dir
        }
        return true
    }

    nonisolated private static func decodeFileData(
        _ data: Data,
        url: URL?,
        typeName: String
    ) -> (text: String, derNotice: String?, isBinaryReadOnly: Bool) {
        let isCertType = FileKind.detect(from: url).isCertificate
            || typeName == "public.x509-certificate"
            || typeName.hasPrefix("com.sampoy.pureeditor.")

        if isCertType {
            switch CertificateHelper.decodeCertificateData(data) {
            case .pemText(let text):
                return (text, nil, false)
            case .derCertificate(let pemText):
                return (
                    pemText,
                    "检测到 DER 二进制证书，已自动解码为 PEM 文本显示；直接保存将以 PEM 格式写入，或点击「另存为」保留原文件。",
                    false
                )
            case .unsupportedBinary:
                let notice = "检测到二进制 DER 文件，为避免损坏原文件已启用只读保护。"
                let placeholder = "# 该文件为二进制 DER 格式（非标准 X.509 证书或已加密容器）。\n# 为避免破坏原文件，PureEditor 已阻止直接覆盖保存。\n"
                return (placeholder, notice, true)
            }
        }

        let decoded = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .utf16)
            ?? String(decoding: data, as: UTF8.self)
        return (decoded, nil, false)
    }

    override func data(ofType typeName: String) throws -> Data {
        if viewModel.isBinaryReadOnly {
            throw NSError(
                domain: "com.sampoy.PureEditor",
                code: 1001,
                userInfo: [NSLocalizedDescriptionKey: "当前文件为只读保护的二进制 DER 文件，无法直接覆盖保存。"]
            )
        }
        guard let data = viewModel.text.data(using: .utf8) else {
            throw NSError(domain: NSCocoaErrorDomain, code: NSFileWriteInapplicableStringEncodingError)
        }
        return data
    }

    nonisolated override func read(from data: Data, ofType typeName: String) throws {
        let currentURL = self.fileURL
        let result = Self.decodeFileData(data, url: currentURL, typeName: typeName)
        MainActor.assumeIsolated {
            self.viewModel.loadExternalText(
                result.text,
                url: currentURL,
                derNoticeMessage: result.derNotice,
                isBinaryReadOnly: result.isBinaryReadOnly
            )
            self.viewModel.isEdited = false
        }
    }

    override func save(to url: URL, ofType typeName: String, for saveOperation: NSDocument.SaveOperationType, completionHandler: @escaping (Error?) -> Void) {
        isInternalFileMutation = true
        super.save(to: url, ofType: typeName, for: saveOperation) { [weak self] error in
            Task { @MainActor [weak self] in
                guard let self else {
                    completionHandler(error)
                    return
                }
                if error == nil {
                    self.viewModel.isEdited = false
                    self.viewModel.externalChangeNotice = nil
                    self.viewModel.fileURL = url
                    self.lastKnownDiskModificationDate = Self.diskModificationDate(for: url)
                    self.startMonitoringFileChanges(for: url)
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                    self?.isInternalFileMutation = false
                }
                completionHandler(error)
            }
        }
    }

    override func updateChangeCount(_ change: NSDocument.ChangeType) {
        super.updateChangeCount(change)
        viewModel.isEdited = isDocumentEdited
    }

    // MARK: - Inline Rename (Supports Extension Changes)

    func renameDocument(to rawName: String) {
        let cleaned = rawName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")

        guard !cleaned.isEmpty, cleaned != viewModel.displayTitle else { return }

        if let oldURL = fileURL {
            let newURL = oldURL.deletingLastPathComponent().appendingPathComponent(cleaned)
            guard newURL.standardizedFileURL != oldURL.standardizedFileURL else { return }

            let fm = FileManager.default
            // Prevent accidental overwrite of a different existing file
            let isCaseOnlyRename = oldURL.lastPathComponent.lowercased() == cleaned.lowercased()
            if !isCaseOnlyRename && fm.fileExists(atPath: newURL.path) {
                viewModel.showStatusMessage("同名文件已存在")
                return
            }

            do {
                isInternalFileMutation = true
                defer {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                        self?.isInternalFileMutation = false
                    }
                }
                try fm.moveItem(at: oldURL, to: newURL)
                let detectedType = (try? NSDocumentController.shared.typeForContents(of: newURL)) ?? "public.plain-text"
                self.fileType = detectedType
                self.fileURL = newURL
                self.viewModel.fileURL = newURL
                self.lastKnownDiskModificationDate = Self.diskModificationDate(for: newURL)
                if !self.viewModel.fileKind.supportsPreview {
                    self.viewModel.viewMode = .sourceOnly
                }
                self.syncWindowTitles()
                self.viewModel.refreshSiblingFiles()
                self.viewModel.showStatusMessage("已重命名为 \(cleaned)")
            } catch {
                NSApp.presentError(error)
            }
        } else {
            // Unsaved document: update virtual name + immediately adapt syntax highlighting & mode
            viewModel.customUntitledName = cleaned
            let ext = (cleaned as NSString).pathExtension.lowercased()
            if !ext.isEmpty {
                let fakeURL = URL(fileURLWithPath: "/tmp/\(cleaned)")
                self.fileType = (try? NSDocumentController.shared.typeForContents(of: fakeURL)) ?? "public.plain-text"
            }
            syncWindowTitles()
            viewModel.showStatusMessage("已更名为 \(cleaned)")
        }
    }

    // MARK: - External File Change Monitoring

    private static func diskModificationDate(for url: URL) -> Date? {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }

    private func stopMonitoringFileChanges() {
        fileMonitorDebounceWorkItem?.cancel()
        fileMonitorDebounceWorkItem = nil
        if let source = fileMonitorSource {
            source.cancel()
            fileMonitorSource = nil
        }
        monitoredFilePath = nil
    }

    private func startMonitoringFileChanges(for url: URL?) {
        guard let url, url.isFileURL else {
            stopMonitoringFileChanges()
            lastKnownDiskModificationDate = nil
            return
        }
        let path = url.standardizedFileURL.path
        if monitoredFilePath == path, fileMonitorSource != nil {
            return
        }
        stopMonitoringFileChanges()

        lastKnownDiskModificationDate = Self.diskModificationDate(for: url)
        let fd = open(path, O_EVTONLY)
        guard fd >= 0 else { return }

        fileMonitorFD = fd
        monitoredFilePath = path

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename, .delete, .attrib, .extend],
            queue: DispatchQueue.global(qos: .utility)
        )
        source.setEventHandler { [weak self] in
            let flags = source.data
            Task { @MainActor [weak self] in
                guard let self else { return }
                let needsReopen = flags.contains(.rename) || flags.contains(.delete)
                self.scheduleExternalFileCheck(reopenWatcher: needsReopen)
            }
        }
        source.setCancelHandler { [fd] in
            Darwin.close(fd)
        }
        fileMonitorSource = source
        source.resume()
    }

    private func scheduleExternalFileCheck(reopenWatcher: Bool) {
        fileMonitorDebounceWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if reopenWatcher, let currentURL = self.fileURL {
                    self.stopMonitoringFileChanges()
                    self.startMonitoringFileChanges(for: currentURL)
                }
                self.checkExternalFileModification()
            }
        }
        fileMonitorDebounceWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: work)
    }

    private func checkExternalFileModification() {
        guard !isInternalFileMutation,
              let url = fileURL,
              FileManager.default.fileExists(atPath: url.path) else {
            return
        }

        let currentModDate = Self.diskModificationDate(for: url)
        if let currentModDate, let lastKnown = lastKnownDiskModificationDate, currentModDate == lastKnown {
            return
        }

        guard let data = try? Data(contentsOf: url) else { return }
        let detectedType = fileType ?? ((try? NSDocumentController.shared.typeForContents(of: url)) ?? "public.plain-text")
        let decoded = Self.decodeFileData(data, url: url, typeName: detectedType)

        if decoded.text == viewModel.text {
            lastKnownDiskModificationDate = currentModDate
            fileModificationDate = currentModDate
            viewModel.externalChangeNotice = nil
            return
        }

        lastKnownDiskModificationDate = currentModDate

        if !isDocumentEdited {
            applyReloadedContent(decoded, url: url, modDate: currentModDate, statusMessage: "文件已在外部更新，已自动刷新")
        } else {
            viewModel.externalChangeNotice = "文件已在外部被修改，是否放弃当前未保存更改并重新加载？"
        }
    }

    func reloadFromDisk(userInitiated: Bool) {
        guard let url = fileURL, FileManager.default.fileExists(atPath: url.path) else {
            viewModel.externalChangeNotice = nil
            viewModel.showStatusMessage("文件已不存在于磁盘")
            return
        }
        do {
            let data = try Data(contentsOf: url)
            let detectedType = fileType ?? ((try? NSDocumentController.shared.typeForContents(of: url)) ?? "public.plain-text")
            let decoded = Self.decodeFileData(data, url: url, typeName: detectedType)
            let modDate = Self.diskModificationDate(for: url)
            applyReloadedContent(
                decoded,
                url: url,
                modDate: modDate,
                statusMessage: userInitiated ? "已从磁盘重新加载" : "文件已在外部更新，已自动刷新"
            )
        } catch {
            NSApp.presentError(error)
        }
    }

    private func applyReloadedContent(
        _ decoded: (text: String, derNotice: String?, isBinaryReadOnly: Bool),
        url: URL,
        modDate: Date?,
        statusMessage: String
    ) {
        let preservedLine = viewModel.topVisibleLine
        let currentMode = viewModel.viewMode
        self.fileModificationDate = modDate
        self.lastKnownDiskModificationDate = modDate
        self.viewModel.externalChangeNotice = nil
        self.viewModel.loadExternalText(
            decoded.text,
            url: url,
            overrideViewMode: currentMode,
            derNoticeMessage: decoded.derNotice,
            isBinaryReadOnly: decoded.isBinaryReadOnly
        )
        self.viewModel.isEdited = false
        self.updateChangeCount(.changeCleared)
        self.undoManager?.removeAllActions()
        if preservedLine > 1 {
            let clamped = min(preservedLine, self.viewModel.lineCount)
            self.viewModel.previewScrollSync = PreviewScrollSync(line: clamped)
            self.viewModel.jumpRequest = JumpRequest(line: clamped)
        }
        self.viewModel.showStatusMessage(statusMessage)
    }

    // MARK: - Smart Sibling File Switching & Blank Sibling Creation

    func openSiblingFile(
        _ url: URL,
        forceNewTab: Bool,
        overrideViewMode: ViewMode? = nil,
        beginRename: Bool = false,
        fragment: String? = nil
    ) {
        let targetURL = url.standardizedFileURL

        if let existing = NSDocumentController.shared.document(for: targetURL) as? PureDocument {
            if existing !== self {
                existing.showWindows()
            }
            if let fragment, !fragment.isEmpty {
                existing.viewModel.jumpToFragment(fragment)
            }
            return
        }

        if !forceNewTab && !isDocumentEdited {
            do {
                let data = try Data(contentsOf: targetURL)
                let detectedType = (try? NSDocumentController.shared.typeForContents(of: targetURL)) ?? "public.plain-text"
                let result = Self.decodeFileData(data, url: targetURL, typeName: detectedType)
                let modDate = (try? targetURL.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate

                self.fileType = detectedType
                self.fileModificationDate = modDate
                self.lastKnownDiskModificationDate = modDate
                self.fileURL = targetURL
                self.viewModel.externalChangeNotice = nil
                self.viewModel.loadExternalText(
                    result.text,
                    url: targetURL,
                    overrideViewMode: overrideViewMode,
                    derNoticeMessage: result.derNotice,
                    isBinaryReadOnly: result.isBinaryReadOnly
                )
                self.viewModel.isEdited = false
                self.updateChangeCount(.changeCleared)
                self.undoManager?.removeAllActions()
                NSDocumentController.shared.noteNewRecentDocumentURL(targetURL)
                syncWindowTitles()
                if let fragment, !fragment.isEmpty {
                    viewModel.jumpToFragment(fragment)
                }
                if beginRename {
                    viewModel.requestBeginRenameTitle()
                }
            } catch {
                NSApp.presentError(error)
            }
        } else {
            NSDocumentController.shared.openDocument(withContentsOf: targetURL, display: true) { doc, _, _ in
                Task { @MainActor in
                    guard let pureDoc = doc as? PureDocument else { return }
                    if let mode = overrideViewMode {
                        pureDoc.viewModel.viewMode = mode
                    }
                    if let fragment, !fragment.isEmpty {
                        pureDoc.viewModel.jumpToFragment(fragment)
                    }
                    if beginRename {
                        pureDoc.viewModel.requestBeginRenameTitle()
                    }
                }
            }
        }
    }

    /// Creates a clean blank `.md` file directly in the current directory without popping up a save dialog,
    /// opens it in Source Mode, and enters inline rename on the top filename.
    func createSiblingFile() {
        guard let dirURL = viewModel.currentDirectoryURL else {
            NSDocumentController.shared.newDocument(nil)
            return
        }

        let fm = FileManager.default
        var candidateName = "未命名.md"
        var index = 2
        while fm.fileExists(atPath: dirURL.appendingPathComponent(candidateName).path) {
            candidateName = "未命名 \(index).md"
            index += 1
        }
        let targetURL = dirURL.appendingPathComponent(candidateName)

        do {
            try "".write(to: targetURL, atomically: true, encoding: .utf8)
            viewModel.refreshSiblingFiles()
            openSiblingFile(
                targetURL,
                forceNewTab: isDocumentEdited,
                overrideViewMode: .sourceOnly,
                beginRename: true
            )
        } catch {
            NSApp.presentError(error)
        }
    }

    // MARK: - Save & Export

    func saveDocumentNow() {
        if viewModel.isBinaryReadOnly {
            viewModel.showStatusMessage("二进制 DER 文件已只读保护，未覆盖保存")
            return
        }
        if let url = fileURL {
            let typeName = fileType ?? "public.plain-text"
            save(to: url, ofType: typeName, for: .saveOperation) { [weak self] error in
                Task { @MainActor in
                    guard let self else { return }
                    if let error {
                        NSApp.presentError(error)
                    } else {
                        self.updateChangeCount(.changeCleared)
                        self.viewModel.isEdited = false
                        self.viewModel.showStatusMessage("已保存")
                    }
                }
            }
        } else {
            let panel = NSSavePanel()
            panel.nameFieldStringValue = viewModel.displayTitle
            if let dir = defaultSaveDirectoryURL {
                panel.directoryURL = dir
            }
            panel.prompt = "保存"

            let handleSave: (NSApplication.ModalResponse) -> Void = { [weak self] response in
                guard response == .OK, let targetURL = panel.url, let self else { return }
                let typeName = (try? NSDocumentController.shared.typeForContents(of: targetURL)) ?? "public.plain-text"
                self.save(to: targetURL, ofType: typeName, for: .saveOperation) { error in
                    Task { @MainActor in
                        if let error {
                            NSApp.presentError(error)
                        } else {
                            self.fileType = typeName
                            self.fileURL = targetURL
                            self.updateChangeCount(.changeCleared)
                            self.viewModel.isEdited = false
                            self.viewModel.showStatusMessage("已保存")
                        }
                    }
                }
            }

            if let window = windowForSheet {
                panel.beginSheetModal(for: window, completionHandler: handleSave)
            } else {
                handleSave(panel.runModal())
            }
        }
    }

    func exportHTMLDocument() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.html]
        let stem = (viewModel.displayTitle as NSString).deletingPathExtension
        let baseName = stem.isEmpty ? "PureEditor-Document" : stem
        panel.nameFieldStringValue = "\(baseName).html"
        panel.prompt = "导出 HTML"

        let handleSelection: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            guard response == .OK, let targetURL = panel.url, let self else { return }
            let htmlContent = self.buildExportHTML(title: baseName)
            do {
                try htmlContent.write(to: targetURL, atomically: true, encoding: .utf8)
                self.viewModel.showStatusMessage("已导出 HTML")
            } catch {
                NSApp.presentError(error)
            }
        }

        if let window = windowForSheet {
            panel.beginSheetModal(for: window, completionHandler: handleSelection)
        } else {
            handleSelection(panel.runModal())
        }
    }

    func exportPDFDocument() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        let stem = (viewModel.displayTitle as NSString).deletingPathExtension
        let baseName = stem.isEmpty ? "PureEditor-Document" : stem
        panel.nameFieldStringValue = "\(baseName).pdf"
        panel.prompt = "导出 PDF"

        let handleSelection: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            guard response == .OK, let targetURL = panel.url, let self else { return }
            self.viewModel.showStatusMessage("正在生成 PDF...")
            let htmlContent = self.buildExportHTML(title: baseName)
            let baseURL = self.fileURL?.deletingLastPathComponent()
            PDFExporter.export(html: htmlContent, baseURL: baseURL, to: targetURL) { result in
                switch result {
                case .success:
                    self.viewModel.showStatusMessage("已导出 PDF")
                case .failure(let error):
                    self.viewModel.statusMessage = nil
                    NSApp.presentError(error)
                }
            }
        }

        if let window = windowForSheet {
            panel.beginSheetModal(for: window, completionHandler: handleSelection)
        } else {
            handleSelection(panel.runModal())
        }
    }

    private func buildExportHTML(title: String) -> String {
        let theme = ThemeManager.shared.selectedTheme
        if viewModel.fileKind == .html {
            return viewModel.text
        } else {
            let body = MarkdownParser.renderHTMLBody(from: viewModel.text)
            return theme.previewDocumentHTML(
                bodyHTML: body,
                title: title,
                readingWidth: ThemeManager.shared.readingWidth
            )
        }
    }
}
