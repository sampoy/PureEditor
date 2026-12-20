import AppKit
import Foundation
import Observation
import PureEditorCore
import SwiftUI

@Observable
final class ThemeManager {
    static let shared = ThemeManager()

    private enum Keys {
        static let theme = "pureEditor.selectedTheme"
        static let fontSize = "pureEditor.fontSize"
        static let showLineNumbers = "pureEditor.showLineNumbers"
        static let defaultOpenViewMode = "pureEditor.defaultOpenViewMode"
        static let readingWidth = "pureEditor.readingWidth"
        static let autoCheckUpdates = "pureEditor.autoCheckUpdates"
    }

    var selectedTheme: AppTheme {
        didSet {
            UserDefaults.standard.set(selectedTheme.rawValue, forKey: Keys.theme)
            applyWindowAppearances()
        }
    }

    var fontSize: CGFloat {
        didSet {
            UserDefaults.standard.set(Double(fontSize), forKey: Keys.fontSize)
        }
    }

    var showLineNumbers: Bool {
        didSet {
            UserDefaults.standard.set(showLineNumbers, forKey: Keys.showLineNumbers)
        }
    }

    var defaultOpenViewMode: ViewMode {
        didSet {
            UserDefaults.standard.set(defaultOpenViewMode.rawValue, forKey: Keys.defaultOpenViewMode)
        }
    }

    var readingWidth: ReadingWidth {
        didSet {
            UserDefaults.standard.set(readingWidth.rawValue, forKey: Keys.readingWidth)
        }
    }

    var autoCheckUpdates: Bool {
        didSet {
            UserDefaults.standard.set(autoCheckUpdates, forKey: Keys.autoCheckUpdates)
        }
    }

    private init() {
        let savedTheme = UserDefaults.standard.string(forKey: Keys.theme)
            .flatMap(AppTheme.init(rawValue:)) ?? .apple
        self.selectedTheme = savedTheme

        let savedFontSize = UserDefaults.standard.double(forKey: Keys.fontSize)
        self.fontSize = savedFontSize >= 10 && savedFontSize <= 28 ? CGFloat(savedFontSize) : 14

        if UserDefaults.standard.object(forKey: Keys.showLineNumbers) == nil {
            self.showLineNumbers = true
        } else {
            self.showLineNumbers = UserDefaults.standard.bool(forKey: Keys.showLineNumbers)
        }

        let savedOpenMode = UserDefaults.standard.string(forKey: Keys.defaultOpenViewMode)
            .flatMap(ViewMode.init(rawValue:)) ?? .previewOnly
        self.defaultOpenViewMode = savedOpenMode

        let savedReadingWidthRaw = UserDefaults.standard.string(forKey: Keys.readingWidth)
        if savedReadingWidthRaw == "full" {
            self.readingWidth = .wide
        } else {
            self.readingWidth = savedReadingWidthRaw.flatMap(ReadingWidth.init(rawValue:)) ?? .standard
        }

        if UserDefaults.standard.object(forKey: Keys.autoCheckUpdates) == nil {
            self.autoCheckUpdates = true
        } else {
            self.autoCheckUpdates = UserDefaults.standard.bool(forKey: Keys.autoCheckUpdates)
        }
    }

    func increaseFontSize() {
        fontSize = min(26, fontSize + 1)
    }

    func decreaseFontSize() {
        fontSize = max(11, fontSize - 1)
    }

    func resetFontSize() {
        fontSize = 14
    }

    func applyWindowAppearances() {
        let appearance = selectedTheme.preferredAppearanceName.flatMap(NSAppearance.init(named:))
        for window in NSApp.windows {
            window.appearance = appearance
        }
    }
}

struct ThemeChrome {
    let toolbarBg: Color
    let subbarBg: Color
    let sidebarBg: Color
    let editorBg: Color
    let previewBg: Color
    let border: Color
    let foreground: Color
    let muted: Color
    let accent: Color
    let accentSoftBg: Color
    let pillBg: Color
    let pillActiveBg: Color
    let pillActiveFg: Color
    let cardBg: Color
    let hoverBg: Color

    static func resolve(theme: AppTheme, colorScheme: ColorScheme) -> ThemeChrome {
        switch theme {
        case .apple:
            if colorScheme == .dark {
                return ThemeChrome(
                    toolbarBg: Color(nsColor: NSColor(hex: "#222226")),
                    subbarBg: Color(nsColor: NSColor(hex: "#1E1E22")),
                    sidebarBg: Color(nsColor: NSColor(hex: "#1B1B1E")),
                    editorBg: Color(nsColor: NSColor(hex: "#19191C")),
                    previewBg: Color(nsColor: NSColor(hex: "#1D1D20")),
                    border: Color(nsColor: NSColor(hex: "#323238")),
                    foreground: Color(nsColor: NSColor(hex: "#F2F2F7")),
                    muted: Color(nsColor: NSColor(hex: "#98989F")),
                    accent: Color(nsColor: NSColor(hex: "#0A84FF")),
                    accentSoftBg: Color(nsColor: NSColor(hex: "#0A84FF")).opacity(0.18),
                    pillBg: Color(nsColor: NSColor(hex: "#2C2C30")),
                    pillActiveBg: Color(nsColor: NSColor(hex: "#3C3C42")),
                    pillActiveFg: Color(nsColor: NSColor(hex: "#FFFFFF")),
                    cardBg: Color(nsColor: NSColor(hex: "#252529")),
                    hoverBg: Color.white.opacity(0.06)
                )
            } else {
                return ThemeChrome(
                    toolbarBg: Color(nsColor: NSColor(hex: "#F8F7F9")),
                    subbarBg: Color(nsColor: NSColor(hex: "#F4F2F5")),
                    sidebarBg: Color(nsColor: NSColor(hex: "#F6F5F7")),
                    editorBg: Color(nsColor: NSColor(hex: "#FFFFFF")),
                    previewBg: Color(nsColor: NSColor(hex: "#FCFBFC")),
                    border: Color(nsColor: NSColor(hex: "#E5E5EA")),
                    foreground: Color(nsColor: NSColor(hex: "#1B1B1D")),
                    muted: Color(nsColor: NSColor(hex: "#6E717C")),
                    accent: Color(nsColor: NSColor(hex: "#0066D6")),
                    accentSoftBg: Color(nsColor: NSColor(hex: "#DDE8FF")),
                    pillBg: Color(nsColor: NSColor(hex: "#ECEAEF")),
                    pillActiveBg: Color(nsColor: NSColor(hex: "#FFFFFF")),
                    pillActiveFg: Color(nsColor: NSColor(hex: "#1B1B1D")),
                    cardBg: Color(nsColor: NSColor(hex: "#EFECEF")),
                    hoverBg: Color.black.opacity(0.045)
                )
            }
        case .bear:
            return ThemeChrome(
                toolbarBg: Color(nsColor: NSColor(hex: "#F4F0E8")),
                subbarBg: Color(nsColor: NSColor(hex: "#F1ECE3")),
                sidebarBg: Color(nsColor: NSColor(hex: "#F3EFEA")),
                editorBg: Color(nsColor: NSColor(hex: "#FAF8F4")),
                previewBg: Color(nsColor: NSColor(hex: "#FBFAF7")),
                border: Color(nsColor: NSColor(hex: "#E6DFD3")),
                foreground: Color(nsColor: NSColor(hex: "#2F2A26")),
                muted: Color(nsColor: NSColor(hex: "#7F766C")),
                accent: Color(nsColor: NSColor(hex: "#C94A4A")),
                accentSoftBg: Color(nsColor: NSColor(hex: "#C94A4A")).opacity(0.14),
                pillBg: Color(nsColor: NSColor(hex: "#E8E2D5")),
                pillActiveBg: Color(nsColor: NSColor(hex: "#FBFAF7")),
                pillActiveFg: Color(nsColor: NSColor(hex: "#C94A4A")),
                cardBg: Color(nsColor: NSColor(hex: "#EBE5D9")),
                hoverBg: Color.black.opacity(0.04)
            )
        case .linear:
            return ThemeChrome(
                toolbarBg: Color(nsColor: NSColor(hex: "#121318")),
                subbarBg: Color(nsColor: NSColor(hex: "#0F1015")),
                sidebarBg: Color(nsColor: NSColor(hex: "#0B0C0E")),
                editorBg: Color(nsColor: NSColor(hex: "#121316")),
                previewBg: Color(nsColor: NSColor(hex: "#0E0F12")),
                border: Color(nsColor: NSColor(hex: "#22232A")),
                foreground: Color(nsColor: NSColor(hex: "#E6E8EF")),
                muted: Color(nsColor: NSColor(hex: "#8A8F9E")),
                accent: Color(nsColor: NSColor(hex: "#818CF8")),
                accentSoftBg: Color(nsColor: NSColor(hex: "#5E6AD2")).opacity(0.22),
                pillBg: Color(nsColor: NSColor(hex: "#1B1D26")),
                pillActiveBg: Color(nsColor: NSColor(hex: "#2A2D3C")),
                pillActiveFg: Color(nsColor: NSColor(hex: "#FFFFFF")),
                cardBg: Color(nsColor: NSColor(hex: "#171921")),
                hoverBg: Color.white.opacity(0.06)
            )
        }
    }
}
