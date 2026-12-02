import Foundation
import Testing
@testable import PureEditorCore

struct FileKindTests {
    @Test(arguments: [
        ("md", FileKind.markdown, ViewMode.split, true),
        ("markdown", FileKind.markdown, ViewMode.split, true),
        ("html", FileKind.html, ViewMode.sourceOnly, true),
        ("crt", FileKind.certificate(.crt), ViewMode.sourceOnly, false),
        ("pem", FileKind.certificate(.pem), ViewMode.sourceOnly, false),
        ("cer", FileKind.certificate(.cer), ViewMode.sourceOnly, false),
        ("key", FileKind.certificate(.key), ViewMode.sourceOnly, false),
        ("csr", FileKind.certificate(.csr), ViewMode.sourceOnly, false),
        ("pub", FileKind.certificate(.pub), ViewMode.sourceOnly, false),
        ("php", FileKind.code(.php), ViewMode.sourceOnly, false),
        ("css", FileKind.code(.css), ViewMode.sourceOnly, false),
        ("txt", FileKind.plainText, ViewMode.sourceOnly, false)
    ])
    func `detects file kind, default view mode, and preview capability`(
        ext: String,
        expectedKind: FileKind,
        expectedMode: ViewMode,
        expectedPreview: Bool
    ) {
        let detected = FileKind.detect(fileExtension: ext)
        #expect(detected == expectedKind)
        #expect(detected.defaultViewMode == expectedMode)
        #expect(detected.supportsPreview == expectedPreview)
        #expect(FileKind.supportedExtensions.contains(ext))
    }

    @Test func `provides PEM syntax highlight rules for certificate files`() {
        let rules = SyntaxHighlighter.rulesFor(fileKind: .certificate(.pem))
        #expect(rules.count >= 4)
        #expect(rules.contains { $0.pattern.contains("-----BEGIN") })
        #expect(rules.contains { $0.pattern.contains("-----END") })
    }
}

struct CertificateHelperTests {
    @Test func `decodes standard PEM text without triggering DER protection`() {
        let pem = """
        -----BEGIN CERTIFICATE-----
        MIIB
        -----END CERTIFICATE-----
        """
        let data = Data(pem.utf8)
        #expect(CertificateHelper.isLikelyDERBinary(data) == false)
        #expect(CertificateHelper.decodeCertificateData(data) == .pemText(pem))
    }

    @Test func `detects non-certificate binary DER data as unsupported binary`() {
        let fakeDER = Data([0x30, 0x82, 0x01, 0x0A, 0x02, 0x82, 0x01, 0x01, 0x00, 0xFF, 0xFE])
        #expect(CertificateHelper.isLikelyDERBinary(fakeDER) == true)
        #expect(CertificateHelper.decodeCertificateData(fakeDER) == .unsupportedBinary)
    }
}

struct TOCExtractorTests {
    @Test func `extracts ATX headings and ignores fenced code blocks`() {
        let md = """
        # Title One
        Some intro text.

        ```bash
        # Not a heading inside code
        ```

        ## Section **Bold**
        ### [Linked Heading](https://example.com)
        """

        let items = TOCExtractor.extract(from: md)
        #expect(items.count == 3)
        #expect(items[0] == TOCItem(id: "heading-1", level: 1, title: "Title One", line: 1))
        #expect(items[1] == TOCItem(id: "heading-2", level: 2, title: "Section Bold", line: 8))
        #expect(items[2] == TOCItem(id: "heading-3", level: 3, title: "Linked Heading", line: 9))
    }
}

struct MarkdownParserTests {
    @Test func `renders headings, tables, task lists, and code blocks with data-line`() {
        let md = """
        # PureEditor

        - [x] Done task
        - [ ] Open task

        | Name | Role |
        | :--- | ---: |
        | PureEditor | Editor |

        ```swift
        let version = "1.0"
        ```
        """

        let html = MarkdownParser.renderHTMLBody(from: md)
        #expect(html.contains("<h1 id=\"heading-1\" data-line=\"1\">PureEditor</h1>"))
        #expect(html.contains("type=\"checkbox\" disabled checked"))
        #expect(html.contains("<table>"))
        #expect(html.contains("text-align:right"))
        #expect(html.contains("hl-keyword"))
        #expect(html.contains("hl-string"))
    }

    @Test func `builds theme preview HTML for all three themes`() {
        for theme in AppTheme.allCases {
            let doc = theme.previewDocumentHTML(bodyHTML: "<p>Hello</p>", title: "Test")
            #expect(doc.contains("window.updateContent"))
            #expect(doc.contains("<article id=\"content\"><p>Hello</p></article>"))
        }
    }
}

struct VersionComparatorTests {
    @Test(arguments: [
        ("1.1", "1.0", true),
        ("1.10", "1.9", true),
        ("2.0", "1.10", true),
        ("1.0.1", "1.0", true),
        ("1.0", "1.0", false),
        ("1.9", "1.10", false),
        ("v1.2", "1.1", true)
    ])
    func `compares semantic version segments numerically`(candidate: String, current: String, expectedNewer: Bool) {
        #expect(VersionComparator.isNewer(candidate, than: current) == expectedNewer)
    }
}
