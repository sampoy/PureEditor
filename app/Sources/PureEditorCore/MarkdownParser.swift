import Foundation

public enum MarkdownParser {
    public static func renderHTMLBody(from markdown: String) -> String {
        let normalized = markdown
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.components(separatedBy: "\n")
        var output: [String] = []
        var i = 0
        var headingIndex = 0

        while i < lines.count {
            let rawLine = lines[i]
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            let lineNum = i + 1

            if trimmed.isEmpty {
                i += 1
                continue
            }

            // 1. Fenced code block
            if let fence = TOCExtractor.parseFence(trimmed) {
                let lang = fence.info.split(separator: " ").first.map(String.init) ?? ""
                var codeLines: [String] = []
                i += 1
                while i < lines.count {
                    let closeTrimmed = lines[i].trimmingCharacters(in: .whitespaces)
                    if let closing = TOCExtractor.parseFence(closeTrimmed),
                       closing.char == fence.char,
                       closing.count >= fence.count,
                       closing.info.isEmpty {
                        i += 1
                        break
                    }
                    codeLines.append(lines[i])
                    i += 1
                }
                let codeRaw = codeLines.joined(separator: "\n")
                let highlighted = highlightCodeHTML(codeRaw, language: lang)
                let langBadge = lang.isEmpty ? "" : "<span class=\"code-lang\">\(escapeHTML(lang))</span>"
                let copyBtn = "<button type=\"button\" class=\"code-copy-btn\" aria-label=\"复制代码\">复制</button>"
                output.append("<div class=\"code-block\" data-line=\"\(lineNum)\"><div class=\"code-actions\">\(langBadge)\(copyBtn)</div><pre><code class=\"language-\(escapeHTML(lang.lowercased()))\">\(highlighted)</code></pre></div>")
                continue
            }

            // 2. ATX Heading
            if let heading = TOCExtractor.parseATXHeading(trimmed) {
                headingIndex += 1
                let inner = parseInline(heading.text)
                output.append("<h\(heading.level) id=\"heading-\(headingIndex)\" data-line=\"\(lineNum)\">\(inner)</h\(heading.level)>")
                i += 1
                continue
            }

            // 3. Horizontal rule
            if isHorizontalRule(trimmed) {
                output.append("<hr data-line=\"\(lineNum)\" />")
                i += 1
                continue
            }

            // 4. Blockquote
            if trimmed.hasPrefix(">") {
                var quoteLines: [String] = []
                let startLine = lineNum
                while i < lines.count {
                    let t = lines[i].trimmingCharacters(in: .whitespaces)
                    if t.hasPrefix(">") {
                        var stripped = String(t.dropFirst())
                        if stripped.hasPrefix(" ") { stripped.removeFirst() }
                        quoteLines.append(stripped)
                        i += 1
                    } else if t.isEmpty {
                        break
                    } else {
                        quoteLines.append(lines[i])
                        i += 1
                    }
                }
                let innerHTML = renderHTMLBody(from: quoteLines.joined(separator: "\n"))
                output.append("<blockquote data-line=\"\(startLine)\">\(innerHTML)</blockquote>")
                continue
            }

            // 5. GFM Table
            if i + 1 < lines.count,
               rawLine.contains("|"),
               let alignments = parseTableSeparator(lines[i + 1]) {
                let startLine = lineNum
                let headerCells = splitTableRow(rawLine)
                i += 2
                var bodyRows: [[String]] = []
                while i < lines.count {
                    let rowTrimmed = lines[i].trimmingCharacters(in: .whitespaces)
                    if rowTrimmed.isEmpty || !rowTrimmed.contains("|") { break }
                    bodyRows.append(splitTableRow(lines[i]))
                    i += 1
                }
                output.append(renderTable(headers: headerCells, alignments: alignments, rows: bodyRows, line: startLine))
                continue
            }

            // 6. Unordered or Ordered List (supports nested indentation)
            if let listStart = parseListItemWithIndent(rawLine) {
                let (listHTML, nextIndex) = renderListBlock(
                    lines: lines,
                    startIndex: i,
                    baseIndent: listStart.indent,
                    isOrdered: listStart.ordered
                )
                output.append(listHTML)
                i = nextIndex
                continue
            }

            // 7. Raw HTML block passthrough (simple block tag lines)
            if trimmed.hasPrefix("<") && trimmed.hasSuffix(">") && isBlockHTMLTag(trimmed) {
                output.append(rawLine)
                i += 1
                continue
            }

            // 8. Paragraph (also checks Setext heading === / ---)
            var paraLines: [String] = []
            let startLine = lineNum
            while i < lines.count {
                let current = lines[i]
                let currentTrimmed = current.trimmingCharacters(in: .whitespaces)
                if currentTrimmed.isEmpty { break }

                // Check Setext heading underline on second line
                if paraLines.count == 1 && isSetextUnderline(currentTrimmed) {
                    let level = currentTrimmed.hasPrefix("=") ? 1 : 2
                    headingIndex += 1
                    let inner = parseInline(paraLines[0].trimmingCharacters(in: .whitespaces))
                    output.append("<h\(level) id=\"heading-\(headingIndex)\" data-line=\"\(startLine)\">\(inner)</h\(level)>")
                    paraLines.removeAll()
                    i += 1
                    break
                }

                if !paraLines.isEmpty && (
                    TOCExtractor.parseATXHeading(currentTrimmed) != nil ||
                    TOCExtractor.parseFence(currentTrimmed) != nil ||
                    currentTrimmed.hasPrefix(">") ||
                    isHorizontalRule(currentTrimmed) ||
                    parseListItem(current) != nil
                ) {
                    break
                }

                paraLines.append(current)
                i += 1
            }

            if !paraLines.isEmpty {
                let renderedLines = paraLines.map { line -> String in
                    if line.hasSuffix("  ") {
                        return parseInline(String(line.dropLast(2))) + "<br />"
                    }
                    return parseInline(line)
                }
                output.append("<p data-line=\"\(startLine)\">\(renderedLines.joined(separator: "\n"))</p>")
            }
        }

        return output.joined(separator: "\n")
    }

    // MARK: - Inline Parser

    public static func parseInline(_ input: String) -> String {
        var text = escapeHTML(input)

        // 1. Protect inline code spans first with placeholders
        var codePlaceholders: [String] = []
        text = replacingRegex(text, pattern: #"`([^`]+)`"#) { match in
            let code = match[1]
            let idx = codePlaceholders.count
            codePlaceholders.append("<code>\(code)</code>")
            return "\u{0000}CODE\(idx)\u{0000}"
        }

        // 2. Images ![alt](url)
        text = replacingRegex(text, pattern: #"!\[([^\]]*)\]\(([^\)\n]+)\)"#) { match in
            let alt = match[1]
            let parsed = parseLinkTarget(match[2])
            let titleAttr = parsed.title.map { " title=\"\($0)\"" } ?? ""
            return "<img src=\"\(parsed.href)\" alt=\"\(alt)\"\(titleAttr) />"
        }

        // 3. Links [label](url)
        text = replacingRegex(text, pattern: #"\[([^\]]+)\]\(([^\)\n]+)\)"#) { match in
            let label = match[1]
            let parsed = parseLinkTarget(match[2])
            let titleAttr = parsed.title.map { " title=\"\($0)\"" } ?? ""
            return "<a href=\"\(parsed.href)\"\(titleAttr)>\(label)</a>"
        }

        // 4. Autolinks https://...
        text = replacingRegex(text, pattern: #"(?<![\"'=])(https?://[^\s<>]+)"#) { match in
            let url = match[1]
            return "<a href=\"\(url)\">\(url)</a>"
        }

        // 5. Bold + Italic ***text***
        text = replacingRegex(text, pattern: #"\*\*\*([^\*]+)\*\*\*"#) { "<strong><em>\($0[1])</em></strong>" }

        // 6. Bold **text** or __text__
        text = replacingRegex(text, pattern: #"\*\*([^\*]+)\*\*"#) { "<strong>\($0[1])</strong>" }
        text = replacingRegex(text, pattern: #"__([^_]+)__"#) { "<strong>\($0[1])</strong>" }

        // 7. Strikethrough ~~text~~
        text = replacingRegex(text, pattern: #"~~([^~]+)~~"#) { "<del>\($0[1])</del>" }

        // 8. Italic *text* or _text_
        text = replacingRegex(text, pattern: #"(?<!\*)\*([^\*\n]+)\*(?!\*)"#) { "<em>\($0[1])</em>" }
        text = replacingRegex(text, pattern: #"(?<![a-zA-Z0-9_])_([^_\n]+)_(?![a-zA-Z0-9_])"#) { "<em>\($0[1])</em>" }

        // 9. Restore inline code placeholders
        for (idx, html) in codePlaceholders.enumerated() {
            text = text.replacingOccurrences(of: "\u{0000}CODE\(idx)\u{0000}", with: html)
        }

        return text
    }

    // MARK: - Block Helpers

    private static func parseLinkTarget(_ raw: String) -> (href: String, title: String?) {
        var remaining = raw.trimmingCharacters(in: .whitespaces)
        var title: String?

        if remaining.hasSuffix("&quot;"),
           let range = remaining.range(of: #"\s+&quot;([^&]*)&quot;$"#, options: .regularExpression) {
            let matched = String(remaining[range]).trimmingCharacters(in: .whitespaces)
            if matched.hasPrefix("&quot;"), matched.hasSuffix("&quot;"), matched.count >= 12 {
                let inner = String(matched.dropFirst(6).dropLast(6))
                if !inner.isEmpty {
                    title = inner
                }
            }
            remaining = String(remaining[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
        }

        if remaining.hasPrefix("&lt;"), remaining.hasSuffix("&gt;"), remaining.count >= 8 {
            remaining = String(remaining.dropFirst(4).dropLast(4)).trimmingCharacters(in: .whitespaces)
        }

        let encodedHref = remaining.replacingOccurrences(of: " ", with: "%20")
        return (encodedHref, title)
    }

    private static func isHorizontalRule(_ trimmed: String) -> Bool {
        let stripped = trimmed.replacingOccurrences(of: " ", with: "")
        guard stripped.count >= 3, let first = stripped.first, first == "-" || first == "*" || first == "_" else {
            return false
        }
        return stripped.allSatisfy { $0 == first }
    }

    private static func isSetextUnderline(_ trimmed: String) -> Bool {
        guard trimmed.count >= 2, let first = trimmed.first, first == "=" || first == "-" else {
            return false
        }
        return trimmed.allSatisfy { $0 == first }
    }

    private static func parseListItem(_ rawLine: String) -> (ordered: Bool, content: String)? {
        guard let parsed = parseListItemWithIndent(rawLine) else { return nil }
        return (parsed.ordered, parsed.content)
    }

    private static func leadingIndentWidth(_ rawLine: String) -> Int {
        var width = 0
        for ch in rawLine {
            if ch == " " {
                width += 1
            } else if ch == "\t" {
                width += 4
            } else {
                break
            }
        }
        return width
    }

    private static func parseListItemWithIndent(_ rawLine: String) -> (indent: Int, ordered: Bool, content: String)? {
        let indent = leadingIndentWidth(rawLine)
        let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") || trimmed.hasPrefix("+ ") {
            return (indent, false, String(trimmed.dropFirst(2)))
        }
        if let dotIndex = trimmed.firstIndex(of: "."), dotIndex != trimmed.startIndex {
            let prefix = trimmed[..<dotIndex]
            let afterDot = trimmed.index(after: dotIndex)
            if prefix.allSatisfy(\.isNumber), afterDot < trimmed.endIndex, trimmed[afterDot] == " " {
                let contentStart = trimmed.index(after: afterDot)
                return (indent, true, String(trimmed[contentStart...]))
            }
        }
        return nil
    }

    private static func renderListBlock(
        lines: [String],
        startIndex: Int,
        baseIndent: Int,
        isOrdered: Bool
    ) -> (html: String, nextIndex: Int) {
        let tag = isOrdered ? "ol" : "ul"
        let startLine = startIndex + 1
        var itemsHTML: [String] = []
        var hasTaskList = false
        var i = startIndex

        while i < lines.count {
            let currentLine = lines[i]
            if currentLine.trimmingCharacters(in: .whitespaces).isEmpty {
                var lookahead = i + 1
                while lookahead < lines.count && lines[lookahead].trimmingCharacters(in: .whitespaces).isEmpty {
                    lookahead += 1
                }
                if lookahead < lines.count,
                   let nextItem = parseListItemWithIndent(lines[lookahead]),
                   nextItem.indent == baseIndent,
                   nextItem.ordered == isOrdered {
                    i = lookahead
                    continue
                }
                break
            }

            guard let item = parseListItemWithIndent(currentLine),
                  item.indent == baseIndent,
                  item.ordered == isOrdered else {
                break
            }

            let itemLine = i + 1
            var contentLines = [item.content]
            var nestedBlocks: [String] = []
            i += 1

            while i < lines.count {
                let nextRaw = lines[i]
                let nextTrim = nextRaw.trimmingCharacters(in: .whitespaces)
                if nextTrim.isEmpty {
                    var lookahead = i + 1
                    while lookahead < lines.count && lines[lookahead].trimmingCharacters(in: .whitespaces).isEmpty {
                        lookahead += 1
                    }
                    if lookahead < lines.count,
                       let nestedItem = parseListItemWithIndent(lines[lookahead]),
                       nestedItem.indent > baseIndent {
                        i = lookahead
                        let (childHTML, afterChild) = renderListBlock(
                            lines: lines,
                            startIndex: i,
                            baseIndent: nestedItem.indent,
                            isOrdered: nestedItem.ordered
                        )
                        nestedBlocks.append(childHTML)
                        i = afterChild
                        continue
                    }
                    break
                }

                if let nextItem = parseListItemWithIndent(nextRaw) {
                    if nextItem.indent > baseIndent {
                        let (childHTML, afterChild) = renderListBlock(
                            lines: lines,
                            startIndex: i,
                            baseIndent: nextItem.indent,
                            isOrdered: nextItem.ordered
                        )
                        nestedBlocks.append(childHTML)
                        i = afterChild
                        continue
                    }
                    break
                }

                if leadingIndentWidth(nextRaw) > baseIndent {
                    contentLines.append(nextTrim)
                    i += 1
                } else {
                    break
                }
            }

            let joined = contentLines.joined(separator: " ")
            let nestedHTML = nestedBlocks.joined()
            if let task = parseTaskCheckbox(joined) {
                hasTaskList = true
                let checkedAttr = task.checked ? " checked" : ""
                let cls = task.checked ? " class=\"task-item task-done\"" : " class=\"task-item\""
                itemsHTML.append("<li\(cls) data-line=\"\(itemLine)\"><div class=\"task-row\"><input type=\"checkbox\" disabled\(checkedAttr) /> <span>\(parseInline(task.text))</span></div>\(nestedHTML)</li>")
            } else {
                itemsHTML.append("<li data-line=\"\(itemLine)\">\(parseInline(joined))\(nestedHTML)</li>")
            }
        }

        let listClass = hasTaskList ? " class=\"task-list\"" : ""
        return ("<\(tag)\(listClass) data-line=\"\(startLine)\">\(itemsHTML.joined())</\(tag)>", i)
    }

    public static func githubSlug(for headingText: String) -> String {
        let lowercased = headingText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var filtered = ""
        for scalar in lowercased.unicodeScalars {
            if CharacterSet.letters.contains(scalar)
                || CharacterSet.decimalDigits.contains(scalar)
                || scalar == " "
                || scalar == "-"
                || scalar == "_" {
                filtered.unicodeScalars.append(scalar)
            }
        }
        return filtered
            .components(separatedBy: .whitespaces)
            .filter { !$0.isEmpty }
            .joined(separator: "-")
    }

    private static func parseTaskCheckbox(_ text: String) -> (checked: Bool, text: String)? {
        if text.hasPrefix("[ ] ") {
            return (false, String(text.dropFirst(4)))
        }
        if text.hasPrefix("[x] ") || text.hasPrefix("[X] ") {
            return (true, String(text.dropFirst(4)))
        }
        return nil
    }

    private static func parseTableSeparator(_ line: String) -> [String]? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.contains("|") && trimmed.contains("-") else { return nil }
        let cells = splitTableRow(trimmed)
        guard !cells.isEmpty else { return nil }
        var alignments: [String] = []
        for cell in cells {
            let c = cell.trimmingCharacters(in: .whitespaces)
            guard !c.isEmpty else { return nil }
            let left = c.hasPrefix(":")
            let right = c.hasSuffix(":")
            let core = c.trimmingCharacters(in: CharacterSet(charactersIn: ":"))
            guard !core.isEmpty && core.allSatisfy({ $0 == "-" }) else { return nil }
            if left && right {
                alignments.append("center")
            } else if right {
                alignments.append("right")
            } else if left {
                alignments.append("left")
            } else {
                alignments.append("")
            }
        }
        return alignments
    }

    private static func splitTableRow(_ line: String) -> [String] {
        var s = line.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("|") { s.removeFirst() }
        if s.hasSuffix("|") { s.removeLast() }
        return s.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func renderTable(headers: [String], alignments: [String], rows: [[String]], line: Int) -> String {
        var html = "<div class=\"table-wrap\" data-line=\"\(line)\"><table><thead><tr>"
        for (idx, cell) in headers.enumerated() {
            let align = idx < alignments.count && !alignments[idx].isEmpty ? " style=\"text-align:\(alignments[idx])\"" : ""
            html += "<th\(align)>\(parseInline(cell))</th>"
        }
        html += "</tr></thead><tbody>"
        for row in rows {
            html += "<tr>"
            for idx in 0..<headers.count {
                let cell = idx < row.count ? row[idx] : ""
                let align = idx < alignments.count && !alignments[idx].isEmpty ? " style=\"text-align:\(alignments[idx])\"" : ""
                html += "<td\(align)>\(parseInline(cell))</td>"
            }
            html += "</tr>"
        }
        html += "</tbody></table></div>"
        return html
    }

    private static func isBlockHTMLTag(_ trimmed: String) -> Bool {
        let lower = trimmed.lowercased()
        let tags = ["<div", "</div", "<details", "</details", "<summary", "</summary", "<img ", "<br", "<hr", "<table", "</table", "<!--"]
        return tags.contains { lower.hasPrefix($0) }
    }

    // MARK: - Lightweight Offline Code Syntax Highlighter for Preview

    public static func highlightCodeHTML(_ code: String, language: String) -> String {
        let escaped = escapeHTML(code)
        let lang = language.lowercased()
        guard !lang.isEmpty else { return escaped }

        var result = escaped
        var tokens: [String] = []

        func stash(_ html: String) -> String {
            let idx = tokens.count
            tokens.append(html)
            return "\u{0000}TOK\(idx)\u{0000}"
        }

        // Comments first
        if ["swift", "js", "javascript", "ts", "typescript", "php", "css", "scss", "c", "cpp", "java", "go", "rust"].contains(lang) {
            result = replacingRegex(result, pattern: #"/\*[\s\S]*?\*/"#) { stash("<span class=\"hl-comment\">\($0[0])</span>") }
            result = replacingRegex(result, pattern: #"//[^\n]*"#) { stash("<span class=\"hl-comment\">\($0[0])</span>") }
        }
        if ["sh", "bash", "zsh", "python", "py", "yaml", "yml", "php"].contains(lang) {
            result = replacingRegex(result, pattern: #"(?m)#[^\n]*"#) { stash("<span class=\"hl-comment\">\($0[0])</span>") }
        }
        if ["html", "htm", "xml", "svg"].contains(lang) {
            result = replacingRegex(result, pattern: #"&lt;!--[\s\S]*?--&gt;"#) { stash("<span class=\"hl-comment\">\($0[0])</span>") }
        }

        // Strings
        result = replacingRegex(result, pattern: #"&quot;(?:\\.|[^&]|&(?!quot;))*?&quot;"#) {
            stash("<span class=\"hl-string\">\($0[0])</span>")
        }
        result = replacingRegex(result, pattern: #"&#39;(?:\\.|[^&]|&(?!#39;))*?&#39;"#) {
            stash("<span class=\"hl-string\">\($0[0])</span>")
        }

        // HTML/XML tags
        if ["html", "htm", "xml", "svg"].contains(lang) {
            result = replacingRegex(result, pattern: #"(&lt;/?)([a-zA-Z0-9_-]+)"#) {
                "\($0[1])<span class=\"hl-keyword\">\($0[2])</span>"
            }
        }

        // PHP variables
        if lang == "php" {
            result = replacingRegex(result, pattern: #"\$[a-zA-Z_][a-zA-Z0-9_]*"#) {
                stash("<span class=\"hl-var\">\($0[0])</span>")
            }
        }

        // Language keywords
        let keywords: [String] = switch lang {
        case "swift":
            ["import", "struct", "class", "enum", "protocol", "extension", "func", "let", "var", "if", "else", "guard", "return", "switch", "case", "default", "for", "in", "while", "try", "catch", "throw", "throws", "async", "await", "public", "private", "internal", "static", "final", "true", "false", "nil", "some", "any", "actor", "self"]
        case "php":
            ["function", "class", "interface", "trait", "extends", "implements", "public", "private", "protected", "static", "return", "if", "else", "elseif", "foreach", "as", "for", "while", "switch", "case", "default", "new", "use", "namespace", "echo", "require", "require_once", "include", "true", "false", "null", "try", "catch", "throw", "array", "match"]
        case "js", "javascript", "ts", "typescript":
            ["import", "export", "from", "const", "let", "var", "function", "return", "if", "else", "for", "of", "in", "while", "class", "extends", "new", "async", "await", "try", "catch", "throw", "true", "false", "null", "undefined", "interface", "type", "enum", "default"]
        case "python", "py":
            ["def", "class", "import", "from", "as", "return", "if", "elif", "else", "for", "in", "while", "try", "except", "finally", "with", "yield", "lambda", "True", "False", "None", "and", "or", "not", "async", "await"]
        case "css", "scss":
            ["display", "position", "flex", "grid", "color", "background", "border", "padding", "margin", "font-family", "font-size", "width", "height", "transition", "transform", "@media", "@import", "@keyframes"]
        case "sql":
            ["SELECT", "FROM", "WHERE", "INSERT", "INTO", "VALUES", "UPDATE", "SET", "DELETE", "CREATE", "TABLE", "ALTER", "DROP", "JOIN", "LEFT", "INNER", "ON", "GROUP", "BY", "ORDER", "LIMIT", "AS", "AND", "OR", "NOT", "NULL", "PRIMARY", "KEY"]
        case "sh", "bash", "zsh":
            ["if", "then", "else", "fi", "for", "do", "done", "while", "case", "esac", "export", "local", "echo", "exit", "return", "cd", "ls", "mkdir", "cp", "mv", "rm", "set"]
        default:
            []
        }

        if !keywords.isEmpty {
            let pattern = #"\b("# + keywords.map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|") + #")\b"#
            result = replacingRegex(result, pattern: pattern) {
                "<span class=\"hl-keyword\">\($0[1])</span>"
            }
        }

        // Numbers
        result = replacingRegex(result, pattern: #"\b\d+(?:\.\d+)?\b"#) {
            "<span class=\"hl-number\">\($0[0])</span>"
        }

        // Restore stashed tokens in reverse order
        for idx in stride(from: tokens.count - 1, through: 0, by: -1) {
            result = result.replacingOccurrences(of: "\u{0000}TOK\(idx)\u{0000}", with: tokens[idx])
        }
        return result
    }

    public static func escapeHTML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }

    private static func replacingRegex(
        _ input: String,
        pattern: String,
        transform: ([String]) -> String
    ) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return input }
        let ns = input as NSString
        let matches = regex.matches(in: input, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return input }

        var output = ""
        var cursor = 0
        for match in matches {
            if match.range.location > cursor {
                output += ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            }
            var groups: [String] = []
            for g in 0..<match.numberOfRanges {
                let r = match.range(at: g)
                groups.append(r.location != NSNotFound ? ns.substring(with: r) : "")
            }
            output += transform(groups)
            cursor = match.range.location + match.range.length
        }
        if cursor < ns.length {
            output += ns.substring(from: cursor)
        }
        return output
    }
}
