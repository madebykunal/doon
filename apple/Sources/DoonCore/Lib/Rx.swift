import Foundation

/// A regex match with Java-like accessors; ranges are UTF-16 offsets, like Kotlin string indices.
struct RxMatch {
    let range: NSRange
    let value: String
    /// Group texts, with "" for groups that didn't take part (like Kotlin's `groupValues`).
    let groups: [String]

    subscript(_ i: Int) -> String { i < groups.count ? groups[i] : "" }
}

struct Rx: @unchecked Sendable {
    let re: NSRegularExpression

    init(_ pattern: String, ignoreCase: Bool = true) {
        re = try! NSRegularExpression(pattern: pattern, options: ignoreCase ? [.caseInsensitive] : [])
    }

    func all(_ text: String) -> [RxMatch] {
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { match(ns, $0) }
    }

    func first(_ text: String) -> RxMatch? {
        let ns = text as NSString
        return re.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)).map { match(ns, $0) }
    }

    func replace(_ text: String, with template: String = "") -> String {
        re.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length), withTemplate: template)
    }

    func matches(_ text: String) -> Bool { first(text) != nil }

    private func match(_ ns: NSString, _ r: NSTextCheckingResult) -> RxMatch {
        let groups = (0..<r.numberOfRanges).map { i -> String in
            let g = r.range(at: i)
            return g.location == NSNotFound ? "" : ns.substring(with: g)
        }
        return RxMatch(range: r.range, value: groups[0], groups: groups)
    }
}

extension String {
    var utf16Count: Int { (self as NSString).length }

    func utf16Slice(_ from: Int, _ to: Int) -> String { (self as NSString).substring(with: NSRange(location: from, length: to - from)) }

    public func trimmed() -> String { trimmingCharacters(in: .whitespacesAndNewlines) }

    public func trimming(_ chars: String) -> String { trimmingCharacters(in: CharacterSet(charactersIn: chars)) }

    public func capitalizedFirst() -> String { prefix(1).uppercased() + dropFirst() }
}
