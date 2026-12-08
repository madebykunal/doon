import Foundation

public indirect enum InlineNode: Equatable, Sendable {
    public enum Style: Sendable { case bold, italic, strike }

    case text(String)
    case styled(Style, [InlineNode])
    case code(String)
    case link(label: String, url: String)
}

/// Inline markdown for to-do text. Links open only `http` and `https`.
public enum Markdown {
    private static let urlPattern = Rx("https?://[^\\s<>()]+[^\\s<>().,;:!?'\"]", ignoreCase: false)
    private static let safeUrl = Rx("^https?://")

    public static func isSafeUrl(_ url: String) -> Bool { safeUrl.matches(url) }

    public static func parseInline(_ source: String) -> [InlineNode] {
        let s = Array(source.utf16)
        func str(_ a: Int, _ b: Int) -> String { String(utf16CodeUnits: Array(s[a..<b]), count: b - a) }
        func starts(_ marker: [UInt16], at i: Int) -> Bool { i + marker.count <= s.count && Array(s[i..<(i + marker.count)]) == marker }
        func indexOf(_ marker: [UInt16], from: Int) -> Int {
            var j = max(0, from)
            while j + marker.count <= s.count {
                if Array(s[j..<(j + marker.count)]) == marker { return j }
                j += 1
            }
            return -1
        }

        var nodes: [InlineNode] = []
        var buffer: [UInt16] = []
        var i = 0

        func flush() {
            if !buffer.isEmpty { nodes.append(.text(String(utf16CodeUnits: buffer, count: buffer.count))) }
            buffer.removeAll()
        }

        func wrapped(_ marker: String, _ style: InlineNode.Style) -> Bool {
            let m = Array(marker.utf16)
            if !starts(m, at: i) { return false }
            let end = indexOf(m, from: i + m.count)
            if end <= i + m.count { return false }
            flush()
            nodes.append(.styled(style, parseInline(str(i + m.count, end))))
            i = end + m.count
            return true
        }

        let star = UInt16(UInt8(ascii: "*")), tilde = UInt16(UInt8(ascii: "~")), tick = UInt16(UInt8(ascii: "`"))
        let open = UInt16(UInt8(ascii: "[")), h = UInt16(UInt8(ascii: "h"))
        while i < s.count {
            let c = s[i]
            if c == star && (wrapped("**", .bold) || wrapped("*", .italic)) { continue }
            if c == tilde && wrapped("~~", .strike) { continue }

            if c == tick {
                let end = indexOf([tick], from: i + 1)
                if end > i + 1 {
                    flush()
                    nodes.append(.code(str(i + 1, end)))
                    i = end + 1
                    continue
                }
            }

            if c == open {
                let close = indexOf(Array("](".utf16), from: i + 1)
                let end = close == -1 ? -1 : indexOf(Array(")".utf16), from: close + 2)
                if close > i + 1 && end != -1 {
                    let url = str(close + 2, end).trimmed()
                    if isSafeUrl(url) {
                        flush()
                        nodes.append(.link(label: str(i + 1, close), url: url))
                        i = end + 1
                        continue
                    }
                }
            }

            if c == h && (i == 0 || UnicodeScalar(s[i - 1]).map { CharacterSet.whitespacesAndNewlines.contains($0) } == true) {
                let rest = str(i, s.count)
                if let m = urlPattern.first(rest), m.range.location == 0 {
                    flush()
                    nodes.append(.link(label: m.value, url: m.value))
                    i += m.range.length
                    continue
                }
            }

            buffer.append(c)
            i += 1
        }
        flush()
        return nodes
    }

    public static func plainText(_ source: String) -> String {
        func walk(_ nodes: [InlineNode]) -> String {
            nodes.map {
                switch $0 {
                case .text(let t), .code(let t): t
                case .link(let label, _): label
                case .styled(_, let children): walk(children)
                }
            }.joined()
        }
        return walk(parseInline(source))
    }
}
