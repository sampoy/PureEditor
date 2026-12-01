import AppKit
import PureEditorCore
import SwiftUI

final class EditorWindowController: NSWindowController, NSToolbarDelegate {
    let pureDocument: PureDocument

    private enum ToolbarID {
        static let toolbar = NSToolbar.Identifier("PureEditorUnifiedToolbar")
        static let leading = NSToolbarItem.Identifier("pureEditor.leading")
        static let center = NSToolbarItem.Identifier("pureEditor.center")
        static let trailing = NSToolbarItem.Identifier("pureEditor.trailing")
    }

    init(document: PureDocument) {
        self.pureDocument = document

        let rootView = EditorWorkspaceView(
            model: document.viewModel,
            themeManager: ThemeManager.shared,
            updateChecker: UpdateChecker.shared
        )
        let hostingController = NSHostingController(rootView: rootView)

        let window = NSWindow(contentViewController: hostingController)
        window.setContentSize(NSSize(width: 1240, height: 800))
        window.minSize = NSSize(width: 760, height: 460)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.title = document.viewModel.displayTitle
        window.titleVisibility = .hidden
        window.representedURL = document.fileURL
        window.tabbingMode = .preferred
        window.toolbarStyle = .unified
        window.center()

        if let appearanceName = ThemeManager.shared.selectedTheme.preferredAppearanceName {
            window.appearance = NSAppearance(named: appearanceName)
        }

        super.init(window: window)

        let toolbar = NSToolbar(identifier: ToolbarID.toolbar)
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        toolbar.centeredItemIdentifiers = [ToolbarID.center]
        window.toolbar = toolbar
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - NSToolbarDelegate

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [
            ToolbarID.leading,
            .flexibleSpace,
            ToolbarID.center,
            .flexibleSpace,
            ToolbarID.trailing
        ]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(
        _ toolbar: NSToolbar,
        itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        let item = NSToolbarItem(itemIdentifier: itemIdentifier)
        item.isBordered = false

        switch itemIdentifier {
        case ToolbarID.leading:
            let host = NSHostingView(
                rootView: ToolbarLeadingView(
                    model: pureDocument.viewModel,
                    themeManager: ThemeManager.shared
                )
            )
            host.sizingOptions = .intrinsicContentSize
            item.view = host
            return item

        case ToolbarID.center:
            let host = NSHostingView(
                rootView: ToolbarCenterView(
                    model: pureDocument.viewModel,
                    themeManager: ThemeManager.shared
                )
            )
            host.sizingOptions = .intrinsicContentSize
            item.view = host
            return item

        case ToolbarID.trailing:
            let host = NSHostingView(
                rootView: ToolbarTrailingView(
                    model: pureDocument.viewModel,
                    themeManager: ThemeManager.shared
                )
            )
            host.sizingOptions = .intrinsicContentSize
            item.view = host
            return item

        default:
            return nil
        }
    }
}
