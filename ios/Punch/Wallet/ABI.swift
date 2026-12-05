import Foundation

/// Minimal Solidity ABI encoder: just the types Punch needs
/// (address, uint256, bytes32, bytes/string, tuples, dynamic arrays).
enum ABI {
    indirect enum Value {
        case address(Data)   // 20 bytes
        case uint(Data)      // big-endian, up to 32 bytes
        case bytes32(Data)   // exactly 32 bytes
        case bytes(Data)     // dynamic
        case tuple([Value])
        case array([Value])  // dynamic array T[]

        static func number(_ v: UInt64) -> Value { .uint(withUnsafeBytes(of: v.bigEndian) { Data($0) }) }
        static func string(_ s: String) -> Value { .bytes(Data(s.utf8)) }
        static func address(_ hex: String) -> Value { .address(Data(hex: hex) ?? Data(count: 20)) }

        var isDynamic: Bool {
            switch self {
            case .bytes, .array: true
            case .tuple(let vs): vs.contains { $0.isDynamic }
            default: false
            }
        }
    }

    /// `abi.encode(v0, v1, ...)`
    static func encode(_ values: [Value]) -> Data { encodeTuple(values) }

    /// selector ++ abi.encode(args)
    static func call(_ selector: String, _ args: [Value] = []) -> Data {
        Data(hex: selector)! + encode(args)
    }

    private static func encodeTuple(_ values: [Value]) -> Data {
        let headSize = values.reduce(0) { $0 + ($1.isDynamic ? 32 : headWidth($1)) }
        var head = Data(), tail = Data()
        for v in values {
            if v.isDynamic {
                head += word(UInt64(headSize + tail.count))
                tail += encodeValue(v)
            } else {
                head += encodeValue(v)
            }
        }
        return head + tail
    }

    private static func headWidth(_ v: Value) -> Int {
        if case .tuple(let vs) = v { return vs.reduce(0) { $0 + headWidth($1) } }
        return 32
    }

    private static func encodeValue(_ v: Value) -> Data {
        switch v {
        case .address(let d), .uint(let d), .bytes32(let d): return leftPad(d)
        case .bytes(let d):
            let padded = d + Data(count: (32 - d.count % 32) % 32)
            return word(UInt64(d.count)) + padded
        case .tuple(let vs): return encodeTuple(vs)
        case .array(let vs): return word(UInt64(vs.count)) + encodeTuple(vs)
        }
    }

    static func word(_ v: UInt64) -> Data { leftPad(withUnsafeBytes(of: v.bigEndian) { Data($0) }) }

    static func leftPad(_ d: Data) -> Data {
        precondition(d.count <= 32, "ABI word overflow")
        return Data(count: 32 - d.count) + d
    }
}

/// One call inside `PasskeyAccount.execute(Call[] calls, bytes32 r, bytes32 s)`.
struct Call: Encodable, Equatable, Sendable {
    var target: String
    var value: UInt64 = 0
    var data: Data

    var abi: ABI.Value { .tuple([.address(target), .number(value), .bytes(data)]) }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(target, forKey: .target)
        try c.encode(String(value), forKey: .value)
        try c.encode(data.hex, forKey: .data)
    }
    private enum CodingKeys: String, CodingKey { case target, value, data }
}

/// Function selectors (first 4 bytes of keccak256 of the signature), checked
/// against Foundry's `cast sig` in the unit tests' reference vectors.
enum Selector {
    static let approve = "0x095ea7b3"       // approve(address,uint256)
    static let pay = "0xef48eee6"           // pay(uint256,uint256)
    static let redeem = "0xdb006a75"        // redeem(uint256)
    static let registerShop = "0x185aca00"  // registerShop(address,uint32,uint256,string)
    static let getAddress = "0xd3a39686"    // getAddress(bytes32,bytes32)
    static let nonce = "0xaffed0e0"         // nonce()
}

enum Calls {
    static func pay(shopId: UInt64, amount: UInt64) -> [Call] {
        [Call(target: Config.usdc, data: ABI.call(Selector.approve, [.address(Config.stampBook), .number(amount)])),
         Call(target: Config.stampBook, data: ABI.call(Selector.pay, [.number(shopId), .number(amount)]))]
    }

    static func redeem(shopId: UInt64) -> [Call] {
        [Call(target: Config.stampBook, data: ABI.call(Selector.redeem, [.number(shopId)]))]
    }

    static func registerShop(payout: String, requiredStamps: UInt64, minPurchase: UInt64, uri: String) -> [Call] {
        [Call(target: Config.stampBook, data: ABI.call(Selector.registerShop,
              [.address(payout), .number(requiredStamps), .number(minPurchase), .string(uri)]))]
    }

    /// The bytes the passkey signs: `abi.encode(chainId, account, nonce, calls)`.
    /// CryptoKit hashes them with SHA-256; the contract checks sha256 of the same bytes.
    static func signingPayload(chainId: UInt64, account: String, nonce: Data, calls: [Call]) -> Data {
        ABI.encode([.number(chainId), .address(account), .uint(nonce), .array(calls.map(\.abi))])
    }
}

extension Data {
    init?(hex: String) {
        var s = Substring(hex)
        if s.hasPrefix("0x") || s.hasPrefix("0X") { s = s.dropFirst(2) }
        if s.count % 2 == 1 { s = "0" + s }
        var out = Data(capacity: s.count / 2)
        var i = s.startIndex
        while i < s.endIndex {
            let j = s.index(i, offsetBy: 2)
            guard let b = UInt8(s[i..<j], radix: 16) else { return nil }
            out.append(b)
            i = j
        }
        self = out
    }

    var hex: String { "0x" + map { String(format: "%02x", $0) }.joined() }
}
