import AppKit
import Foundation

public struct HighlightRule: Sendable {
    public let pattern: String
    public let options: NSRegularExpression.Options
    public let style: TokenStyle

    public enum TokenStyle: Sendable {
        case heading
        case bold
        case italic
        case inlineCode
        case codeBlock
        case quote
        case listMarker
        case link
        case strikethrough
        case keyword
        case string
        case number
        case comment
        case variable
        case tag
        case attribute
    }
}

public enum SyntaxHighlighter {
    public static func apply(
        to storage: NSTextStorage,
        fileKind: FileKind,
        theme: AppTheme,
        isDarkSystem: Bool,
        fontSize: CGFloat = 14
    ) {
        let text = storage.string
        let fullRange = NSRange(location: 0, length: (text as NSString).length)
        guard fullRange.length > 0 else { return }

        let palette = theme.editorPalette(isDarkSystem: isDarkSystem)
        let baseFont = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        let boldFont = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .semibold)
        let headingFont = NSFont.monospacedSystemFont(ofSize: fontSize + 1, weight: .bold)

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineHeightMultiple = theme == .bear ? 1.55 : 1.48

        let baseColor = NSColor(hex: palette.foregroundHex)
        let accentColor = NSColor(hex: palette.accentHex)
        let secondaryAccent = NSColor(hex: palette.secondaryAccentHex)
        let mutedColor = NSColor(hex: palette.mutedHex)
        let codeBg = NSColor(hex: palette.codeBgHex)
        let stringColor = NSColor(hex: palette.stringHex)
        let numberColor = NSColor(hex: palette.numberHex)
        let variableColor = NSColor(hex: palette.variableHex)

        storage.beginEditing()
        storage.setAttributes(
            [
                .font: baseFont,
                .foregroundColor: baseColor,
                .paragraphStyle: paragraph
            ],
            range: fullRange
        )

        let rules = rulesFor(fileKind: fileKind)
        for rule in rules {
            guard let regex = try? NSRegularExpression(pattern: rule.pattern, options: rule.options) else {
                continue
            }
            let matches = regex.matches(in: text, range: fullRange)
            for match in matches {
                let r = match.range
                switch rule.style {
                case .heading:
                    storage.addAttributes([.foregroundColor: accentColor, .font: headingFont], range: r)
                case .bold:
                    storage.addAttributes([.font: boldFont, .foregroundColor: baseColor], range: r)
                case .italic:
                    storage.addAttribute(.obliqueness, value: 0.16, range: r)
                case .inlineCode:
                    storage.addAttributes([.foregroundColor: secondaryAccent, .backgroundColor: codeBg], range: r)
                case .codeBlock:
                    storage.addAttributes([.foregroundColor: mutedColor, .backgroundColor: codeBg], range: r)
                case .quote:
                    storage.addAttribute(.foregroundColor, value: mutedColor, range: r)
                case .listMarker:
                    storage.addAttributes([.foregroundColor: accentColor, .font: boldFont], range: r)
                case .link:
                    storage.addAttribute(.foregroundColor, value: accentColor, range: r)
                case .strikethrough:
                    storage.addAttributes([.foregroundColor: mutedColor, .strikethroughStyle: NSUnderlineStyle.single.rawValue], range: r)
                case .keyword:
                    storage.addAttributes([.foregroundColor: accentColor, .font: boldFont], range: r)
                case .string:
                    storage.addAttribute(.foregroundColor, value: stringColor, range: r)
                case .number:
                    storage.addAttribute(.foregroundColor, value: numberColor, range: r)
                case .comment:
                    storage.addAttribute(.foregroundColor, value: mutedColor, range: r)
                case .variable:
                    storage.addAttribute(.foregroundColor, value: variableColor, range: r)
                case .tag:
                    storage.addAttributes([.foregroundColor: accentColor, .font: boldFont], range: r)
                case .attribute:
                    storage.addAttribute(.foregroundColor, value: variableColor, range: r)
                }
            }
        }
        storage.endEditing()
    }

    public static func rulesFor(fileKind: FileKind) -> [HighlightRule] {
        switch fileKind {
        case .markdown:
            return [
                HighlightRule(pattern: #"(?m)^#{1,6}\s+.*$"#, options: [], style: .heading),
                HighlightRule(pattern: #"(?m)^>\s*.*$"#, options: [], style: .quote),
                HighlightRule(pattern: #"(?m)^\s*(?:[-*+]|\d+\.)\s+(?:\[[ xX]\]\s+)?"#, options: [], style: .listMarker),
                HighlightRule(pattern: #"\*\*[^\*\n]+\*\*|__[^_\n]+__"#, options: [], style: .bold),
                HighlightRule(pattern: #"(?<!\*)\*[^\*\n]+\*(?!\*)"#, options: [], style: .italic),
                HighlightRule(pattern: #"~~[^~\n]+~~"#, options: [], style: .strikethrough),
                HighlightRule(pattern: #"!?\[[^\]]*\]\([^\)]+\)"#, options: [], style: .link),
                HighlightRule(pattern: #"`[^`\n]+`"#, options: [], style: .inlineCode),
                HighlightRule(pattern: #"(?ms)^```[^\n]*\n[\s\S]*?^```"#, options: [], style: .codeBlock)
            ]
        case .html:
            return [
                HighlightRule(pattern: #"</?[a-zA-Z0-9_-]+"#, options: [], style: .tag),
                HighlightRule(pattern: #"\b[a-zA-Z-:]+(?==)"#, options: [], style: .attribute),
                HighlightRule(pattern: #"\"[^\"]*\"|'[^']*'"#, options: [], style: .string),
                HighlightRule(pattern: #"<!--[\s\S]*?-->"#, options: [], style: .comment)
            ]
        case .certificate:
            return [
                HighlightRule(pattern: #"(?m)^-----BEGIN [A-Z0-9 ]+-----\s*$"#, options: [], style: .tag),
                HighlightRule(pattern: #"(?m)^-----END [A-Z0-9 ]+-----\s*$"#, options: [], style: .tag),
                HighlightRule(pattern: #"(?m)^(?:Proc-Type|DEK-Info|Version|Comment|Hash|Charset|subject|issuer|Bag Attributes|friendlyName|localKeyID)\s*[:=].*$"#, options: [], style: .attribute),
                HighlightRule(pattern: #"(?m)^#.*$"#, options: [], style: .comment)
            ]
        case .code(let lang):
            switch lang {
            case .php:
                return [
                    HighlightRule(pattern: #"<\?php|\?>"#, options: [], style: .tag),
                    HighlightRule(pattern: #"\b(function|class|interface|trait|extends|implements|public|private|protected|static|return|if|else|elseif|foreach|as|for|while|switch|case|default|new|use|namespace|echo|require|require_once|include|true|false|null|try|catch|throw|array|match)\b"#, options: [], style: .keyword),
                    HighlightRule(pattern: #"\$[a-zA-Z_][a-zA-Z0-9_]*"#, options: [], style: .variable),
                    HighlightRule(pattern: #"\b\d+(?:\.\d+)?\b"#, options: [], style: .number),
                    HighlightRule(pattern: #"\"(?:\\.|[^\"])*\"|'(?:\\.|[^'])*'"#, options: [], style: .string),
                    HighlightRule(pattern: #"//[^\n]*|#[^\n]*|/\*[\s\S]*?\*/"#, options: [], style: .comment)
                ]
            case .css:
                return [
                    HighlightRule(pattern: #"@[a-zA-Z-]+"#, options: [], style: .keyword),
                    HighlightRule(pattern: #"[.#][a-zA-Z_-][a-zA-Z0-9_-]*"#, options: [], style: .tag),
                    HighlightRule(pattern: #"\b[a-z-]+(?=\s*:)"#, options: [], style: .attribute),
                    HighlightRule(pattern: #"#[0-9a-fA-F]{3,8}\b|\b\d+(?:\.\d+)?(?:px|rem|em|%|vh|vw|s|ms)?\b"#, options: [], style: .number),
                    HighlightRule(pattern: #"\"[^\"]*\"|'[^']*'"#, options: [], style: .string),
                    HighlightRule(pattern: #"/\*[\s\S]*?\*/"#, options: [], style: .comment)
                ]
            case .javascript, .typescript:
                return [
                    HighlightRule(pattern: #"\b(import|export|from|const|let|var|function|return|if|else|for|of|in|while|class|extends|new|async|await|try|catch|throw|true|false|null|undefined|interface|type|enum|default)\b"#, options: [], style: .keyword),
                    HighlightRule(pattern: #"\b\d+(?:\.\d+)?\b"#, options: [], style: .number),
                    HighlightRule(pattern: #"\"(?:\\.|[^\"])*\"|'(?:\\.|[^'])*'|`(?:\\.|[^`])*`"#, options: [], style: .string),
                    HighlightRule(pattern: #"//[^\n]*|/\*[\s\S]*?\*/"#, options: [], style: .comment)
                ]
            case .json:
                return [
                    HighlightRule(pattern: #"\"[^\"]+\"(?=\s*:)"#, options: [], style: .attribute),
                    HighlightRule(pattern: #":\s*\"(?:\\.|[^\"])*\""#, options: [], style: .string),
                    HighlightRule(pattern: #"\b(true|false|null)\b"#, options: [], style: .keyword),
                    HighlightRule(pattern: #"\b-?\d+(?:\.\d+)?\b"#, options: [], style: .number)
                ]
            case .swift:
                return [
                    HighlightRule(pattern: #"\b(import|struct|class|enum|protocol|extension|func|let|var|if|else|guard|return|switch|case|default|for|in|while|try|catch|throw|throws|async|await|public|private|internal|static|final|true|false|nil|some|any|actor|self)\b"#, options: [], style: .keyword),
                    HighlightRule(pattern: #"\b\d+(?:\.\d+)?\b"#, options: [], style: .number),
                    HighlightRule(pattern: #"\"(?:\\.|[^\"])*\""#, options: [], style: .string),
                    HighlightRule(pattern: #"//[^\n]*|/\*[\s\S]*?\*/"#, options: [], style: .comment)
                ]
            case .python:
                return [
                    HighlightRule(pattern: #"\b(def|class|import|from|as|return|if|elif|else|for|in|while|try|except|finally|with|yield|lambda|True|False|None|and|or|not|async|await)\b"#, options: [], style: .keyword),
                    HighlightRule(pattern: #"\b\d+(?:\.\d+)?\b"#, options: [], style: .number),
                    HighlightRule(pattern: #"\"(?:\\.|[^\"])*\"|'(?:\\.|[^'])*'"#, options: [], style: .string),
                    HighlightRule(pattern: #"#[^\n]*"#, options: [], style: .comment)
                ]
            case .xml:
                return [
                    HighlightRule(pattern: #"</?[a-zA-Z0-9_:-]+"#, options: [], style: .tag),
                    HighlightRule(pattern: #"\b[a-zA-Z0-9_:-]+(?==)"#, options: [], style: .attribute),
                    HighlightRule(pattern: #"\"[^\"]*\"|'[^']*'"#, options: [], style: .string),
                    HighlightRule(pattern: #"<!--[\s\S]*?-->"#, options: [], style: .comment)
                ]
            case .shell:
                return [
                    HighlightRule(pattern: #"\b(if|then|else|fi|for|do|done|while|case|esac|export|local|echo|exit|return|set)\b"#, options: [], style: .keyword),
                    HighlightRule(pattern: #"\$\{?[a-zA-Z0-9_]+\}?"#, options: [], style: .variable),
                    HighlightRule(pattern: #"\"(?:\\.|[^\"])*\"|'[^']*'"#, options: [], style: .string),
                    HighlightRule(pattern: #"#[^\n]*"#, options: [], style: .comment)
                ]
            case .sql:
                return [
                    HighlightRule(pattern: #"\b(SELECT|FROM|WHERE|INSERT|INTO|VALUES|UPDATE|SET|DELETE|CREATE|TABLE|ALTER|DROP|JOIN|LEFT|INNER|ON|GROUP|BY|ORDER|LIMIT|AS|AND|OR|NOT|NULL|PRIMARY|KEY)\b"#, options: [.caseInsensitive], style: .keyword),
                    HighlightRule(pattern: #"\b\d+(?:\.\d+)?\b"#, options: [], style: .number),
                    HighlightRule(pattern: #"'(?:''|[^'])*'"#, options: [], style: .string),
                    HighlightRule(pattern: #"--[^\n]*"#, options: [], style: .comment)
                ]
            }
        case .plainText:
            return []
        }
    }
}
