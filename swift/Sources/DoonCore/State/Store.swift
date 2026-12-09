import Foundation
#if os(iOS)
import Security
#endif

public final class Store: @unchecked Sendable {
    public let file: URL
    private var values: [String: Any]
    private let secrets: Set<String>
    private let name: String
    private let lock = NSLock()

    public init(_ name: String, secrets: Set<String> = []) {
        self.name = name
        file = Db.dataDir().appendingPathComponent("\(name).json")
        let existed = FileManager.default.fileExists(atPath: file.path)
        values = (try? JSONSerialization.jsonObject(with: Data(contentsOf: file))) as? [String: Any] ?? [:]
        #if os(iOS)
        self.secrets = secrets
        if !existed { secrets.forEach { Keychain.delete(account(for: $0)) } }
        #else
        self.secrets = []
        #endif
    }

    public func string(_ key: String) -> String? {
        lock.withLock { secrets.contains(key) ? Keychain.read(account(for: key)) : values[key] as? String }
    }

    public func bool(_ key: String) -> Bool? { lock.withLock { (values[key] as? NSNumber)?.boolValue } }
    public func int(_ key: String) -> Int? { lock.withLock { (values[key] as? NSNumber)?.intValue } }

    public func set(_ key: String, _ value: Any?) { set([key: value]) }

    public func set(_ changes: [String: Any?]) {
        lock.withLock {
            for (k, v) in changes {
                if secrets.contains(k) {
                    if let text = v as? String { Keychain.write(account(for: k), text) } else { Keychain.delete(account(for: k)) }
                } else if let v {
                    values[k] = v
                } else {
                    values.removeValue(forKey: k)
                }
            }
            save()
        }
    }

    public func clear() {
        lock.withLock {
            values.removeAll()
            secrets.forEach { Keychain.delete(account(for: $0)) }
            save()
        }
    }

    private func account(for key: String) -> String { "\(name).\(key)" }

    private func save() {
        guard let data = try? JSONSerialization.data(withJSONObject: values) else { return }
        let temp = file.appendingPathExtension("tmp")
        guard (try? data.write(to: temp, options: .completeFileProtectionUntilFirstUserAuthentication)) != nil else { return }
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: temp.path)
        if FileManager.default.fileExists(atPath: file.path) {
            _ = try? FileManager.default.replaceItemAt(file, withItemAt: temp)
        } else {
            try? FileManager.default.moveItem(at: temp, to: file)
        }
    }
}

enum Keychain {
    private static let service = "com.madebykunal.doon"

    static func read(_ account: String) -> String? {
        #if os(iOS)
        var query = base(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
        #else
        return nil
        #endif
    }

    static func write(_ account: String, _ value: String) {
        #if os(iOS)
        let data = Data(value.utf8)
        let update: [String: Any] = [kSecValueData as String: data]
        if SecItemUpdate(base(account) as CFDictionary, update as CFDictionary) == errSecItemNotFound {
            var add = base(account)
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(add as CFDictionary, nil)
        }
        #endif
    }

    static func delete(_ account: String) {
        #if os(iOS)
        SecItemDelete(base(account) as CFDictionary)
        #endif
    }

    #if os(iOS)
    private static func base(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }
    #endif
}
