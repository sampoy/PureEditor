import AppKit
import PureEditorCore
import WebKit
import os

private let logger = Logger(subsystem: "com.sampoy.PureEditor", category: "App")

final class PureDocumentController: NSDocumentController {
    override var defaultType: String? {
        "net.daringfireball.markdown"
    }

    override func documentClass(forType typeName: String) -> AnyClass? {
        PureDocument.self
    }

    override func makeUntitledDocument(ofType typeName: String) throws -> NSDocument {
        let activeDoc = (NSApp.keyWindow?.windowController?.document as? PureDocument)
            ?? (currentDocument as? PureDocument)
        let inheritedDir: URL? = if let activeDoc, !activeDoc.viewModel.isWelcomeDocument {
            activeDoc.viewModel.currentDirectoryURL
        } else {
            nil
        }

        let doc = try super.makeUntitledDocument(ofType: typeName)
        if let pureDoc = doc as? PureDocument, let inheritedDir {
            pureDoc.viewModel.directoryOverrideURL = inheritedDir
        }
        return doc
    }

    override func typeForContents(of url: URL) throws -> String {
        switch url.pathExtension.lowercased() {
        case "md", "markdown", "mdown", "mkd", "mkdn":
            return "net.daringfireball.markdown"
        case "html", "htm":
            return "public.html"
        case "crt", "cer":
            return "public.x509-certificate"
        case "pem":
            return "com.sampoy.pureeditor.pem"
        case "key":
            return "com.sampoy.pureeditor.key"
        case "csr":
            return "com.sampoy.pureeditor.csr"
        case "pub":
            return "com.sampoy.pureeditor.pub"
        case "css", "scss":
            return "public.css"
        case "php", "phtml":
            return "public.php-script"
        default:
            return "public.plain-text"
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var documentController: PureDocumentController?
    private var keyMonitor: Any?

    private enum Keys {
        static let hasShownWelcome = "pureEditor.hasShownWelcome"
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        documentController = PureDocumentController()
        buildMainMenu()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        ThemeManager.shared.applyWindowAppearances()
        installSaveKeyMonitor()
        UpdateChecker.shared.checkIfDue()
        NSApp.activate(ignoringOtherApps: true)
        logger.info("PureEditor launched successfully")

        // Wait one runloop tick so double-clicked Finder files register before deciding initial document
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            guard let self else { return }
            guard NSDocumentController.shared.documents.isEmpty else { return }
            let hasShownWelcome = UserDefaults.standard.bool(forKey: Keys.hasShownWelcome)
            if !hasShownWelcome {
                UserDefaults.standard.set(true, forKey: Keys.hasShownWelcome)
                self.openWelcomeDocument()
            } else {
                NSDocumentController.shared.newDocument(nil)
            }
        }
    }

    private func installSaveKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if let chars = event.charactersIgnoringModifiers?.lowercased(), chars == "s" {
                if flags == .command || flags == .control {
                    self?.saveActiveDocument(nil)
                    return nil
                }
            }
            return event
        }
    }

    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            let hasShownWelcome = UserDefaults.standard.bool(forKey: Keys.hasShownWelcome)
            if !hasShownWelcome {
                UserDefaults.standard.set(true, forKey: Keys.hasShownWelcome)
                openWelcomeDocument()
            } else {
                NSDocumentController.shared.newDocument(nil)
            }
        }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func openWelcomeDocument() {
        let doc = PureDocument.makeWelcomeDocument()
        NSDocumentController.shared.addDocument(doc)
        doc.makeWindowControllers()
        doc.showWindows()
    }

    // MARK: - Current Active Document Helper

    private var activeDocument: PureDocument? {
        NSApp.keyWindow?.windowController?.document as? PureDocument
            ?? NSDocumentController.shared.currentDocument as? PureDocument
    }

    // MARK: - Menu Actions

    @objc func showAboutPanel(_ sender: Any?) {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        let credits = NSMutableAttributedString(
            string: "轻量原生 macOS Markdown 与代码编辑器\n支持预览与分栏、大纲导航、同目录文件列表与三套主题。\n\n作者：",
            attributes: [
                .font: NSFont.systemFont(ofSize: 11.5),
                .foregroundColor: NSColor.secondaryLabelColor
            ]
        )
        let authorLink = NSAttributedString(
            string: "@sampoy",
            attributes: [
                .font: NSFont.systemFont(ofSize: 11.5, weight: .medium),
                .link: URL(string: "https://sampoy.cn")!
            ]
        )
        credits.append(authorLink)

        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: "PureEditor",
            .applicationVersion: version,
            .version: build,
            .credits: credits
        ])
    }

    @objc func openSettings(_ sender: Any?) {
        SettingsWindowController.shared.showSettings()
    }

    @objc func checkForUpdates(_ sender: Any?) {
        UpdateChecker.shared.checkManually()
    }

    @objc func openWelcomeGuide(_ sender: Any?) {
        openWelcomeDocument()
    }

    @objc func toggleSidebar(_ sender: Any?) {
        activeDocument?.viewModel.sidebarVisible.toggle()
    }

    @objc func switchToSourceOnly(_ sender: Any?) {
        activeDocument?.viewModel.viewMode = .sourceOnly
    }

    @objc func switchToSplitView(_ sender: Any?) {
        guard let doc = activeDocument, doc.viewModel.fileKind.supportsPreview else { return }
        doc.viewModel.viewMode = .split
    }

    @objc func switchToPreviewOnly(_ sender: Any?) {
        guard let doc = activeDocument, doc.viewModel.fileKind.supportsPreview else { return }
        doc.viewModel.viewMode = .previewOnly
    }

    @objc func selectAppleTheme(_ sender: Any?) {
        ThemeManager.shared.selectedTheme = .apple
    }

    @objc func selectBearTheme(_ sender: Any?) {
        ThemeManager.shared.selectedTheme = .bear
    }

    @objc func selectLinearTheme(_ sender: Any?) {
        ThemeManager.shared.selectedTheme = .linear
    }

    @objc func selectReadingWidthStandard(_ sender: Any?) {
        ThemeManager.shared.readingWidth = .standard
    }

    @objc func selectReadingWidthWide(_ sender: Any?) {
        ThemeManager.shared.readingWidth = .wide
    }

    private func shouldRouteFindToPreview(for doc: PureDocument) -> Bool {
        let vm = doc.viewModel
        guard vm.fileKind.supportsPreview else { return false }
        if vm.viewMode == .previewOnly { return true }
        guard vm.viewMode == .split else { return false }
        if vm.isPreviewSearchVisible { return true }
        if let responder = NSApp.keyWindow?.firstResponder as? NSView {
            var cursor: NSView? = responder
            while let view = cursor {
                if view is WKWebView {
                    return true
                }
                cursor = view.superview
            }
        }
        return false
    }

    private func forwardFindActionToSource(_ action: NSFindPanelAction) {
        let proxy = NSMenuItem()
        proxy.tag = Int(action.rawValue)
        NSApp.sendAction(#selector(NSTextView.performFindPanelAction(_:)), to: nil, from: proxy)
    }

    @objc func performFind(_ sender: Any?) {
        if let doc = activeDocument, shouldRouteFindToPreview(for: doc) {
            doc.viewModel.openPreviewSearch()
        } else {
            forwardFindActionToSource(.showFindPanel)
        }
    }

    @objc func performFindNext(_ sender: Any?) {
        if let doc = activeDocument, shouldRouteFindToPreview(for: doc) {
            doc.viewModel.navigatePreviewSearch(forward: true)
        } else {
            forwardFindActionToSource(.next)
        }
    }

    @objc func performFindPrevious(_ sender: Any?) {
        if let doc = activeDocument, shouldRouteFindToPreview(for: doc) {
            doc.viewModel.navigatePreviewSearch(forward: false)
        } else {
            forwardFindActionToSource(.previous)
        }
    }

    @objc func toggleLineNumbers(_ sender: Any?) {
        ThemeManager.shared.showLineNumbers.toggle()
    }

    @objc func increaseFontSize(_ sender: Any?) {
        ThemeManager.shared.increaseFontSize()
    }

    @objc func decreaseFontSize(_ sender: Any?) {
        ThemeManager.shared.decreaseFontSize()
    }

    @objc func resetFontSize(_ sender: Any?) {
        ThemeManager.shared.resetFontSize()
    }

    @objc func formatBold(_ sender: Any?) {
        activeDocument?.viewModel.requestFormat(.bold)
    }

    @objc func formatItalic(_ sender: Any?) {
        activeDocument?.viewModel.requestFormat(.italic)
    }

    @objc func formatInlineCode(_ sender: Any?) {
        activeDocument?.viewModel.requestFormat(.inlineCode)
    }

    @objc func formatLink(_ sender: Any?) {
        activeDocument?.viewModel.requestFormat(.link)
    }

    @objc func saveActiveDocument(_ sender: Any?) {
        activeDocument?.saveDocumentNow()
    }

    @objc func saveActiveDocumentAs(_ sender: Any?) {
        activeDocument?.saveAs(sender)
    }

    @objc func exportHTML(_ sender: Any?) {
        activeDocument?.exportHTMLDocument()
    }

    @objc func exportPDF(_ sender: Any?) {
        activeDocument?.exportPDFDocument()
    }

    // MARK: - Native Menu Bar

    private func buildMainMenu() {
        let mainMenu = NSMenu()

        // 1. App Menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "关于 PureEditor", action: #selector(showAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(withTitle: "检查更新...", action: #selector(checkForUpdates(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "设置...", action: #selector(openSettings(_:)), keyEquivalent: ",")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "隐藏 PureEditor", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = appMenu.addItem(withTitle: "隐藏其他", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: "全部显示", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "退出 PureEditor", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // 2. File Menu
        let fileMenuItem = NSMenuItem()
        let fileMenu = NSMenu(title: "文件")
        fileMenu.addItem(withTitle: "新建文档", action: #selector(NSDocumentController.newDocument(_:)), keyEquivalent: "n")
        fileMenu.addItem(withTitle: "打开...", action: #selector(NSDocumentController.openDocument(_:)), keyEquivalent: "o")
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        fileMenu.addItem(withTitle: "保存", action: #selector(saveActiveDocument(_:)), keyEquivalent: "s")
        let saveAs = fileMenu.addItem(withTitle: "另存为...", action: #selector(saveActiveDocumentAs(_:)), keyEquivalent: "S")
        saveAs.keyEquivalentModifierMask = [.command, .shift]
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: "导出为 HTML...", action: #selector(exportHTML(_:)), keyEquivalent: "")
        fileMenu.addItem(withTitle: "导出为 PDF...", action: #selector(exportPDF(_:)), keyEquivalent: "")
        fileMenuItem.submenu = fileMenu
        mainMenu.addItem(fileMenuItem)

        // 3. Edit Menu
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = editMenu.addItem(withTitle: "重做", action: Selector(("redo:")), keyEquivalent: "Z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenu.addItem(.separator())

        let findItem = NSMenuItem(title: "查找...", action: #selector(performFind(_:)), keyEquivalent: "f")
        editMenu.addItem(findItem)

        let findNext = NSMenuItem(title: "查找下一个", action: #selector(performFindNext(_:)), keyEquivalent: "g")
        editMenu.addItem(findNext)

        let findPrevious = NSMenuItem(title: "查找上一个", action: #selector(performFindPrevious(_:)), keyEquivalent: "G")
        findPrevious.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(findPrevious)

        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        // 4. Format Menu
        let formatMenuItem = NSMenuItem()
        let formatMenu = NSMenu(title: "格式")
        formatMenu.addItem(withTitle: "加粗", action: #selector(formatBold(_:)), keyEquivalent: "b")
        formatMenu.addItem(withTitle: "斜体", action: #selector(formatItalic(_:)), keyEquivalent: "i")
        formatMenu.addItem(withTitle: "行内代码", action: #selector(formatInlineCode(_:)), keyEquivalent: "e")
        formatMenu.addItem(withTitle: "插入链接", action: #selector(formatLink(_:)), keyEquivalent: "k")
        formatMenuItem.submenu = formatMenu
        mainMenu.addItem(formatMenuItem)

        // 5. View Menu
        let viewMenuItem = NSMenuItem()
        let viewMenu = NSMenu(title: "视图")
        viewMenu.addItem(withTitle: "显示/隐藏侧边栏", action: #selector(toggleSidebar(_:)), keyEquivalent: "\\")
        viewMenu.addItem(withTitle: "显示/隐藏行号", action: #selector(toggleLineNumbers(_:)), keyEquivalent: "l")
        viewMenu.addItem(.separator())
        viewMenu.addItem(withTitle: "仅源码模式", action: #selector(switchToSourceOnly(_:)), keyEquivalent: "1")
        viewMenu.addItem(withTitle: "左右分栏模式", action: #selector(switchToSplitView(_:)), keyEquivalent: "2")
        viewMenu.addItem(withTitle: "仅预览模式", action: #selector(switchToPreviewOnly(_:)), keyEquivalent: "3")
        viewMenu.addItem(.separator())
        viewMenu.addItem(withTitle: "主题：苹果原生极简", action: #selector(selectAppleTheme(_:)), keyEquivalent: "")
        viewMenu.addItem(withTitle: "主题：类 Bear 精致阅读", action: #selector(selectBearTheme(_:)), keyEquivalent: "")
        viewMenu.addItem(withTitle: "主题：类 Linear 现代极客", action: #selector(selectLinearTheme(_:)), keyEquivalent: "")
        viewMenu.addItem(.separator())
        viewMenu.addItem(withTitle: "预览宽度：标准", action: #selector(selectReadingWidthStandard(_:)), keyEquivalent: "")
        viewMenu.addItem(withTitle: "预览宽度：宽屏", action: #selector(selectReadingWidthWide(_:)), keyEquivalent: "")
        viewMenu.addItem(.separator())
        viewMenu.addItem(withTitle: "放大字体", action: #selector(increaseFontSize(_:)), keyEquivalent: "+")
        viewMenu.addItem(withTitle: "缩小字体", action: #selector(decreaseFontSize(_:)), keyEquivalent: "-")
        viewMenu.addItem(withTitle: "重置字体大小", action: #selector(resetFontSize(_:)), keyEquivalent: "0")
        viewMenuItem.submenu = viewMenu
        mainMenu.addItem(viewMenuItem)

        // 6. Window Menu
        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "窗口")
        windowMenu.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "缩放", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        windowMenu.addItem(withTitle: "合并所有窗口", action: #selector(NSWindow.mergeAllWindows(_:)), keyEquivalent: "")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        // 7. Help Menu
        let helpMenuItem = NSMenuItem()
        let helpMenu = NSMenu(title: "帮助")
        helpMenu.addItem(withTitle: "打开使用指南", action: #selector(openWelcomeGuide(_:)), keyEquivalent: "")
        helpMenuItem.submenu = helpMenu
        mainMenu.addItem(helpMenuItem)

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
        NSApp.helpMenu = helpMenu
    }
}

@main
struct PureEditorMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
    }
}
