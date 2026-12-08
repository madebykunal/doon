import Foundation

public enum FractionalIndexError: Error { case invalid(String) }

/// Ordering keys compatible with the JS `fractional-indexing` package and the Kotlin app. Don't change its output.
public enum FractionalIndex {
    private static let digits = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz")
    private static let zero: Character = "0"
    private static let smallestInteger = "A" + String(repeating: "0", count: 26)

    private static func index(_ c: Character) -> Int { digits.firstIndex(of: c) ?? -1 }

    private static func midpoint(_ a: String, _ b: String?) throws -> String {
        if let b, a >= b { throw FractionalIndexError.invalid("order") }
        if a.last == zero || b?.last == zero { throw FractionalIndexError.invalid("trailing zero") }
        if let b {
            let aa = Array(a), bb = Array(b)
            var n = 0
            while n < bb.count && (n < aa.count ? aa[n] : zero) == bb[n] { n += 1 }
            if n > 0 {
                return String(bb[0..<n]) + (try midpoint(String(aa[min(n, aa.count)...]), String(bb[n...])))
            }
        }
        let digitA = a.isEmpty ? 0 : index(a.first!)
        let digitB = b.map { index($0.first!) } ?? digits.count
        if digitB - digitA > 1 {
            return String(digits[Int((0.5 * Double(digitA + digitB)).rounded(.toNearestOrAwayFromZero))])
        } else if let b, b.count > 1 {
            return String(b.prefix(1))
        } else {
            return String(digits[digitA]) + (try midpoint(a.isEmpty ? "" : String(a.dropFirst()), nil))
        }
    }

    private static func integerLength(_ head: Character) throws -> Int {
        guard let v = head.asciiValue else { throw FractionalIndexError.invalid("head") }
        switch head {
        case "a"..."z": return Int(v) - 97 + 2
        case "A"..."Z": return 90 - Int(v) + 2
        default: throw FractionalIndexError.invalid("head")
        }
    }

    private static func integerPart(_ key: String) throws -> String {
        let length = try integerLength(key.first!)
        if length > key.count { throw FractionalIndexError.invalid("key") }
        return String(key.prefix(length))
    }

    private static func validate(_ key: String) throws {
        if key == smallestInteger { throw FractionalIndexError.invalid("key") }
        let i = try integerPart(key)
        if key.dropFirst(i.count).last == zero { throw FractionalIndexError.invalid("key") }
    }

    private static func shifted(_ c: Character, _ by: Int) -> Character {
        Character(UnicodeScalar(UInt8(Int(c.asciiValue!) + by)))
    }

    private static func increment(_ x: String) -> String? {
        let head = x.first!
        var digs = Array(x.dropFirst())
        var carry = true
        var i = digs.count - 1
        while carry && i >= 0 {
            let d = index(digs[i]) + 1
            if d == digits.count { digs[i] = zero } else {
                digs[i] = digits[d]
                carry = false
            }
            i -= 1
        }
        if !carry { return String(head) + String(digs) }
        if head == "Z" { return "a" + String(zero) }
        if head == "z" { return nil }
        let h = shifted(head, 1)
        if h > "a" { digs.append(zero) } else { digs.removeLast() }
        return String(h) + String(digs)
    }

    private static func decrement(_ x: String) -> String? {
        let head = x.first!
        var digs = Array(x.dropFirst())
        var borrow = true
        var i = digs.count - 1
        while borrow && i >= 0 {
            let d = index(digs[i]) - 1
            if d == -1 { digs[i] = digits.last! } else {
                digs[i] = digits[d]
                borrow = false
            }
            i -= 1
        }
        if !borrow { return String(head) + String(digs) }
        if head == "a" { return "Z" + String(digits.last!) }
        if head == "A" { return nil }
        let h = shifted(head, -1)
        if h < "Z" { digs.append(digits.last!) } else { digs.removeLast() }
        return String(h) + String(digs)
    }

    public static func between(_ a: String?, _ b: String?) throws -> String {
        if let a { try validate(a) }
        if let b { try validate(b) }
        if let a, let b, a >= b { throw FractionalIndexError.invalid("order") }
        guard let a else {
            guard let b else { return "a" + String(zero) }
            let ib = try integerPart(b)
            let fb = String(b.dropFirst(ib.count))
            if ib == smallestInteger { return ib + (try midpoint("", fb)) }
            if ib < b { return ib }
            guard let d = decrement(ib) else { throw FractionalIndexError.invalid("range") }
            return d
        }
        guard let b else {
            let ia = try integerPart(a)
            let fa = String(a.dropFirst(ia.count))
            if let i = increment(ia) { return i }
            return ia + (try midpoint(fa, nil))
        }
        let ia = try integerPart(a)
        let fa = String(a.dropFirst(ia.count))
        let ib = try integerPart(b)
        let fb = String(b.dropFirst(ib.count))
        if ia == ib { return ia + (try midpoint(fa, fb)) }
        guard let i = increment(ia) else { throw FractionalIndexError.invalid("range") }
        if i < b { return i }
        return ia + (try midpoint(fa, nil))
    }

    public static func nBetween(_ a: String?, _ b: String?, _ n: Int) throws -> [String] {
        if n == 0 { return [] }
        if n == 1 { return [try between(a, b)] }
        if b == nil {
            var c = try between(a, nil)
            var result = [c]
            for _ in 0..<(n - 1) {
                c = try between(c, nil)
                result.append(c)
            }
            return result
        }
        if a == nil {
            var c = try between(nil, b)
            var result = [c]
            for _ in 0..<(n - 1) {
                c = try between(nil, c)
                result.append(c)
            }
            return result.reversed()
        }
        let mid = n / 2
        let c = try between(a, b)
        return try nBetween(a, c, mid) + [c] + nBetween(c, b, n - mid - 1)
    }
}
