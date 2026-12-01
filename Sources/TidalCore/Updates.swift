import Foundation

/// A dotted version like `1.2.3`, tolerant of a leading `v` and pre-release/build suffixes.
/// Missing components count as zero, so `1.0` == `1.0.0`.
public struct SemanticVersion: Comparable, Sendable, CustomStringConvertible {
    public let components: [Int]

    public init?(_ string: String) {
        var s = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("v") || s.hasPrefix("V") { s.removeFirst() }
        if let cut = s.firstIndex(where: { $0 == "-" || $0 == "+" }) { s = String(s[..<cut]) }
        let parts = s.split(separator: ".", omittingEmptySubsequences: false)
        guard !parts.isEmpty else { return nil }
        var numbers: [Int] = []
        for part in parts {
            guard !part.isEmpty, part.allSatisfy(\.isASCIIDigit), let n = Int(part) else { return nil }
            numbers.append(n)
        }
        components = numbers
    }

    public var description: String { components.map(String.init).joined(separator: ".") }

    private static func padded(_ a: SemanticVersion, _ b: SemanticVersion) -> ([Int], [Int]) {
        let n = max(a.components.count, b.components.count)
        return (a.components + Array(repeating: 0, count: n - a.components.count),
                b.components + Array(repeating: 0, count: n - b.components.count))
    }

    public static func == (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        let (a, b) = padded(lhs, rhs)
        return a == b
    }

    public static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        let (a, b) = padded(lhs, rhs)
        return a.lexicographicallyPrecedes(b)
    }
}

/// The parts of GitHub's "latest release" API response that the updater needs.
public struct GitHubRelease: Decodable, Equatable, Sendable {
    public struct Asset: Decodable, Equatable, Sendable {
        public let name: String
        public let browserDownloadURL: URL
        public let size: Int

        enum CodingKeys: String, CodingKey {
            case name
            case browserDownloadURL = "browser_download_url"
            case size
        }
    }

    public let tagName: String
    public let name: String?
    public let body: String?
    public let htmlURL: URL
    public let draft: Bool
    public let prerelease: Bool
    public let assets: [Asset]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case htmlURL = "html_url"
        case draft
        case prerelease
        case assets
    }

    public var version: SemanticVersion? { SemanticVersion(tagName) }

    public func asset(named name: String) -> Asset? {
        assets.first { $0.name == name }
    }

    public static func decode(_ data: Data) throws -> GitHubRelease {
        try JSONDecoder().decode(GitHubRelease.self, from: data)
    }

    /// Whether this release should be offered to someone running `current`.
    public func isNewer(than current: SemanticVersion) -> Bool {
        guard !draft, !prerelease, let version else { return false }
        return version > current
    }
}

/// Parses the `shasum -a 256` output published next to each release zip.
public enum Checksum {
    public static func parseSHA256(_ text: String) -> String? {
        guard let first = text.split(whereSeparator: \.isWhitespace).first else { return nil }
        let hex = first.lowercased()
        guard hex.count == 64, hex.allSatisfy({ $0.isHexDigit }) else { return nil }
        return hex
    }
}
