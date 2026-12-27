import AppKit
import PureEditorCore
import SwiftUI

/// Native NSTextField for inline filename renaming: selects stem before extension,
/// commits on Enter or focus loss, cancels on Esc.
private struct InlineRenameField: NSViewRepresentable {
    let initialName: String
    let foregroundColor: NSColor
    let onCommit: (String) -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(string: initialName)
        field.isBordered = true
        field.isBezeled = true
        field.bezelStyle = .roundedBezel
        field.font = .systemFont(ofSize: 13, weight: .medium)
        field.textColor = foregroundColor
        field.focusRingType = .default
        field.lineBreakMode = .byTruncatingTail
        field.delegate = context.coordinator

        DispatchQueue.main.async {
            guard let window = field.window else { return }
            window.makeFirstResponder(field)
            if let editor = field.currentEditor() {
                let ns = initialName as NSString
                let dotRange = ns.range(of: ".", options: .backwards)
                if dotRange.location != NSNotFound && dotRange.location > 0 {
                    editor.selectedRange = NSRange(location: 0, length: dotRange.location)
                } else {
                    editor.selectedRange = NSRange(location: 0, length: ns.length)
                }
            }
        }
        return field
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {
        context.coordinator.parent = self
        nsView.textColor = foregroundColor
    }

    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: InlineRenameField
        private var didFinish = false

        init(parent: InlineRenameField) {
            self.parent = parent
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                guard !didFinish else { return true }
                didFinish = true
                parent.onCancel()
                return true
            }
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                guard !didFinish else { return true }
                didFinish = true
                parent.onCommit(control.stringValue)
                return true
            }
            return false
        }

        func controlTextDidEndEditing(_ obj: Notification) {
            guard !didFinish, let field = obj.object as? NSTextField else { return }
            didFinish = true
            parent.onCommit(field.stringValue)
        }
    }
}

/// Native NSTextField for the preview search bar: supports auto-focus, Enter / Shift+Enter navigation, and Esc to close.
private struct PreviewSearchField: NSViewRepresentable {
    @Binding var text: String
    let focusRequestID: UUID?
    let foregroundColor: NSColor
    let placeholderText: String
    let onNavigate: (Bool) -> Void
    let onClose: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(string: text)
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 12.5)
        field.textColor = foregroundColor
        field.placeholderString = placeholderText
        field.lineBreakMode = .byTruncatingTail
        field.delegate = context.coordinator
        context.coordinator.lastFocusRequestID = focusRequestID

        DispatchQueue.main.async {
            field.window?.makeFirstResponder(field)
            field.currentEditor()?.selectAll(nil)
        }
        return field
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {
        context.coordinator.parent = self
        nsView.textColor = foregroundColor
        if nsView.stringValue != text {
            nsView.stringValue = text
        }
        if let reqID = focusRequestID, reqID != context.coordinator.lastFocusRequestID {
            context.coordinator.lastFocusRequestID = reqID
            DispatchQueue.main.async {
                nsView.window?.makeFirstResponder(nsView)
                nsView.currentEditor()?.selectAll(nil)
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: PreviewSearchField
        var lastFocusRequestID: UUID?

        init(parent: PreviewSearchField) {
            self.parent = parent
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            parent.text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                parent.onClose()
                return true
            }
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                let isShift = NSApp.currentEvent?.modifierFlags.contains(.shift) ?? false
                parent.onNavigate(!isShift)
                return true
            }
            return false
        }
    }
}

// MARK: - Native NSToolbar Leading Section (Brand + Sidebar Toggle + Inline Rename)

struct ToolbarLeadingView: View {
    @Bindable var model: DocumentViewModel
    @Bindable var themeManager: ThemeManager
    @Environment(\.colorScheme) private var colorScheme

    @State private var isRenamingTitle = false
    @State private var isHoveringTitle = false

    private var chrome: ThemeChrome {
        ThemeChrome.resolve(theme: themeManager.selectedTheme, colorScheme: colorScheme)
    }

    private var isDarkSystem: Bool {
        colorScheme == .dark
    }

    var body: some View {
        HStack(spacing: 10) {
            // Brand identity: AppIcon + subtle PureEditor label
            HStack(spacing: 6) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 20, height: 20)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))

                Text("PureEditor")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(chrome.foreground.opacity(0.78))
            }

            Rectangle()
                .fill(chrome.border)
                .frame(width: 1, height: 16)

            // Sidebar toggle
            Button {
                model.sidebarVisible.toggle()
            } label: {
                Image(systemName: "sidebar.left")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(model.sidebarVisible ? chrome.accent : chrome.muted)
                    .frame(width: 30, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(model.sidebarVisible ? chrome.accentSoftBg : chrome.hoverBg)
                    )
            }
            .buttonStyle(.plain)
            .help("折叠/展开侧边栏 (⌘\\)")

            // Clickable Inline-Renamable Filename
            if isRenamingTitle {
                let palette = themeManager.selectedTheme.editorPalette(isDarkSystem: isDarkSystem)
                InlineRenameField(
                    initialName: model.displayTitle,
                    foregroundColor: NSColor(hex: palette.foregroundHex),
                    onCommit: { newName in
                        isRenamingTitle = false
                        model.onRenameDocument?(newName)
                        model.requestEditorFocus()
                    },
                    onCancel: {
                        isRenamingTitle = false
                        model.requestEditorFocus()
                    }
                )
                .frame(width: 186, height: 24)
            } else {
                Button {
                    isRenamingTitle = true
                } label: {
                    HStack(spacing: 6) {
                        Text(model.displayTitle)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(chrome.foreground)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: 180, alignment: .leading)

                        if model.isEdited {
                            Circle()
                                .fill(Color(nsColor: NSColor(hex: "#FF9F0A")))
                                .frame(width: 6.5, height: 6.5)
                                .help("有未保存修改 (⌘S 保存)")
                        } else {
                            Circle()
                                .fill(Color(nsColor: NSColor(hex: "#28C840")))
                                .frame(width: 6, height: 6)
                                .help("已保存")
                        }

                        Text(model.fileKind.badge)
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(chrome.muted)
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1.5)
                            .background(
                                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                    .fill(chrome.pillBg)
                            )
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(isHoveringTitle ? chrome.hoverBg : Color.clear)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    isHoveringTitle = hovering
                }
                .help("点击直接修改文件名或扩展名")
            }
        }
        .fixedSize()
        .onChange(of: model.beginRenameTitleRequestID) { _, newValue in
            if newValue != nil {
                isRenamingTitle = true
            }
        }
    }
}

// MARK: - Native NSToolbar Center Section (Enlarged 源码 / 分栏 / 预览)

struct ToolbarCenterView: View {
    @Bindable var model: DocumentViewModel
    @Bindable var themeManager: ThemeManager
    @Environment(\.colorScheme) private var colorScheme
    @State private var hoveredMode: ViewMode?

    private var chrome: ThemeChrome {
        ThemeChrome.resolve(theme: themeManager.selectedTheme, colorScheme: colorScheme)
    }

    var body: some View {
        Group {
            if model.fileKind.supportsPreview {
                HStack(spacing: 3) {
                    ForEach(ViewMode.allCases) { mode in
                        let isSelected = model.viewMode == mode
                        let isHovered = hoveredMode == mode
                        Button {
                            model.viewMode = mode
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: mode.symbolName)
                                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                                Text(mode.label)
                                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                            }
                            .foregroundStyle(isSelected ? chrome.accent : chrome.muted)
                            .padding(.horizontal, 14)
                            .frame(height: 30)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(isSelected ? chrome.pillActiveBg : (isHovered ? chrome.hoverBg : Color.clear))
                                    .shadow(color: isSelected ? Color.black.opacity(0.09) : .clear, radius: 2, y: 1)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .onHover { hovering in
                            if hovering {
                                hoveredMode = mode
                            } else if hoveredMode == mode {
                                hoveredMode = nil
                            }
                        }
                    }
                }
                .padding(3)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(chrome.pillBg)
                )
            } else {
                HStack(spacing: 6) {
                    Image(systemName: model.fileKind.isCertificate ? "checkmark.seal" : "chevron.left.forwardslash.chevron.right")
                        .font(.system(size: 12))
                        .foregroundStyle(chrome.accent)
                    Text(model.fileKind.isCertificate ? "证书 / 密钥编辑模式" : "纯代码编辑模式")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(chrome.foreground.opacity(0.85))
                }
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(chrome.pillBg)
                )
            }
        }
        .fixedSize()
    }
}

// MARK: - Native NSToolbar Trailing Section (Theme Popover + HTML / PDF Export)

struct ToolbarTrailingView: View {
    @Bindable var model: DocumentViewModel
    @Bindable var themeManager: ThemeManager
    @Environment(\.colorScheme) private var colorScheme

    @State private var showThemePopover = false

    private var chrome: ThemeChrome {
        ThemeChrome.resolve(theme: themeManager.selectedTheme, colorScheme: colorScheme)
    }

    var body: some View {
        HStack(spacing: 10) {
            Button {
                showThemePopover.toggle()
            } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color(nsColor: NSColor(hex: themeManager.selectedTheme.swatchHex)))
                        .frame(width: 9, height: 9)
                    Text(themeManager.selectedTheme.shortName)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(chrome.foreground.opacity(0.92))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(chrome.muted)
                }
                .padding(.horizontal, 11)
                .frame(height: 32)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(chrome.pillBg)
                )
            }
            .buttonStyle(.plain)
            .help("切换编辑主题")
            .popover(isPresented: $showThemePopover, arrowEdge: .bottom) {
                themePopoverContent
            }

            if model.fileKind.supportsPreview {
                HStack(spacing: 2) {
                    Button {
                        model.onExportHTML?()
                    } label: {
                        Text("HTML")
                            .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(chrome.foreground.opacity(0.85))
                            .padding(.horizontal, 9)
                            .frame(height: 26)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(chrome.pillActiveBg.opacity(0.85))
                            )
                    }
                    .buttonStyle(.plain)
                    .help("导出为独立 HTML 文件")

                    Button {
                        model.onExportPDF?()
                    } label: {
                        Text("PDF")
                            .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(chrome.foreground.opacity(0.85))
                            .padding(.horizontal, 9)
                            .frame(height: 26)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(chrome.pillActiveBg.opacity(0.85))
                            )
                    }
                    .buttonStyle(.plain)
                    .help("导出为 PDF 文档")
                }
                .padding(3)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(chrome.pillBg)
                )
            }

            Button {
                SettingsWindowController.shared.showSettings()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(chrome.muted)
                    .frame(width: 30, height: 30)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(chrome.pillBg.opacity(0.85))
                    )
            }
            .buttonStyle(.plain)
            .help("设置与默认打开方式 (⌘,)")
        }
        .fixedSize()
    }

    private var themePopoverContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "paintpalette.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(chrome.accent)
                    Text("选择编辑主题（3 套内置）")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(chrome.foreground)
                }
                Spacer()
                Text("THEME")
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(chrome.muted)
            }
            .padding(.bottom, 4)

            Divider()

            VStack(spacing: 8) {
                themeCard(
                    theme: .apple,
                    badge: "默认",
                    previewBg: Color.white,
                    previewBar1: Color(nsColor: NSColor(hex: "#007AFF")),
                    previewBar2: Color(nsColor: NSColor(hex: "#E5E5EA")),
                    cardFill: Color(nsColor: NSColor(hex: "#F5F7FC")),
                    textPrimary: Color(nsColor: NSColor(hex: "#1D1D1F")),
                    textSecondary: Color(nsColor: NSColor(hex: "#6E6E73"))
                )
                themeCard(
                    theme: .bear,
                    badge: "#C94A4A",
                    previewBg: Color(nsColor: NSColor(hex: "#FAF8F5")),
                    previewBar1: Color(nsColor: NSColor(hex: "#C94A4A")),
                    previewBar2: Color(nsColor: NSColor(hex: "#E6DFD3")),
                    cardFill: Color(nsColor: NSColor(hex: "#F8F4EC")),
                    textPrimary: Color(nsColor: NSColor(hex: "#2F2A26")),
                    textSecondary: Color(nsColor: NSColor(hex: "#7F766C"))
                )
                themeCard(
                    theme: .linear,
                    badge: "#5E6AD2",
                    previewBg: Color(nsColor: NSColor(hex: "#121316")),
                    previewBar1: Color(nsColor: NSColor(hex: "#818CF8")),
                    previewBar2: Color(nsColor: NSColor(hex: "#252734")),
                    cardFill: Color(nsColor: NSColor(hex: "#0E0F12")),
                    textPrimary: Color.white,
                    textSecondary: Color(nsColor: NSColor(hex: "#8A8F9E"))
                )
            }

            Divider()

            HStack {
                Text("苹果原生极简主题支持跟随系统自动切换浅/深色")
                    .font(.system(size: 10.5))
                    .foregroundStyle(chrome.muted)
                Spacer()
                Image(systemName: "circle.lefthalf.filled")
                    .font(.system(size: 11))
                    .foregroundStyle(chrome.muted)
            }
        }
        .padding(14)
        .frame(width: 316)
        .background(chrome.toolbarBg)
    }

    private func themeCard(
        theme: AppTheme,
        badge: String,
        previewBg: Color,
        previewBar1: Color,
        previewBar2: Color,
        cardFill: Color,
        textPrimary: Color,
        textSecondary: Color
    ) -> some View {
        let isSelected = themeManager.selectedTheme == theme
        return Button {
            themeManager.selectedTheme = theme
            showThemePopover = false
        } label: {
            HStack(spacing: 11) {
                VStack(alignment: .leading, spacing: 4) {
                    RoundedRectangle(cornerRadius: 2).fill(previewBar1).frame(width: 14, height: 3.5)
                    RoundedRectangle(cornerRadius: 2).fill(previewBar2).frame(width: 24, height: 3.5)
                    RoundedRectangle(cornerRadius: 2).fill(previewBar2).frame(width: 18, height: 3.5)
                }
                .padding(6)
                .frame(width: 38, height: 38)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(previewBg)
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(Color.gray.opacity(0.25), lineWidth: 1)
                        )
                )

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(theme.displayName)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(textPrimary)
                        Text(badge)
                            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(previewBar1)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(
                                Capsule().fill(previewBar1.opacity(0.14))
                            )
                    }
                    Text(theme.subtitle)
                        .font(.system(size: 10.5))
                        .foregroundStyle(textSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(previewBar1)
                }
            }
            .padding(9)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(cardFill)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(isSelected ? previewBar1 : Color.gray.opacity(0.22), lineWidth: isSelected ? 1.8 : 1)
                    )
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Main Workspace Body (Below Native Unified Toolbar & Optional Native Tab Bar)

struct EditorWorkspaceView: View {
    @Bindable var model: DocumentViewModel
    @Bindable var themeManager: ThemeManager
    @Bindable var updateChecker: UpdateChecker
    @Bindable var defaultAppManager: DefaultAppManager = DefaultAppManager.shared
    @Environment(\.colorScheme) private var colorScheme

    @State private var showUpdatePopover = false
    @State private var dismissedDefaultAppBanner = false

    private var chrome: ThemeChrome {
        ThemeChrome.resolve(theme: themeManager.selectedTheme, colorScheme: colorScheme)
    }

    private var isDarkSystem: Bool {
        colorScheme == .dark
    }

    var body: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(chrome.border)
                .frame(height: 1)

            // Non-intrusive first-launch / welcome-guide shortcut banner for one-click .md default association
            if model.isWelcomeDocument && !defaultAppManager.isDefaultForMarkdown && !dismissedDefaultAppBanner {
                HStack(spacing: 10) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 12))
                        .foregroundStyle(chrome.accent)
                    Text("当前 .md 文件默认由 \(defaultAppManager.currentMarkdownHandlerName) 打开，是否一键设为 PureEditor？")
                        .font(.system(size: 12))
                        .foregroundStyle(chrome.foreground.opacity(0.9))
                    Spacer()
                    Button("一键设为默认") {
                        defaultAppManager.setAsDefaultForMarkdown()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)

                    Button("设置...") {
                        SettingsWindowController.shared.showSettings()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        dismissedDefaultAppBanner = true
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(chrome.muted)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(chrome.accentSoftBg.opacity(0.65))

                Rectangle()
                    .fill(chrome.border)
                    .frame(height: 1)
            }

            // DER binary certificate safety notice banner
            if let derNotice = model.derNoticeMessage {
                HStack(spacing: 10) {
                    Image(systemName: model.isBinaryReadOnly ? "lock.shield" : "checkmark.seal")
                        .font(.system(size: 12))
                        .foregroundStyle(Color(nsColor: NSColor(hex: "#D97706")))
                    Text(derNotice)
                        .font(.system(size: 12))
                        .foregroundStyle(chrome.foreground.opacity(0.9))
                    Spacer()
                    if !model.isBinaryReadOnly {
                        Button("另存为 PEM...") {
                            model.onSaveAsRequested?()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    Button {
                        model.derNoticeMessage = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(chrome.muted)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color(nsColor: NSColor(hex: "#D97706")).opacity(0.12))

                Rectangle()
                    .fill(chrome.border)
                    .frame(height: 1)
            }

            // External disk change notice banner (when document has unsaved edits)
            if let externalNotice = model.externalChangeNotice {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 12))
                        .foregroundStyle(chrome.accent)
                    Text(externalNotice)
                        .font(.system(size: 12))
                        .foregroundStyle(chrome.foreground.opacity(0.9))
                    Spacer()
                    Button("重新加载") {
                        model.onReloadFromDisk?()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)

                    Button("忽略") {
                        model.onDismissExternalChangeNotice?()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(chrome.accentSoftBg.opacity(0.75))

                Rectangle()
                    .fill(chrome.border)
                    .frame(height: 1)
            }

            // Main 3-Column Content Area
            HStack(spacing: 0) {
                if model.sidebarVisible {
                    SidebarView(model: model, chrome: chrome)
                        .frame(width: 256)

                    Rectangle()
                        .fill(chrome.border)
                        .frame(width: 1)
                }

                editorAndPreviewArea
            }

            Rectangle()
                .fill(chrome.border)
                .frame(height: 1)

            bottomStatusBar
        }
        .background(chrome.editorBg)
    }

    // MARK: - Split Editor & Preview

    @ViewBuilder
    private var editorAndPreviewArea: some View {
        let effectiveMode: ViewMode = model.fileKind.supportsPreview ? model.viewMode : .sourceOnly

        switch effectiveMode {
        case .sourceOnly:
            sourceColumn
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                .clipped()
        case .previewOnly:
            previewColumn
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                .clipped()
        case .split:
            HSplitView {
                sourceColumn
                    .frame(minWidth: 280, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                    .clipped()
                previewColumn
                    .frame(minWidth: 280, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                    .clipped()
            }
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        }
    }

    // MARK: - Center Source Column

    private var sourceColumn: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Text("SOURCE")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(chrome.muted)
                    Text("Ln \(model.cursorLine), Col \(model.cursorColumn)")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(chrome.muted.opacity(0.85))
                }

                Spacer()

                if model.fileKind == .markdown {
                    HStack(spacing: 2) {
                        formatButton(symbol: "bold", help: "加粗 (⌘B)") {
                            model.requestFormat(.bold)
                        }
                        formatButton(symbol: "italic", help: "斜体 (⌘I)") {
                            model.requestFormat(.italic)
                        }
                        formatButton(symbol: "chevron.left.forwardslash.chevron.right", help: "行内代码 (⌘E)") {
                            model.requestFormat(.inlineCode)
                        }
                        formatButton(symbol: "link", help: "插入链接 (⌘K)") {
                            model.requestFormat(.link)
                        }
                        formatButton(symbol: "tablecells", help: "插入表格") {
                            model.requestFormat(.table)
                        }
                    }
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(chrome.subbarBg)

            Rectangle()
                .fill(chrome.border)
                .frame(height: 1)

            SourceEditorView(
                text: $model.text,
                fileKind: model.fileKind,
                theme: themeManager.selectedTheme,
                fontSize: themeManager.fontSize,
                showLineNumbers: themeManager.showLineNumbers,
                isDarkSystem: isDarkSystem,
                jumpRequest: model.jumpRequest,
                previewScrollSync: model.previewScrollSync,
                formatRequest: model.formatRequest,
                focusEditorRequestID: model.focusEditorRequestID,
                onTopLineChanged: { line in
                    model.topVisibleLine = line
                },
                onCursorMoved: { line, col in
                    model.cursorLine = line
                    model.cursorColumn = col
                },
                onSaveShortcut: {
                    model.onSaveRequested?()
                }
            )
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            .background(chrome.editorBg)
        }
    }

    private func formatButton(symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(chrome.muted)
                .frame(width: 24, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    // MARK: - Right Preview Column

    private var previewColumn: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color(nsColor: NSColor(hex: "#28C840")))
                        .frame(width: 6.5, height: 6.5)
                    Text(model.fileKind == .html ? "HTML LIVE PREVIEW" : "LIVE PREVIEW")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(chrome.muted)
                    Text(themeManager.selectedTheme.shortName)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(chrome.accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(chrome.accentSoftBg)
                        )
                }

                Spacer()

                HStack(spacing: 8) {
                    if model.fileKind == .markdown && model.viewMode == .split {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up.arrow.down")
                                .font(.system(size: 9.5))
                            Text("双向滚动同步")
                                .font(.system(size: 10.5))
                        }
                        .foregroundStyle(chrome.muted)
                    }

                    if model.fileKind == .markdown {
                        HStack(spacing: 2) {
                            ForEach(ReadingWidth.allCases) { width in
                                let isSelected = themeManager.readingWidth == width
                                Button {
                                    themeManager.readingWidth = width
                                } label: {
                                    Text(width.label)
                                        .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                                        .foregroundStyle(isSelected ? chrome.accent : chrome.muted)
                                        .padding(.horizontal, 6.5)
                                        .frame(height: 20)
                                        .background(
                                            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                                .fill(isSelected ? chrome.pillActiveBg : Color.clear)
                                        )
                                        .contentShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                                }
                                .buttonStyle(.plain)
                                .help("切换阅读宽度：\(width.label)")
                            }
                        }
                        .padding(2)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(chrome.pillBg)
                        )
                    }

                    Button {
                        if model.isPreviewSearchVisible {
                            model.closePreviewSearch()
                        } else {
                            model.openPreviewSearch()
                        }
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(model.isPreviewSearchVisible ? chrome.accent : chrome.muted)
                            .frame(width: 24, height: 22)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(model.isPreviewSearchVisible ? chrome.accentSoftBg : Color.clear)
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("在预览中查找 (⌘F)")
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 32)
            .background(chrome.subbarBg)

            Rectangle()
                .fill(chrome.border)
                .frame(height: 1)

            if model.isPreviewSearchVisible {
                previewSearchBar

                Rectangle()
                    .fill(chrome.border)
                    .frame(height: 1)
            }

            PreviewWebView(
                fileKind: model.fileKind,
                rawText: model.text,
                renderedMarkdownBody: model.renderedHTMLBody,
                documentTitle: model.displayTitle,
                baseURL: model.currentDirectoryURL,
                theme: themeManager.selectedTheme,
                readingWidth: themeManager.readingWidth,
                syncLine: model.topVisibleLine,
                jumpRequest: model.jumpRequest,
                isSearchVisible: model.isPreviewSearchVisible,
                searchQuery: model.previewSearchQuery,
                searchNavigationRequest: model.previewSearchNavigationRequest,
                onPreviewTopLineChanged: { line in
                    model.syncEditorFromPreview(line: line)
                },
                onSearchResultChanged: { index, count in
                    model.previewSearchMatchIndex = index
                    model.previewSearchMatchCount = count
                },
                onOpenLocalFile: { url, forceNewTab, fragment in
                    model.onOpenLocalLink?(url, forceNewTab, fragment)
                },
                onShowStatusMessage: { message in
                    model.showStatusMessage(message)
                }
            )
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            .background(chrome.previewBg)
        }
    }

    private var previewSearchBar: some View {
        let palette = themeManager.selectedTheme.editorPalette(isDarkSystem: isDarkSystem)
        return HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5))
                    .foregroundStyle(chrome.muted)

                PreviewSearchField(
                    text: $model.previewSearchQuery,
                    focusRequestID: model.previewSearchFocusRequestID,
                    foregroundColor: NSColor(hex: palette.foregroundHex),
                    placeholderText: "在预览中查找...",
                    onNavigate: { forward in
                        model.navigatePreviewSearch(forward: forward)
                    },
                    onClose: {
                        model.closePreviewSearch()
                    }
                )
                .frame(minWidth: 140, maxWidth: 280, minHeight: 20, maxHeight: 20)

                if !model.previewSearchQuery.isEmpty {
                    Button {
                        model.previewSearchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(chrome.muted.opacity(0.8))
                    }
                    .buttonStyle(.plain)
                    .help("清空搜索词")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(chrome.editorBg)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(chrome.border, lineWidth: 1)
                    )
            )

            if !model.previewSearchQuery.isEmpty {
                Text(searchStatusText)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(model.previewSearchMatchCount > 0 ? chrome.muted : Color(nsColor: NSColor(hex: "#D97706")))
                    .frame(minWidth: 44, alignment: .leading)
            }

            HStack(spacing: 2) {
                Button {
                    model.navigatePreviewSearch(forward: false)
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(chrome.foreground.opacity(0.85))
                        .frame(width: 24, height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(chrome.pillBg)
                        )
                }
                .buttonStyle(.plain)
                .disabled(model.previewSearchQuery.isEmpty)
                .help("上一个匹配 (⇧⌘G)")

                Button {
                    model.navigatePreviewSearch(forward: true)
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(chrome.foreground.opacity(0.85))
                        .frame(width: 24, height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(chrome.pillBg)
                        )
                }
                .buttonStyle(.plain)
                .disabled(model.previewSearchQuery.isEmpty)
                .help("下一个匹配 (⌘G)")
            }

            Spacer()

            Button {
                model.closePreviewSearch()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(chrome.muted)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("关闭查找栏 (Esc)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(chrome.subbarBg)
    }

    private var searchStatusText: String {
        if model.previewSearchMatchCount == 0 {
            return "无匹配"
        }
        if model.fileKind == .html {
            return "已匹配"
        }
        return "\(model.previewSearchMatchIndex) / \(model.previewSearchMatchCount)"
    }

    // MARK: - Bottom Status Bar (28pt)

    private var bottomStatusBar: some View {
        HStack(spacing: 12) {
            if model.fileKind == .markdown && model.viewMode == .split {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 10))
                    Text("同步滚动已开启")
                }
                .foregroundStyle(chrome.accent)
                Text("·").foregroundStyle(chrome.muted.opacity(0.5))
            }

            Text(model.fileKind.displayName)
            Text("·").foregroundStyle(chrome.muted.opacity(0.5))
            Text("UTF-8")

            if let statusMessage = model.statusMessage {
                Text(statusMessage)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(chrome.accent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 1.5)
                    .background(
                        Capsule().fill(chrome.accentSoftBg)
                    )
            }

            if let update = updateChecker.availableUpdate {
                Button {
                    showUpdatePopover.toggle()
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(chrome.accent)
                            .frame(width: 6, height: 6)
                        Text("发现新版本 v\(update.version)")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(chrome.accent)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(
                        Capsule().fill(chrome.accentSoftBg)
                    )
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showUpdatePopover, arrowEdge: .top) {
                    updatePopoverContent(update)
                }
            }

            Spacer()

            Text("\(model.characterCount) 字符 / \(model.lineCount) 行")
                .monospacedDigit()

            Text("·").foregroundStyle(chrome.muted.opacity(0.5))

            Text("Ln \(model.cursorLine), Col \(model.cursorColumn)")
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(chrome.foreground.opacity(0.85))

            Text("·").foregroundStyle(chrome.muted.opacity(0.5))

            Button {
                themeManager.showLineNumbers.toggle()
            } label: {
                Text(themeManager.showLineNumbers ? "行号: 开" : "行号: 关")
                    .foregroundStyle(chrome.muted)
                    .padding(.vertical, 3)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: 4) {
                Button {
                    themeManager.decreaseFontSize()
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 9.5, weight: .semibold))
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Text("\(Int(themeManager.fontSize))pt")
                    .monospacedDigit()

                Button {
                    themeManager.increaseFontSize()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 9.5, weight: .semibold))
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .font(.system(size: 11))
        .foregroundStyle(chrome.muted)
        .padding(.horizontal, 14)
        .frame(height: 28)
        .background(chrome.toolbarBg)
    }

    private func updatePopoverContent(_ manifest: UpdateManifest) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("发现新版本 v\(manifest.version)")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(chrome.foreground)
                Spacer()
                Text("当前 v\(updateChecker.currentVersion)")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(chrome.muted)
            }

            if !manifest.releaseNotes.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(manifest.releaseNotes, id: \.self) { note in
                        Text("• \(note)")
                            .font(.system(size: 11.5))
                            .foregroundStyle(chrome.foreground.opacity(0.85))
                    }
                }
            }

            Divider()

            HStack(spacing: 8) {
                Button("跳过此版本") {
                    updateChecker.skipAvailableUpdate()
                    showUpdatePopover = false
                }
                .buttonStyle(.plain)
                .font(.system(size: 11.5))
                .foregroundStyle(chrome.muted)

                Spacer()

                Button("稍后") {
                    updateChecker.dismissBannerForSession()
                    showUpdatePopover = false
                }
                .controlSize(.small)

                Button("立即下载") {
                    updateChecker.openDownloadLink()
                    showUpdatePopover = false
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .padding(14)
        .frame(width: 300)
        .background(chrome.toolbarBg)
    }
}
