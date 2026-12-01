import Foundation

public struct TOCItem: Identifiable, Sendable, Equatable {
    public let id: String
    public let level: Int
    public let title: String
    public let line: Int

    public init(id: String, level: Int, title: String, line: Int) {
        self.id = id
        self.level = level
        self.title = title
        self.line = line
    }
}

public enum TOCExtractor {
    public static func extract(from markdown: String) -> [TOCItem] {
        let lines = markdown.components(separatedBy: .newlines)
        var items: [TOCItem] = []
        var inFencedCode = false
        var fenceChar: Character = "`"
        var fenceCount = 0
        var headingIndex = 0

        for (zeroBasedLine, rawLine) in lines.enumerated() {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)

            if let fence = parseFence(trimmed) {
                if !inFencedCode {
                    inFencedCode = true
                    fenceChar = fence.char
                    fenceCount = fence.count
                } else if fence.char == fenceChar && fence.count >= fenceCount && fence.info.isEmpty {
                    inFencedCode = false
                }
                continue
            }

            if inFencedCode { continue }

            if let heading = parseATXHeading(trimmed) {
                headingIndex += 1
                let cleanTitle = stripInlineMarkdown(heading.text)
                items.append(
                    TOCItem(
                        id: "heading-\(headingIndex)",
                        level: heading.level,
                        title: cleanTitle.isEmpty ? heading.text : cleanTitle,
                        line: zeroBasedLine + 1
                    )
                )
            }
        }
        return items
    }

    static func parseFence(_ trimmed: String) -> (char: Character, count: Int, info: String)? {
        guard let first = trimmed.first, first == "`" || first == "~" else { return nil }
        var count = 0
        for ch in trimmed {
            if ch == first { count += 1 } else { break }
        }
        guard count >= 3 else { return nil }
        let info = String(trimmed.dropFirst(count)).trimmingCharacters(in: .whitespaces)
        if first == "`" && info.contains("`") { return nil }
        return (first, count, info)
    }

    static func parseATXHeading(_ trimmed: String) -> (level: Int, text: String)? {
        guard trimmed.hasPrefix("#") else { return nil }
        var level = 0
        for ch in trimmed {
            if ch == "#" { level += 1 } else { break }
        }
        guard level >= 1 && level <= 6 else { return nil }
        let rest = trimmed.dropFirst(level)
        guard rest.isEmpty || rest.first == " " || rest.first == "\t" else { return nil }
        var text = rest.trimmingCharacters(in: .whitespaces)
        // Strip optional closing ### sequence
        while text.hasSuffix("#") {
            let withoutHash = text.dropLast()
            if withoutHash.isEmpty || withoutHash.hasSuffix(" ") || withoutHash.hasSuffix("#") {
                text = String(withoutHash)
            } else {
                break
            }
        }
        text = text.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        return (level, text)
    }

    private static func stripInlineMarkdown(_ input: String) -> String {
        var result = input
        // Links [label](url) -> label
        if let linkRegex = try? NSRegularExpression(pattern: #"!?\[([^\]]+)\]\([^\)]+\)"#) {
            let range = NSRange(result.startIndex..., in: result)
            result = linkRegex.stringByReplacingMatches(in: result, range: range, withTemplate: "$1")
        }
        for token in ["**", "__", "~~", "`", "*", "_"] {
            result = result.replacingOccurrences(of: token, with: "")
        }
        return result.trimmingCharacters(in: .whitespaces)
    }
}
