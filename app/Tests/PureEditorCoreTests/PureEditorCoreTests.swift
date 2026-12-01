import Foundation
import Testing
@testable import PureEditorCore

struct FileKindTests {
    @Test(arguments: [
        ("md", FileKind.markdown, ViewMode.split),
        ("markdown", FileKind.markdown, ViewMode.split),
        ("html", FileKind.html, ViewMode.split),
        ("php", FileKind.code(.php), ViewMode.sourceOnly),
        ("css", FileKind.code(.css), ViewMode.sourceOnly),
        ("txt", FileKind.plainText, ViewMode.sourceOnly)
    ])
    func `detects file kind and default view mode`(ext: String, expectedKind: FileKind, expectedMode: ViewMode) {
        let detected = FileKind.detect(fileExtension: ext)
        #expect(detected == expectedKind)
        #expect(detected.defaultViewMode == expectedMode)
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
