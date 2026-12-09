import CommonCrypto
import CryptoKit
import Foundation

public struct VaultKeys: Sendable {
    public let master: Data
    public let seal: Data
    public let name: Data

    public init(master: Data) {
        self.master = master
        seal = Vault.hmac(master, Data("doon-seal".utf8))
        name = Vault.hmac(master, Data("doon-name".utf8))
    }
}

public enum Vault {
    public static let iterations = 310_000
    public static let check = "doon-vault-1"

    public static func newSalt() -> String { encode(random(16)) }

    public static func encode(_ data: Data) -> String { data.base64EncodedString() }

    public static func decode(_ text: String) -> Data? { Data(base64Encoded: text) }

    static func random(_ count: Int) -> Data {
        SymmetricKey(size: SymmetricKeySize(bitCount: count * 8)).withUnsafeBytes { Data($0) }
    }

    public static func hmac(_ key: Data, _ data: Data) -> Data {
        Data(HMAC<SHA256>.authenticationCode(for: data, using: SymmetricKey(data: key)))
    }

    public static func derive(password: String, salt: String, iterations: Int = iterations) -> Data {
        let saltBytes = [UInt8](decode(salt) ?? Data())
        let pass = Array(password.utf8)
        var out = [UInt8](repeating: 0, count: 32)
        pass.withUnsafeBufferPointer { p in
            p.withMemoryRebound(to: Int8.self) { chars in
                _ = CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2), chars.baseAddress, pass.count,
                    saltBytes, saltBytes.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                    UInt32(iterations), &out, out.count
                )
            }
        }
        return Data(out)
    }

    public static func seal(_ key: Data, _ plain: String) -> String {
        guard let box = try? AES.GCM.seal(Data(plain.utf8), using: SymmetricKey(data: key), nonce: AES.GCM.Nonce()),
              let combined = box.combined else { preconditionFailure("AES-GCM sealing failed") }
        return encode(combined)
    }

    public static func open(_ key: Data, _ sealed: String) -> String? {
        guard let bytes = decode(sealed), bytes.count > 28,
              let box = try? AES.GCM.SealedBox(combined: bytes),
              let plain = try? AES.GCM.open(box, using: SymmetricKey(data: key)) else { return nil }
        return String(data: plain, encoding: .utf8)
    }

    public static func name(_ key: Data, _ plain: String) -> String {
        hmac(key, Data(plain.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
    }
}
