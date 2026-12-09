import Foundation

/// A JSON object saved as `<name>.json` in Doon's data folder, readable by the Kotlin Mac app too.
public final class Store: @unchecked Sendable {
    public let file: URL
    private var values: [String: Any]
    private let lock = NSLock()

    public init(_ name: String) {
        file = Db.dataDir().appendingPathComponent("\(name).json")
        values = (try? JSONSerialization.jsonObject(with: Data(contentsOf: file))) as? [String: Any] ?? [:]
    }

    public func string(_ key: String) -> String? { lock.withLock { values[key] as? String } }
    public func bool(_ key: String) -> Bool? { lock.withLock { (values[key] as? NSNumber)?.boolValue } }
    public func int(_ key: String) -> Int? { lock.withLock { (values[key] as? NSNumber)?.intValue } }

    public func set(_ key: String, _ value: Any?) {
        lock.withLock {
            if let value { values[key] = value } else { values.removeValue(forKey: key) }
            save()
        }
    }

    public func set(_ changes: [String: Any?]) {
        lock.withLock {
            for (k, v) in changes {
                if let v { values[k] = v } else { values.removeValue(forKey: k) }
            }
            save()
        }
    }

    public func clear() {
        lock.withLock {
            values.removeAll()
            save()
        }
    }

    private func save() {
        guard let data = try? JSONSerialization.data(withJSONObject: values) else { return }
        let temp = file.appendingPathExtension("tmp")
        try? data.write(to: temp)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: temp.path)
        _ = try? FileManager.default.replaceItemAt(file, withItemAt: temp)
        if !FileManager.default.fileExists(atPath: file.path) { try? FileManager.default.moveItem(at: temp, to: file) }
    }
}
