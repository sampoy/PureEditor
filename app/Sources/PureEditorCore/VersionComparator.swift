import Foundation

public struct UpdateManifest: Codable, Sendable, Equatable {
    public let version: String
    public let build: Int
    public let releasedAt: String
    public let minMacOS: String
    public let downloadUrl: String
    public let releaseNotes: [String]

    public init(
        version: String,
        build: Int,
        releasedAt: String,
        minMacOS: String,
        downloadUrl: String,
        releaseNotes: [String]
    ) {
        self.version = version
        self.build = build
        self.releasedAt = releasedAt
        self.minMacOS = minMacOS
        self.downloadUrl = downloadUrl
        self.releaseNotes = releaseNotes
    }
}

public enum VersionComparator {
    /// Numeric segment comparison: e.g. "1.10" > "1.9", "1.0.1" > "1.0", "2.0" > "1.10"
    public static func compare(_ lhs: String, _ rhs: String) -> ComparisonResult {
        let leftParts = parseSegments(lhs)
        let rightParts = parseSegments(rhs)
        let count = max(leftParts.count, rightParts.count)

        for i in 0..<count {
            let l = i < leftParts.count ? leftParts[i] : 0
            let r = i < rightParts.count ? rightParts[i] : 0
            if l < r { return .orderedAscending }
            if l > r { return .orderedDescending }
        }
        return .orderedSame
    }

    public static func isNewer(_ candidate: String, than current: String) -> Bool {
        compare(candidate, current) == .orderedDescending
    }

    private static func parseSegments(_ version: String) -> [Int] {
        let cleaned = version
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
        return cleaned
            .split(separator: ".")
            .map { segment in
                let digits = segment.prefix { $0.isNumber }
                return Int(digits) ?? 0
            }
    }
}
