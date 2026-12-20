import AppKit
import PureEditorCore
import SwiftUI

final class SettingsWindowController: NSWindowController {
    static let shared = SettingsWindowController()

    private init() {
        let rootView = SettingsView(
            themeManager: ThemeManager.shared,
            defaultAppManager: DefaultAppManager.shared,
            updateChecker: UpdateChecker.shared
        )
        let hostingController = NSHostingController(rootView: rootView)

        let window = NSWindow(contentViewController: hostingController)
        window.title = "PureEditor 设置"
        window.setContentSize(NSSize(width: 540, height: 645))
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.center()

        if let appearanceName = ThemeManager.shared.selectedTheme.preferredAppearanceName {
            window.appearance = NSAppearance(named: appearanceName)
        }

        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func showSettings() {
        DefaultAppManager.shared.refreshStatus()
        if let appearanceName = ThemeManager.shared.selectedTheme.preferredAppearanceName {
            window?.appearance = NSAppearance(named: appearanceName)
        } else {
            window?.appearance = nil
        }
        window?.center()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

struct SettingsView: View {
    @Bindable var themeManager: ThemeManager
    @Bindable var defaultAppManager: DefaultAppManager
    @Bindable var updateChecker: UpdateChecker
    @Environment(\.colorScheme) private var colorScheme

    private var chrome: ThemeChrome {
        ThemeChrome.resolve(theme: themeManager.selectedTheme, colorScheme: colorScheme)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Section 1: Default File Associations
                sectionCard(title: "默认打开方式", symbol: "link.badge.plus") {
                    VStack(spacing: 12) {
                        associationRow(
                            title: "Markdown 文档 (.md / .markdown)",
                            currentHandler: defaultAppManager.currentMarkdownHandlerName,
                            isDefault: defaultAppManager.isDefaultForMarkdown,
                            actionTitle: "设为默认应用",
                            action: { defaultAppManager.setAsDefaultForMarkdown() }
                        )

                        Divider().overlay(chrome.border)

                        associationRow(
                            title: "HTML 文档 (.html / .htm)",
                            currentHandler: defaultAppManager.currentHTMLHandlerName,
                            isDefault: defaultAppManager.isDefaultForHTML,
                            actionTitle: "设为默认应用",
                            action: { defaultAppManager.setAsDefaultForHTML() }
                        )

                        Divider().overlay(chrome.border)

                        associationRow(
                            title: "证书文件 (.crt / .pem)",
                            currentHandler: defaultAppManager.currentCertificateHandlerName,
                            isDefault: defaultAppManager.isDefaultForCertificate,
                            actionTitle: "设为默认应用",
                            action: { defaultAppManager.setAsDefaultForCertificate() }
                        )

                        if !defaultAppManager.isRunningFromApplications {
                            HStack(spacing: 6) {
                                Image(systemName: "info.circle")
                                    .font(.system(size: 11.5))
                                Text("建议先将 PureEditor.app 放入「应用程序」文件夹后再设置默认关联。")
                                    .font(.system(size: 11))
                            }
                            .foregroundStyle(Color(nsColor: NSColor(hex: "#D97706")))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 2)
                        }

                        if let msg = defaultAppManager.feedbackMessage {
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 11.5))
                                Text(msg)
                                    .font(.system(size: 11.5, weight: .medium))
                            }
                            .foregroundStyle(chrome.accent)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 2)
                        }
                    }
                }

                // Section 2: Default View Mode & Editing
                sectionCard(title: "打开与编辑偏好", symbol: "rectangle.split.2x1") {
                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("打开已有 Markdown 文件的默认视图")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(chrome.foreground)

                            HStack(spacing: 4) {
                                ForEach([ViewMode.previewOnly, ViewMode.split, ViewMode.sourceOnly]) { mode in
                                    let selected = themeManager.defaultOpenViewMode == mode
                                    Button {
                                        themeManager.defaultOpenViewMode = mode
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: mode.symbolName)
                                                .font(.system(size: 12))
                                            Text(mode == .previewOnly ? "仅预览（推荐）" : mode.label)
                                                .font(.system(size: 12, weight: selected ? .semibold : .medium))
                                        }
                                        .foregroundStyle(selected ? chrome.accent : chrome.muted)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 30)
                                        .background(
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .fill(selected ? chrome.pillActiveBg : Color.clear)
                                                .shadow(color: selected ? Color.black.opacity(0.08) : .clear, radius: 1.5, y: 1)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(3)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(chrome.pillBg)
                            )

                            Text("提示：除 Markdown 外，其他文件（HTML、证书、代码等）及新建空白文件默认均以源码模式打开。")
                                .font(.system(size: 11))
                                .foregroundStyle(chrome.muted)
                        }

                        Divider().overlay(chrome.border)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Markdown 预览阅读宽度")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(chrome.foreground)

                            HStack(spacing: 4) {
                                ForEach(ReadingWidth.allCases) { width in
                                    let selected = themeManager.readingWidth == width
                                    Button {
                                        themeManager.readingWidth = width
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: width.symbolName)
                                                .font(.system(size: 11.5))
                                            Text(width.label)
                                                .font(.system(size: 12, weight: selected ? .semibold : .medium))
                                        }
                                        .foregroundStyle(selected ? chrome.accent : chrome.muted)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 30)
                                        .background(
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .fill(selected ? chrome.pillActiveBg : Color.clear)
                                                .shadow(color: selected ? Color.black.opacity(0.08) : .clear, radius: 1.5, y: 1)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(3)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(chrome.pillBg)
                            )
                        }

                        Divider().overlay(chrome.border)

                        HStack {
                            Text("编辑器字号")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(chrome.foreground)
                            Spacer()
                            HStack(spacing: 8) {
                                Button {
                                    themeManager.decreaseFontSize()
                                } label: {
                                    Image(systemName: "minus")
                                        .frame(width: 24, height: 22)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)

                                Text("\(Int(themeManager.fontSize)) pt")
                                    .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                                    .frame(width: 44)

                                Button {
                                    themeManager.increaseFontSize()
                                } label: {
                                    Image(systemName: "plus")
                                        .frame(width: 24, height: 22)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }

                        HStack {
                            Text("源码区显示行号")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(chrome.foreground)
                            Spacer()
                            Toggle("", isOn: $themeManager.showLineNumbers)
                                .toggleStyle(.switch)
                                .labelsHidden()
                                .controlSize(.small)
                        }
                    }
                }

                // Section 3: Theme & Updates
                sectionCard(title: "主题与更新", symbol: "paintpalette") {
                    VStack(spacing: 12) {
                        HStack(spacing: 8) {
                            ForEach(AppTheme.allCases) { theme in
                                let selected = themeManager.selectedTheme == theme
                                Button {
                                    themeManager.selectedTheme = theme
                                } label: {
                                    HStack(spacing: 6) {
                                        Circle()
                                            .fill(Color(nsColor: NSColor(hex: theme.swatchHex)))
                                            .frame(width: 9, height: 9)
                                        Text(theme.shortName)
                                            .font(.system(size: 12, weight: selected ? .semibold : .medium))
                                            .foregroundStyle(selected ? chrome.accent : chrome.foreground.opacity(0.88))
                                    }
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 32)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(selected ? chrome.accentSoftBg : chrome.pillBg.opacity(0.75))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                    .strokeBorder(selected ? chrome.accent : Color.clear, lineWidth: 1.2)
                                            )
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        Divider().overlay(chrome.border)

                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("每周自动静默检查更新")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(chrome.foreground)
                                Text("当前版本：v\(updateChecker.currentVersion)（构建 \(updateChecker.currentBuild)）· 源：pureeditor.pages.dev")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(chrome.muted)
                            }
                            Spacer()
                            Toggle("", isOn: $themeManager.autoCheckUpdates)
                                .toggleStyle(.switch)
                                .labelsHidden()
                                .controlSize(.small)
                        }

                        HStack {
                            HStack(spacing: 4) {
                                Text("Made by")
                                    .font(.system(size: 11))
                                    .foregroundStyle(chrome.muted)
                                Button {
                                    if let url = URL(string: "https://sampoy.cn") {
                                        NSWorkspace.shared.open(url)
                                    }
                                } label: {
                                    Text("@sampoy")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(chrome.accent)
                                }
                                .buttonStyle(.plain)
                                .help("访问作者主页 https://sampoy.cn")
                            }
                            Spacer()
                            Button(updateChecker.isChecking ? "正在检查..." : "立即检查更新") {
                                updateChecker.checkManually()
                            }
                            .disabled(updateChecker.isChecking)
                            .controlSize(.small)
                        }
                    }
                }
            }
            .padding(20)
        }
        .background(chrome.toolbarBg)
        .onAppear {
            defaultAppManager.refreshStatus()
        }
    }

    private func sectionCard<Content: View>(title: String, symbol: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(chrome.accent)
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(chrome.foreground)
            }
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(chrome.editorBg)
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(chrome.border, lineWidth: 1)
                )
        )
    }

    private func associationRow(
        title: String,
        currentHandler: String,
        isDefault: Bool,
        actionTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(chrome.foreground)
                HStack(spacing: 5) {
                    Circle()
                        .fill(isDefault ? Color(nsColor: NSColor(hex: "#28C840")) : Color(nsColor: NSColor(hex: "#FF9F0A")))
                        .frame(width: 6.5, height: 6.5)
                    Text(isDefault ? "当前默认：PureEditor（已关联）" : "当前默认：\(currentHandler)")
                        .font(.system(size: 11))
                        .foregroundStyle(chrome.muted)
                }
            }
            Spacer()
            if isDefault {
                Label("已设为默认", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color(nsColor: NSColor(hex: "#22A047")))
            } else {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(defaultAppManager.isUpdating)
            }
        }
    }
}
