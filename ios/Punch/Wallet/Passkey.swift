import CryptoKit
import Foundation
import LocalAuthentication
import Security

/// The wallet key: a P-256 key in the Secure Enclave (Face ID protected).
/// On the simulator, which has no Secure Enclave, a software P-256 key stored
/// in the Keychain is used instead.
struct Passkey: Sendable {
    private enum Kind: UInt8 { case secureEnclave = 1, software = 2 }
    private let kind: Kind
    private let keyData: Data
    /// Uncompressed public key without the 0x04 prefix: x (32) ++ y (32).
    let publicKey: Data

    var x: Data { publicKey.prefix(32) }
    var y: Data { publicKey.suffix(32) }
    var isSecureEnclave: Bool { kind == .secureEnclave }

    static func load() -> Passkey? {
        guard let blob = Keychain.read(), let kind = blob.first.flatMap(Kind.init) else { return nil }
        return try? Passkey(kind: kind, keyData: blob.dropFirst())
    }

    static func create() throws -> Passkey {
        let key: Passkey
        #if targetEnvironment(simulator)
        let useSecureEnclave = false  // no real Secure Enclave on the simulator
        #else
        let useSecureEnclave = SecureEnclave.isAvailable
        #endif
        if useSecureEnclave {
            var error: Unmanaged<CFError>?
            guard let access = SecAccessControlCreateWithFlags(
                nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, [.privateKeyUsage, .biometryCurrentSet], &error)
            else { throw error!.takeRetainedValue() as Error }
            let se = try SecureEnclave.P256.Signing.PrivateKey(accessControl: access)
            key = try Passkey(kind: .secureEnclave, keyData: se.dataRepresentation)
        } else {
            key = try Passkey(kind: .software, keyData: P256.Signing.PrivateKey().rawRepresentation)
        }
        try Keychain.write(Data([key.kind.rawValue]) + key.keyData)
        return key
    }

    private init(kind: Kind, keyData: Data) throws {
        self.kind = kind
        self.keyData = Data(keyData)
        switch kind {
        case .secureEnclave: publicKey = try SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: keyData).publicKey.rawRepresentation
        case .software: publicKey = try P256.Signing.PrivateKey(rawRepresentation: keyData).publicKey.rawRepresentation
        }
    }

    /// Signs `message` (CryptoKit hashes it with SHA-256) after Face ID and
    /// returns (r, s) with s normalized to the low half of the curve order.
    func sign(_ message: Data, reason: String) async throws -> (r: Data, s: Data) {
        let raw: Data
        switch kind {
        case .secureEnclave:
            // The key's access control triggers Face ID; signing blocks until it completes.
            let keyData = keyData
            raw = try await Task.detached {
                let context = LAContext()
                context.localizedReason = reason
                return try SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: keyData, authenticationContext: context)
                    .signature(for: message).rawRepresentation
            }.value
        case .software:
            // Simulator fallback: ask for Face ID when it is enrolled on the simulator.
            let context = LAContext()
            if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) {
                try await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason)
            }
            raw = try P256.Signing.PrivateKey(rawRepresentation: keyData).signature(for: message).rawRepresentation
        }
        return (raw.prefix(32), P256Order.lowS(raw.suffix(32)))
    }

    static func delete() { Keychain.delete() }
}

/// secp256r1 group order helpers for low-s normalization.
enum P256Order {
    static let n = Data(hex: "ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551")!
    static let halfN = Data(hex: "7fffffff800000007fffffffffffffffde737d56d38bcf4279dce5617e3192a8")!

    static func isHigh(_ s: Data) -> Bool { halfN.lexicographicallyPrecedes(s) }

    /// Returns `n - s` when `s > n/2`, otherwise `s` unchanged. Both 32-byte big-endian.
    static func lowS(_ s: Data) -> Data {
        let s = Data(s)
        guard isHigh(s) else { return s }
        var out = [UInt8](repeating: 0, count: 32)
        var borrow = 0
        for i in (0..<32).reversed() {
            var d = Int(n[i]) - Int(s[i]) - borrow
            borrow = d < 0 ? 1 : 0
            if d < 0 { d += 256 }
            out[i] = UInt8(d)
        }
        return Data(out)
    }
}

private enum Keychain {
    nonisolated(unsafe) static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "me.extypen.punch.wallet",
        kSecAttrAccount as String: "p256",
    ]

    static func read() -> Data? {
        var q = query
        q[kSecReturnData as String] = true
        var out: AnyObject?
        return SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess ? out as? Data : nil
    }

    static func write(_ data: Data) throws {
        delete()
        var q = query
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(q as CFDictionary, nil)
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }

    static func delete() { SecItemDelete(query as CFDictionary) }
}
