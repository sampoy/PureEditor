import AppKit
import PureEditorCore
import SwiftUI

struct SidebarView: View {
    @Bindable var model: DocumentViewModel
    let chrome: ThemeChrome

    @State private var tocFilter: String = ""
    @State private var fileFilter: String = ""

    private var filteredTOC: [TOCItem] {
        let query = tocFilter.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return model.tocItems }
        return model.tocItems.filter { $0.title.localizedCaseInsensitiveContains(query) }
    }

    private var filteredFiles: [SiblingFileItem] {
        let query = fileFilter.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return model.siblingFiles }
        return model.siblingFiles.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Segmented Tab Switcher (Stitch style: icon + label)
            HStack(spacing: 3) {
                sidebarTabButton(tab: .outline, symbol: "list.bullet.indent", title: "大纲 (TOC)")
                sidebarTabButton(tab: .files, symbol: "folder", title: "同级文件")
            }
            .padding(3)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(chrome.pillBg)
            )
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 8)

            Rectangle()
                .fill(chrome.border)
                .frame(height: 1)

            switch model.sidebarTab {
            case .outline:
                outlineTabContent
            case .files:
                filesTabContent
            }
        }
        .background(chrome.sidebarBg)
    }

    private func sidebarTabButton(tab: SidebarTab, symbol: String, title: String) -> some View {
        let isSelected = model.sidebarTab == tab
        return Button {
            model.sidebarTab = tab
        } label: {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                Text(title)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
            }
            .foregroundStyle(isSelected ? chrome.accent : chrome.muted)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isSelected ? chrome.pillActiveBg : Color.clear)
                    .shadow(color: isSelected ? Color.black.opacity(0.07) : .clear, radius: 1.5, y: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Outline Tab

    @ViewBuilder
    private var outlineTabContent: some View {
        VStack(spacing: 0) {
            if model.fileKind.supportsOutline && !model.tocItems.isEmpty {
                searchField(placeholder: "过滤大纲节点...", text: $tocFilter)
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                    .padding(.bottom, 6)
            }

            if !model.fileKind.supportsOutline {
                emptySidebarState(
                    symbol: "list.bullet.indent",
                    title: "仅 Markdown 支持大纲",
                    subtitle: "切换到「同级文件」浏览目录"
                )
            } else if model.tocItems.isEmpty {
                emptySidebarState(
                    symbol: "text.alignleft",
                    title: "暂无标题大纲",
                    subtitle: "使用 # / ## 添加标题后自动生成"
                )
            } else if filteredTOC.isEmpty {
                emptySidebarState(
                    symbol: "magnifyingglass",
                    title: "未找到匹配标题",
                    subtitle: "换个关键词试试"
                )
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(filteredTOC) { item in
                            let isActive = item.id == model.activeHeadingID
                            Button {
                                model.jumpTo(item: item)
                            } label: {
                                HStack(spacing: 6) {
                                    if isActive {
                                        Image(systemName: "arrowtriangle.right.fill")
                                            .font(.system(size: 7))
                                            .foregroundStyle(chrome.accent)
                                    } else if item.level == 1 {
                                        Circle()
                                            .fill(chrome.accent.opacity(0.8))
                                            .frame(width: 5, height: 5)
                                    }

                                    Text(item.title)
                                        .font(.system(
                                            size: item.level == 1 ? 12.5 : 12,
                                            weight: item.level == 1 || isActive ? .semibold : (item.level == 2 ? .medium : .regular)
                                        ))
                                        .foregroundStyle(isActive ? chrome.accent : chrome.foreground.opacity(item.level <= 2 ? 0.92 : 0.74))
                                        .lineLimit(1)
                                        .truncationMode(.tail)

                                    Spacer(minLength: 4)

                                    Text(isActive ? "当前" : "H\(item.level)")
                                        .font(.system(size: 9.5, weight: isActive ? .semibold : .medium, design: .monospaced))
                                        .foregroundStyle(isActive ? chrome.accent : chrome.muted.opacity(0.65))
                                }
                                .padding(.leading, CGFloat(max(0, item.level - 1)) * 10 + 8)
                                .padding(.trailing, 8)
                                .padding(.vertical, 5.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(isActive ? chrome.accentSoftBg : Color.clear)
                                )
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                }
            }

            Rectangle()
                .fill(chrome.border)
                .frame(height: 1)

            // Bottom Live Document Stats Card (inspired by Stitch Screen 1)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    HStack(spacing: 4) {
                        Image(systemName: "chart.bar.doc.horizontal")
                            .font(.system(size: 11))
                            .foregroundStyle(chrome.accent)
                        Text("文档统计")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(chrome.muted)
                    }
                    Spacer()
                    HStack(spacing: 3) {
                        Image(systemName: "clock")
                            .font(.system(size: 10))
                        Text("约 \(model.estimatedReadingMinutes) 分钟")
                            .font(.system(size: 10.5))
                    }
                    .foregroundStyle(chrome.muted)
                }

                HStack(spacing: 8) {
                    statTile(label: "文档字符", value: "\(model.characterCount)")
                    statTile(label: "物理行数", value: "\(model.lineCount)")
                }
            }
            .padding(12)
            .background(chrome.subbarBg)
        }
    }

    private func statTile(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(chrome.muted)
            Text(value)
                .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(chrome.foreground)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(chrome.cardBg)
        )
    }

    // MARK: - Files Tab

    @ViewBuilder
    private var filesTabContent: some View {
        VStack(spacing: 0) {
            if let dirURL = model.currentDirectoryURL {
                VStack(spacing: 8) {
                    searchField(placeholder: "按文件名筛选...", text: $fileFilter)
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 8)

                // Directory breadcrumb strip
                HStack(spacing: 6) {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(chrome.accent.opacity(0.85))
                    Text(abbreviatedPath(dirURL))
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(chrome.muted)
                        .lineLimit(1)
                        .truncationMode(.head)
                    Spacer()
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([model.fileURL ?? dirURL])
                    } label: {
                        Image(systemName: "arrow.up.right.square")
                            .font(.system(size: 11))
                            .foregroundStyle(chrome.muted)
                    }
                    .buttonStyle(.plain)
                    .help("在访达中显示")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(chrome.subbarBg)

                Rectangle()
                    .fill(chrome.border)
                    .frame(height: 1)

                if filteredFiles.isEmpty {
                    emptySidebarState(
                        symbol: "doc.text.magnifyingglass",
                        title: "未找到匹配文件",
                        subtitle: "支持 .md / .html / .crt / .pem / .key 等文本文件"
                    )
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(filteredFiles) { item in
                                fileRow(item)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 8)
                    }
                }

                Rectangle()
                    .fill(chrome.border)
                    .frame(height: 1)

                // Bottom quick action bar (Stitch Screen 2)
                HStack(spacing: 8) {
                    Button {
                        model.onCreateSiblingFile?()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "plus")
                                .font(.system(size: 11.5, weight: .semibold))
                            Text("新建同级文件")
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .foregroundStyle(chrome.foreground.opacity(0.88))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(chrome.hoverBg)
                        )
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Button {
                        model.refreshSiblingFiles()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11.5))
                            .foregroundStyle(chrome.muted)
                            .frame(width: 26, height: 26)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(chrome.hoverBg)
                            )
                    }
                    .buttonStyle(.plain)
                    .help("刷新目录")
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(chrome.subbarBg)
            } else {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "folder.badge.plus")
                        .font(.system(size: 26, weight: .light))
                        .foregroundStyle(chrome.muted.opacity(0.8))
                    Text("尚未关联文件夹")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(chrome.foreground.opacity(0.88))
                    Text("保存当前文档或选择本地文件夹后，可在此快速切换同级文件。")
                        .font(.system(size: 11))
                        .foregroundStyle(chrome.muted)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                    Button("选择文件夹...") {
                        model.chooseFolderForSidebar()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func fileRow(_ item: SiblingFileItem) -> some View {
        let badgeStyle = fileBadgeColors(for: item.fileKind, isCurrent: item.isCurrent)
        return Button {
            if !item.isCurrent {
                let forceNewTab = NSEvent.modifierFlags.contains(.command)
                model.onOpenFile?(item.url, forceNewTab)
            }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: fileIcon(for: item.fileKind))
                    .font(.system(size: 12))
                    .foregroundStyle(item.isCurrent ? chrome.accent : badgeStyle.iconColor)
                    .frame(width: 15)

                Text(item.name)
                    .font(.system(size: 12, weight: item.isCurrent ? .semibold : .regular))
                    .foregroundStyle(item.isCurrent ? chrome.accent : chrome.foreground.opacity(0.9))
                    .lineLimit(1)
                    .truncationMode(.middle)

                Spacer(minLength: 4)

                Text(".\(item.fileKind.badge)")
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(badgeStyle.fg)
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(badgeStyle.bg)
                    )

                if item.isCurrent {
                    Circle()
                        .fill(chrome.accent)
                        .frame(width: 5.5, height: 5.5)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(item.isCurrent ? chrome.accentSoftBg : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(item.isCurrent ? "当前打开文件" : "单击切换（有未保存修改时自动新开标签页；按住 ⌘ 单击强制新开标签页）")
        .contextMenu {
            if !item.isCurrent {
                Button("在当前窗口打开") {
                    model.onOpenFile?(item.url, false)
                }
                Button("在新标签页打开") {
                    model.onOpenFile?(item.url, true)
                }
                Divider()
            }
            Button("在访达中显示") {
                NSWorkspace.shared.activateFileViewerSelecting([item.url])
            }
        }
    }

    private func searchField(placeholder: String, text: Binding<String>) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11))
                .foregroundStyle(chrome.muted)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 11.5))
                .foregroundStyle(chrome.foreground)
            if !text.wrappedValue.isEmpty {
                Button {
                    text.wrappedValue = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(chrome.muted)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5.5)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(chrome.pillBg.opacity(0.85))
        )
    }

    private func fileIcon(for kind: FileKind) -> String {
        switch kind {
        case .markdown: "doc.text"
        case .html: "globe"
        case .certificate(.key): "key"
        case .certificate(.csr), .certificate(.pub): "doc.badge.gearshape"
        case .certificate: "checkmark.seal"
        case .code(.css): "paintbrush"
        case .code(.php): "chevron.left.forwardslash.chevron.right"
        case .code(.json): "curlybraces"
        case .code: "doc.plaintext"
        case .plainText: "doc"
        }
    }

    private func fileBadgeColors(for kind: FileKind, isCurrent: Bool) -> (fg: Color, bg: Color, iconColor: Color) {
        if isCurrent {
            return (.white, chrome.accent, chrome.accent)
        }
        switch kind {
        case .markdown:
            return (chrome.muted, chrome.pillBg, chrome.muted)
        case .html:
            let tint = Color(nsColor: NSColor(hex: "#C94A4A"))
            return (tint, tint.opacity(0.14), tint)
        case .certificate(.key):
            let tint = Color(nsColor: NSColor(hex: "#D97706"))
            return (tint, tint.opacity(0.14), tint)
        case .certificate:
            let tint = Color(nsColor: NSColor(hex: "#0D9488"))
            return (tint, tint.opacity(0.14), tint)
        case .code(.css):
            let tint = Color(nsColor: NSColor(hex: "#4F5BD5"))
            return (tint, tint.opacity(0.14), tint)
        case .code(.php):
            let tint = Color(nsColor: NSColor(hex: "#7C3AED"))
            return (tint, tint.opacity(0.14), tint)
        default:
            return (chrome.muted, chrome.pillBg, chrome.muted)
        }
    }

    private func abbreviatedPath(_ url: URL) -> String {
        let path = url.path
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path.hasPrefix(home) {
            return "~" + path.dropFirst(home.count) + "/"
        }
        return path + "/"
    }

    private func emptySidebarState(symbol: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(chrome.muted.opacity(0.75))
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(chrome.foreground.opacity(0.82))
            Text(subtitle)
                .font(.system(size: 11))
                .foregroundStyle(chrome.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 14)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
