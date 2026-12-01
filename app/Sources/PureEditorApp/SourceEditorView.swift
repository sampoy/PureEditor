import AppKit
import PureEditorCore
import SwiftUI

final class LineNumberGutterView: NSView {
    var gutterBackground: NSColor = .controlBackgroundColor
    var gutterForeground: NSColor = .secondaryLabelColor
    var gutterActiveColor: NSColor = .labelColor
    var gutterActiveHighlight: NSColor = NSColor.controlAccentColor.withAlphaComponent(0.12)
    var borderColor: NSColor = .separatorColor
    var editorFontSize: CGFloat = 14

    weak var textView: NSTextView?
    weak var scrollView: NSScrollView?

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        gutterBackground.setFill()
        dirtyRect.fill()

        borderColor.setFill()
        NSRect(x: bounds.maxX - 1, y: dirtyRect.minY, width: 1, height: dirtyRect.height).fill()

        guard let textView,
              let scrollView,
              let layoutManager = textView.layoutManager,
              let textContainer = textView.textContainer else {
            return
        }

        let visibleRect = scrollView.contentView.bounds
        let textOrigin = textView.textContainerOrigin
        let nsString = textView.string as NSString
        let totalLength = nsString.length

        let font = NSFont.monospacedDigitSystemFont(ofSize: max(10, editorFontSize - 2.5), weight: .regular)
        let activeLocation = textView.selectedRange().location

        if totalLength == 0 {
            drawLineNumber(1, y: textOrigin.y - visibleRect.origin.y + 2, height: editorFontSize * 1.4, isActive: true, font: font)
            return
        }

        let visibleGlyphRange = layoutManager.glyphRange(forBoundingRect: visibleRect, in: textContainer)
        guard visibleGlyphRange.length > 0 else { return }

        let firstVisibleChar = layoutManager.characterIndexForGlyph(at: visibleGlyphRange.location)

        var lineNumber = 1
        var scanIndex = 0
        while scanIndex < firstVisibleChar {
            let lineRange = nsString.lineRange(for: NSRange(location: scanIndex, length: 0))
            scanIndex = NSMaxRange(lineRange)
            lineNumber += 1
        }

        var charIndex = firstVisibleChar
        let maxVisibleChar = NSMaxRange(layoutManager.characterRange(forGlyphRange: visibleGlyphRange, actualGlyphRange: nil))

        while charIndex < totalLength && charIndex <= maxVisibleChar {
            let lineRange = nsString.lineRange(for: NSRange(location: charIndex, length: 0))
            let glyphIndex = layoutManager.glyphIndexForCharacter(at: lineRange.location)
            var lineRect = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil)
            lineRect.origin.y += textOrigin.y - visibleRect.origin.y

            let isActive = activeLocation >= lineRange.location && activeLocation <= NSMaxRange(lineRange)
            drawLineNumber(lineNumber, y: lineRect.minY, height: lineRect.height, isActive: isActive, font: font)

            charIndex = NSMaxRange(lineRange)
            lineNumber += 1
        }

        if totalLength > 0 && nsString.character(at: totalLength - 1) == 10 {
            let extraRect = layoutManager.extraLineFragmentRect
            if extraRect.height > 0 {
                let y = extraRect.minY + textOrigin.y - visibleRect.origin.y
                let isActive = activeLocation == totalLength
                drawLineNumber(lineNumber, y: y, height: extraRect.height, isActive: isActive, font: font)
            }
        }
    }

    private func drawLineNumber(_ number: Int, y: CGFloat, height: CGFloat, isActive: Bool, font: NSFont) {
        if isActive {
            gutterActiveHighlight.setFill()
            NSRect(x: 0, y: y, width: bounds.width - 1, height: height).fill()
        }
        let str = "\(number)" as NSString
        let effectiveFont = isActive
            ? NSFont.monospacedDigitSystemFont(ofSize: max(10, editorFontSize - 2.5), weight: .semibold)
            : font
        let attrs: [NSAttributedString.Key: Any] = [
            .font: effectiveFont,
            .foregroundColor: isActive ? gutterActiveColor : gutterForeground
        ]
        let size = str.size(withAttributes: attrs)
        let x = bounds.width - size.width - 10
        let drawY = y + (height - size.height) * 0.5
        str.draw(at: NSPoint(x: x, y: drawY), withAttributes: attrs)
    }
}

final class PureTextView: NSTextView {
    var onSaveShortcut: (() -> Void)?
    var activeLineHighlightColor: NSColor = NSColor.controlAccentColor.withAlphaComponent(0.06)

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        guard let layoutManager, let textContainer else { return }
        let selected = selectedRange()
        guard selected.length == 0 else { return }

        let ns = string as NSString
        let loc = min(selected.location, ns.length)
        let lineRect: NSRect
        if ns.length == 0 || (loc == ns.length && ns.character(at: max(0, ns.length - 1)) == 10) {
            let extra = layoutManager.extraLineFragmentRect
            guard extra.height > 0 else { return }
            lineRect = extra
        } else {
            let safeLoc = min(loc, max(0, ns.length - 1))
            let glyphIndex = layoutManager.glyphIndexForCharacter(at: safeLoc)
            guard glyphIndex < layoutManager.numberOfGlyphs else { return }
            lineRect = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil)
        }
        let origin = textContainerOrigin
        let highlight = NSRect(
            x: 0,
            y: lineRect.minY + origin.y,
            width: bounds.width,
            height: lineRect.height
        )
        if highlight.intersects(rect) {
            activeLineHighlightColor.setFill()
            highlight.fill()
        }
        _ = textContainer
    }

    override func insertTab(_ sender: Any?) {
        insertText("    ", replacementRange: selectedRange())
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if let chars = event.charactersIgnoringModifiers?.lowercased(), chars == "s" {
            if flags == .command || flags == .control {
                onSaveShortcut?()
                return true
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}

final class EditorContainerView: NSView {
    let gutterView: LineNumberGutterView
    let scrollView: NSScrollView
    let textView: PureTextView
    var showLineNumbers: Bool = true {
        didSet {
            if showLineNumbers != oldValue {
                gutterView.isHidden = !showLineNumbers
                needsLayout = true
            }
        }
    }

    private let gutterWidth: CGFloat = 46

    override init(frame frameRect: NSRect) {
        let safeRect = frameRect.width > 100 && frameRect.height > 100
            ? frameRect
            : NSRect(x: 0, y: 0, width: 600, height: 600)

        let scrollView = NSScrollView(frame: safeRect)
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = true
        scrollView.automaticallyAdjustsContentInsets = false

        // Explicit TextKit 1 stack for fast, deterministic syntax highlighting and line number calculation
        let textStorage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        textStorage.addLayoutManager(layoutManager)

        let textContainer = NSTextContainer(
            size: NSSize(width: safeRect.width - 40, height: CGFloat.greatestFiniteMagnitude)
        )
        textContainer.widthTracksTextView = true
        layoutManager.addTextContainer(textContainer)

        let textView = PureTextView(frame: safeRect, textContainer: textContainer)
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isRichText = false
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = true
        textView.autoresizingMask = [.width]
        textView.textContainerInset = NSSize(width: 18, height: 20)

        scrollView.documentView = textView

        let gutter = LineNumberGutterView(frame: NSRect(x: 0, y: 0, width: 46, height: safeRect.height))
        gutter.textView = textView
        gutter.scrollView = scrollView

        self.gutterView = gutter
        self.scrollView = scrollView
        self.textView = textView

        super.init(frame: safeRect)

        self.clipsToBounds = true
        addSubview(gutterView)
        addSubview(scrollView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        let w = bounds.width
        let h = bounds.height
        guard w > 0, h > 0 else { return }

        let gw: CGFloat = showLineNumbers ? gutterWidth : 0
        gutterView.isHidden = !showLineNumbers
        gutterView.frame = NSRect(x: 0, y: 0, width: gw, height: h)
        scrollView.frame = NSRect(x: gw, y: 0, width: max(0, w - gw), height: h)

        let contentW = max(80, scrollView.contentSize.width)
        if abs(textView.frame.width - contentW) > 0.5 {
            var tvFrame = textView.frame
            tvFrame.size.width = contentW
            tvFrame.size.height = max(tvFrame.size.height, scrollView.contentSize.height)
            textView.frame = tvFrame
        }
        gutterView.needsDisplay = true
    }
}

struct SourceEditorView: NSViewRepresentable {
    @Binding var text: String
    let fileKind: FileKind
    let theme: AppTheme
    let fontSize: CGFloat
    let showLineNumbers: Bool
    let isDarkSystem: Bool
    let jumpRequest: JumpRequest?
    let previewScrollSync: PreviewScrollSync?
    let formatRequest: FormatRequest?
    let focusEditorRequestID: UUID?
    let onTopLineChanged: (Int) -> Void
    let onCursorMoved: (Int, Int) -> Void
    let onSaveShortcut: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> EditorContainerView {
        let container = EditorContainerView(frame: NSRect(x: 0, y: 0, width: 600, height: 600))
        container.showLineNumbers = showLineNumbers
        container.textView.delegate = context.coordinator
        container.textView.onSaveShortcut = { [weak coordinator = context.coordinator] in
            coordinator?.parent.onSaveShortcut()
        }

        context.coordinator.container = container
        context.coordinator.textView = container.textView
        context.coordinator.scrollView = container.scrollView
        context.coordinator.gutterView = container.gutterView

        container.textView.string = text
        context.coordinator.applyThemeAndHighlight(force: true)

        container.scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            context.coordinator,
            selector: #selector(Coordinator.scrollViewDidScroll(_:)),
            name: NSView.boundsDidChangeNotification,
            object: container.scrollView.contentView
        )
        NotificationCenter.default.addObserver(
            context.coordinator,
            selector: #selector(Coordinator.selectionDidChange(_:)),
            name: NSTextView.didChangeSelectionNotification,
            object: container.textView
        )

        return container
    }

    func updateNSView(_ container: EditorContainerView, context: Context) {
        context.coordinator.parent = self
        let textView = container.textView

        if container.showLineNumbers != showLineNumbers {
            container.showLineNumbers = showLineNumbers
        }

        // Sync external text changes without breaking cursor or IME
        if !context.coordinator.isUpdatingFromTextView && textView.string != text && !textView.hasMarkedText() {
            let previousSelection = textView.selectedRange()
            textView.string = text
            let maxLoc = (text as NSString).length
            textView.setSelectedRange(NSRange(location: min(previousSelection.location, maxLoc), length: 0))
            context.coordinator.applyThemeAndHighlight(force: true)
        } else {
            context.coordinator.applyThemeAndHighlight(force: false)
        }

        if let req = jumpRequest, req.id != context.coordinator.lastJumpID {
            context.coordinator.lastJumpID = req.id
            context.coordinator.scrollToLine(req.line, moveCursor: true)
        }

        if let sync = previewScrollSync, sync.id != context.coordinator.lastPreviewSyncID {
            context.coordinator.lastPreviewSyncID = sync.id
            context.coordinator.scrollToLine(sync.line, moveCursor: false)
        }

        if let fmt = formatRequest, fmt.id != context.coordinator.lastFormatID {
            context.coordinator.lastFormatID = fmt.id
            context.coordinator.applyFormat(fmt.action)
        }

        if let focusID = focusEditorRequestID, focusID != context.coordinator.lastFocusID {
            context.coordinator.lastFocusID = focusID
            DispatchQueue.main.async {
                textView.window?.makeFirstResponder(textView)
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: SourceEditorView
        weak var container: EditorContainerView?
        weak var textView: PureTextView?
        weak var scrollView: NSScrollView?
        weak var gutterView: LineNumberGutterView?
        var isUpdatingFromTextView = false
        var lastJumpID: UUID?
        var lastPreviewSyncID: UUID?
        var lastFormatID: UUID?
        var lastFocusID: UUID?

        private var lastTheme: AppTheme?
        private var lastDarkSystem: Bool?
        private var lastFontSize: CGFloat?
        private var lastFileKind: FileKind?
        private var lastReportedLine: Int = 1
        private var suppressOutboundScrollUntil: Date = .distantPast
        private var highlightWorkItem: DispatchWorkItem?

        init(parent: SourceEditorView) {
            self.parent = parent
        }

        deinit {
            NotificationCenter.default.removeObserver(self)
        }

        func textDidChange(_ notification: Notification) {
            guard let textView else { return }
            isUpdatingFromTextView = true
            parent.text = textView.string
            isUpdatingFromTextView = false

            gutterView?.needsDisplay = true
            scheduleHighlight()
        }

        @objc func selectionDidChange(_ notification: Notification) {
            gutterView?.needsDisplay = true
            textView?.needsDisplay = true
            guard let textView else { return }
            let loc = textView.selectedRange().location
            let (line, col) = cursorPosition(at: loc, in: textView.string)
            parent.onCursorMoved(line, col)
        }

        @objc func scrollViewDidScroll(_ notification: Notification) {
            gutterView?.needsDisplay = true
            guard Date() >= suppressOutboundScrollUntil else { return }
            guard let textView,
                  let scrollView,
                  let layoutManager = textView.layoutManager,
                  let textContainer = textView.textContainer else {
                return
            }
            let visibleRect = scrollView.contentView.bounds
            let glyphRange = layoutManager.glyphRange(forBoundingRect: visibleRect, in: textContainer)
            guard glyphRange.length > 0 else { return }
            let charIndex = layoutManager.characterIndexForGlyph(at: glyphRange.location)
            let line = lineNumber(at: charIndex, in: textView.string)
            if line != lastReportedLine {
                lastReportedLine = line
                parent.onTopLineChanged(line)
            }
        }

        func applyThemeAndHighlight(force: Bool) {
            guard let textView else { return }
            let needsStyleUpdate = force
                || lastTheme != parent.theme
                || lastDarkSystem != parent.isDarkSystem
                || lastFontSize != parent.fontSize
                || lastFileKind != parent.fileKind

            guard needsStyleUpdate else { return }

            lastTheme = parent.theme
            lastDarkSystem = parent.isDarkSystem
            lastFontSize = parent.fontSize
            lastFileKind = parent.fileKind

            let palette = parent.theme.editorPalette(isDarkSystem: parent.isDarkSystem)
            let bgColor = NSColor(hex: palette.backgroundHex)
            let accent = NSColor(hex: palette.accentHex)
            textView.backgroundColor = bgColor
            scrollView?.backgroundColor = bgColor
            textView.insertionPointColor = accent
            textView.activeLineHighlightColor = accent.withAlphaComponent(parent.theme == .linear ? 0.09 : 0.055)
            textView.selectedTextAttributes = [
                .backgroundColor: NSColor(hex: palette.selectionHex)
            ]

            if let gutter = gutterView {
                gutter.gutterBackground = NSColor(hex: palette.gutterBackgroundHex)
                gutter.gutterForeground = NSColor(hex: palette.gutterForegroundHex)
                gutter.gutterActiveColor = accent
                gutter.gutterActiveHighlight = accent.withAlphaComponent(parent.theme == .linear ? 0.14 : 0.10)
                gutter.borderColor = NSColor(hex: palette.currentLineHex)
                gutter.editorFontSize = parent.fontSize
                gutter.needsDisplay = true
            }

            runHighlightNow()
        }

        private func scheduleHighlight() {
            highlightWorkItem?.cancel()
            let item = DispatchWorkItem { [weak self] in
                Task { @MainActor in
                    self?.runHighlightNow()
                }
            }
            highlightWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.04, execute: item)
        }

        private func runHighlightNow() {
            guard let textView, let storage = textView.textStorage else { return }
            if textView.hasMarkedText() { return }

            let selectedRanges = textView.selectedRanges
            SyntaxHighlighter.apply(
                to: storage,
                fileKind: parent.fileKind,
                theme: parent.theme,
                isDarkSystem: parent.isDarkSystem,
                fontSize: parent.fontSize
            )
            textView.selectedRanges = selectedRanges
            gutterView?.needsDisplay = true
        }

        func scrollToLine(_ targetLine: Int, moveCursor: Bool) {
            guard let textView,
                  let scrollView,
                  let layoutManager = textView.layoutManager else {
                return
            }
            let ns = textView.string as NSString
            let length = ns.length
            var currentLine = 1
            var index = 0
            while index < length && currentLine < targetLine {
                let lineRange = ns.lineRange(for: NSRange(location: index, length: 0))
                index = NSMaxRange(lineRange)
                currentLine += 1
            }
            let safeIndex = min(index, length)
            if moveCursor {
                textView.setSelectedRange(NSRange(location: safeIndex, length: 0))
            }
            let glyphIndex = layoutManager.glyphIndexForCharacter(at: safeIndex)
            let rect = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil)
            let targetPoint = NSPoint(x: 0, y: max(0, rect.minY))
            suppressOutboundScrollUntil = Date().addingTimeInterval(0.28)
            scrollView.contentView.scroll(to: targetPoint)
            scrollView.reflectScrolledClipView(scrollView.contentView)
            gutterView?.needsDisplay = true
        }

        func applyFormat(_ action: FormatAction) {
            guard let textView else { return }
            let range = textView.selectedRange()
            let ns = textView.string as NSString
            let selected = ns.substring(with: range)

            let replacement: String
            let cursorOffset: Int
            switch action {
            case .bold:
                replacement = selected.isEmpty ? "**加粗文本**" : "**\(selected)**"
                cursorOffset = selected.isEmpty ? 2 : replacement.count
            case .italic:
                replacement = selected.isEmpty ? "*斜体文本*" : "*\(selected)*"
                cursorOffset = selected.isEmpty ? 1 : replacement.count
            case .inlineCode:
                replacement = selected.isEmpty ? "`code`" : "`\(selected)`"
                cursorOffset = selected.isEmpty ? 1 : replacement.count
            case .link:
                replacement = selected.isEmpty ? "[链接标题](https://)" : "[\(selected)](https://)"
                cursorOffset = replacement.count - 1
            case .table:
                replacement = "\n| 列 1 | 列 2 | 列 3 |\n| :--- | :--- | :--- |\n| 内容 | 内容 | 内容 |\n"
                cursorOffset = replacement.count
            }

            if textView.shouldChangeText(in: range, replacementString: replacement) {
                textView.replaceCharacters(in: range, with: replacement)
                textView.didChangeText()
                if selected.isEmpty && action != .link && action != .table {
                    let innerLen = (replacement as NSString).length - cursorOffset * 2
                    textView.setSelectedRange(NSRange(location: range.location + cursorOffset, length: max(0, innerLen)))
                } else {
                    textView.setSelectedRange(NSRange(location: range.location + cursorOffset, length: 0))
                }
            }
        }

        private func cursorPosition(at charIndex: Int, in string: String) -> (Int, Int) {
            let ns = string as NSString
            let clamped = min(charIndex, ns.length)
            var line = 1
            var lineStart = 0
            var idx = 0
            while idx < clamped {
                let r = ns.lineRange(for: NSRange(location: idx, length: 0))
                if NSMaxRange(r) <= clamped {
                    line += 1
                    idx = NSMaxRange(r)
                    lineStart = idx
                } else {
                    lineStart = r.location
                    break
                }
            }
            return (line, max(1, clamped - lineStart + 1))
        }

        private func lineNumber(at charIndex: Int, in string: String) -> Int {
            let ns = string as NSString
            let clamped = min(charIndex, ns.length)
            var count = 1
            var idx = 0
            while idx < clamped {
                let r = ns.lineRange(for: NSRange(location: idx, length: 0))
                if NSMaxRange(r) <= clamped {
                    count += 1
                    idx = NSMaxRange(r)
                } else {
                    break
                }
            }
            return count
        }
    }
}
