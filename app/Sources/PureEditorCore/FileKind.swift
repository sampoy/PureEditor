import Foundation

public enum ViewMode: String, CaseIterable, Sendable, Identifiable {
    case sourceOnly
    case split
    case previewOnly

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .sourceOnly: "源码"
        case .split: "分栏"
        case .previewOnly: "预览"
        }
    }

    public var symbolName: String {
        switch self {
        case .sourceOnly: "doc.plaintext"
        case .split: "rectangle.split.2x1"
        case .previewOnly: "eye"
        }
    }
}

public enum CodeLanguage: String, Sendable, Equatable {
    case css
    case php
    case javascript
    case typescript
    case json
    case xml
    case shell
    case swift
    case python
    case sql

    public var badge: String {
        switch self {
        case .css: "CSS"
        case .php: "PHP"
        case .javascript: "JS"
        case .typescript: "TS"
        case .json: "JSON"
        case .xml: "XML"
        case .shell: "SH"
        case .swift: "SWIFT"
        case .python: "PY"
        case .sql: "SQL"
        }
    }
}

public enum CertificateFormat: String, Sendable, Equatable {
    case crt
    case pem
    case cer
    case key
    case csr
    case pub

    public var badge: String {
        rawValue.uppercased()
    }

    public var displayName: String {
        switch self {
        case .crt: "Certificate (CRT)"
        case .pem: "PEM Certificate"
        case .cer: "Certificate (CER)"
        case .key: "Private Key"
        case .csr: "Certificate Request (CSR)"
        case .pub: "Public Key"
        }
    }
}

public enum FileKind: Sendable, Equatable {
    case markdown
    case html
    case certificate(CertificateFormat)
    case code(CodeLanguage)
    case plainText

    public static let supportedExtensions: Set<String> = [
        "md", "markdown", "mdown", "mkd", "mkdn",
        "html", "htm",
        "crt", "pem", "cer", "key", "csr", "pub",
        "css", "scss",
        "php", "phtml",
        "js", "mjs", "cjs", "jsx",
        "ts", "tsx",
        "json", "xml", "svg",
        "sh", "zsh", "bash",
        "swift", "py", "sql",
        "txt", "log", "yaml", "yml", "ini", "conf"
    ]

    public static func detect(from url: URL?) -> FileKind {
        guard let ext = url?.pathExtension.lowercased(), !ext.isEmpty else {
            return .markdown
        }
        return detect(fileExtension: ext)
    }

    public static func detect(fileExtension ext: String) -> FileKind {
        switch ext.lowercased() {
        case "md", "markdown", "mdown", "mkd", "mkdn":
            .markdown
        case "html", "htm":
            .html
        case "crt":
            .certificate(.crt)
        case "pem":
            .certificate(.pem)
        case "cer":
            .certificate(.cer)
        case "key":
            .certificate(.key)
        case "csr":
            .certificate(.csr)
        case "pub":
            .certificate(.pub)
        case "css", "scss":
            .code(.css)
        case "php", "phtml":
            .code(.php)
        case "js", "mjs", "cjs", "jsx":
            .code(.javascript)
        case "ts", "tsx":
            .code(.typescript)
        case "json":
            .code(.json)
        case "xml", "svg":
            .code(.xml)
        case "sh", "zsh", "bash":
            .code(.shell)
        case "swift":
            .code(.swift)
        case "py":
            .code(.python)
        case "sql":
            .code(.sql)
        default:
            .plainText
        }
    }

    public var isCertificate: Bool {
        if case .certificate = self {
            return true
        }
        return false
    }

    public var defaultViewMode: ViewMode {
        switch self {
        case .markdown:
            .split
        case .html, .certificate, .code, .plainText:
            .sourceOnly
        }
    }

    public var supportsPreview: Bool {
        switch self {
        case .markdown, .html: true
        case .certificate, .code, .plainText: false
        }
    }

    public var supportsOutline: Bool {
        self == .markdown
    }

    public var badge: String {
        switch self {
        case .markdown: "MD"
        case .html: "HTML"
        case .certificate(let format): format.badge
        case .code(let lang): lang.badge
        case .plainText: "TXT"
        }
    }

    public var displayName: String {
        switch self {
        case .markdown: "Markdown"
        case .html: "HTML"
        case .certificate(let format): format.displayName
        case .code(let lang): lang.badge
        case .plainText: "Plain Text"
        }
    }
}
