import CryptoKit
import XCTest
@testable import Punch

/// Reference vectors produced with Foundry `cast calldata` / `cast abi-encode`.
final class ABITests: XCTestCase {
    func testSelectorsAndStaticCalls() {
        XCTAssertEqual(ABI.call(Selector.pay, [.number(3), .number(4_500_000)]).hex,
                       "0xef48eee60000000000000000000000000000000000000000000000000000000000000003000000000000000000000000000000000000000000000000000000000044aa20")
        XCTAssertEqual(ABI.call(Selector.approve, [.address("0x2222222222222222222222222222222222222222"), .number(4_500_000)]).hex,
                       "0x095ea7b30000000000000000000000002222222222222222222222222222222222222222000000000000000000000000000000000000000000000000000000000044aa20")
    }

    func testBytes32Args() {
        let x = Data(repeating: 0x11, count: 32), y = Data(repeating: 0x22, count: 32)
        XCTAssertEqual(ABI.call(Selector.getAddress, [.bytes32(x), .bytes32(y)]).hex,
                       "0xd3a39686" + String(repeating: "11", count: 32) + String(repeating: "22", count: 32))
    }

    func testStringArg() {
        let data = ABI.call(Selector.registerShop, [.address("0x1111111111111111111111111111111111111111"), .number(10),
                                                   .number(1_000_000), .string("https://api.example/metadata/{id}.json")])
        XCTAssertEqual(data.hex, "0x185aca000000000000000000000000001111111111111111111111111111111111111111000000000000000000000000000000000000000000000000000000000000000a00000000000000000000000000000000000000000000000000000000000f42400000000000000000000000000000000000000000000000000000000000000080000000000000000000000000000000000000000000000000000000000000002668747470733a2f2f6170692e6578616d706c652f6d657461646174612f7b69647d2e6a736f6e0000000000000000000000000000000000000000000000000000")
    }

    /// `cast abi-encode "f(uint256,address,uint256,(address,uint256,bytes)[])" ...`
    func testSigningPayloadWithCallArray() {
        let calls = [Call(target: "0x5425890298aed601595a70AB815c96711a31Bc65", value: 0, data: Data(hex: "0x095ea7b3")!),
                     Call(target: "0x2222222222222222222222222222222222222222", value: 5, data: Data())]
        let nonce = ABI.word(7)
        let payload = Calls.signingPayload(chainId: 43113, account: "0x1111111111111111111111111111111111111111", nonce: nonce, calls: calls)
        XCTAssertEqual(payload.hex, "0x000000000000000000000000000000000000000000000000000000000000a8690000000000000000000000001111111111111111111111111111111111111111000000000000000000000000000000000000000000000000000000000000000700000000000000000000000000000000000000000000000000000000000000800000000000000000000000000000000000000000000000000000000000000002000000000000000000000000000000000000000000000000000000000000004000000000000000000000000000000000000000000000000000000000000000e00000000000000000000000005425890298aed601595a70ab815c96711a31bc65000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000600000000000000000000000000000000000000000000000000000000000000004095ea7b3000000000000000000000000000000000000000000000000000000000000000000000000000000002222222222222222222222222222222222222222000000000000000000000000000000000000000000000000000000000000000500000000000000000000000000000000000000000000000000000000000000600000000000000000000000000000000000000000000000000000000000000000")
    }

    /// Same value as PasskeyAccount.digest(3, calls) for account 0x11..11 on Fuji:
    /// cast abi-encode "f(uint256,address,uint256,(address,uint256,bytes)[])" 43113 0x11..11 3 "[(USDC,0,approve),(StampBook,0,pay)]" | sha256
    func testContractDigestForPay() {
        XCTAssertEqual(Config.stampBook, "0xF8250a94a7D585aF770314C6d88eaB772c017e22")
        let payload = Calls.signingPayload(chainId: 43113, account: "0x1111111111111111111111111111111111111111",
                                           nonce: ABI.word(3), calls: Calls.pay(shopId: 1, amount: 4_500_000))
        XCTAssertEqual(Data(SHA256.hash(data: payload)).hex, "0x949ad9900e212ecfb8c464983b353c8c2374edabcbe5624f5b172a3e0dee09f6")
    }

    func testPayCallsTargetUSDCThenStampBook() {
        let calls = Calls.pay(shopId: 1, amount: 2_000_000)
        XCTAssertEqual(calls.map(\.target), [Config.usdc, Config.stampBook])
        XCTAssertEqual(calls[0].data.prefix(4).hex, Selector.approve)
        XCTAssertEqual(calls[1].data.prefix(4).hex, Selector.pay)
    }

    func testRelayJSON() throws {
        let json = try JSONEncoder().encode(Call(target: "0xab", value: 0, data: Data([1, 2])))
        let obj = try JSONSerialization.jsonObject(with: json) as! [String: String]
        XCTAssertEqual(obj, ["target": "0xab", "value": "0", "data": "0x0102"])
    }
}

final class SigningTests: XCTestCase {
    func testLowSNormalization() {
        let n = P256Order.n
        var nMinus1 = n; nMinus1[31] -= 1
        XCTAssertEqual(P256Order.lowS(nMinus1), ABI.word(1))
        XCTAssertEqual(P256Order.lowS(P256Order.halfN), P256Order.halfN)
        XCTAssertEqual(P256Order.lowS(ABI.word(5)), ABI.word(5))
    }

    /// A normalized signature must still verify (ECDSA accepts (r, n - s)) and have s <= n/2.
    func testSignedPayloadVerifiesAfterNormalization() throws {
        let key = P256.Signing.PrivateKey()
        let msg = Calls.signingPayload(chainId: 43113, account: "0x1111111111111111111111111111111111111111",
                                       nonce: Data(count: 32), calls: Calls.redeem(shopId: 1))
        for _ in 0..<16 {
            let raw = try key.signature(for: msg).rawRepresentation
            let s = P256Order.lowS(raw.suffix(32))
            XCTAssertFalse(P256Order.isHigh(s))
            let sig = try P256.Signing.ECDSASignature(rawRepresentation: raw.prefix(32) + s)
            XCTAssertTrue(key.publicKey.isValidSignature(sig, for: msg))
            // The contract verifies sha256(payload) with the precompile.
            XCTAssertTrue(key.publicKey.isValidSignature(sig, for: SHA256.hash(data: msg)))
        }
    }
}

final class KeccakTests: XCTestCase {
    func testVectors() {
        XCTAssertEqual(Keccak.hash256(Data()).hex, "0xc5d2460186f7233c927e7db2dcc703c0e500b653ca82273b7bfad8045d85a470")
        XCTAssertEqual(Keccak.hash256(Data("abc".utf8)).hex, "0x4e03657aea45a94fc7d47ba826c8d667c0d1e6e33a64a036ec44f58fa12d6c45")
        // 200 bytes: spans two 136-byte blocks.
        XCTAssertEqual(Keccak.hash256(Data(String(repeating: "a", count: 200).utf8)).hex,
                       "0x96ea54061def936c4be90b518992fdc6f12f535068a256229aca54267b4d084d")
        XCTAssertEqual(Keccak.hash256(Data("pay(uint256,uint256)".utf8)).prefix(4).hex, Selector.pay)
        XCTAssertEqual(Keccak.hash256(Data("Paid(uint256,address,uint256,bool)".utf8)).hex, RPC.topicPaid)
    }

    /// `cast hash-message` reference.
    func testEIP191() {
        XCTAssertEqual(Keccak.hashMessage("Punch shop 1 profile\n{\"a\":1}").hex,
                       "0xeb089a89630387b124558f899d1d6589ac74fb336a39c7b477d95f2cfb335aa7")
    }
}

final class LogParsingTests: XCTestCase {
    func testPaidLog() {
        let log: [String: Any] = [
            "topics": [RPC.topicPaid, ABI.word(3).hex, ABI.leftPad(Data(repeating: 0xab, count: 20)).hex],
            "data": (ABI.word(4_500_000) + ABI.word(1)).hex, "transactionHash": "0xdead", "blockNumber": "0x10", "timeStamp": "0x6b1386b6",
        ]
        let a = RPC.parseActivity(log)
        XCTAssertEqual(a?.event, "Paid")
        XCTAssertEqual(a?.shopId.value, 3)
        XCTAssertEqual(a?.amount?.value, 4_500_000)
        XCTAssertEqual(a?.stamped, true)
        XCTAssertEqual(a?.customer, "0x" + String(repeating: "ab", count: 20))
        XCTAssertEqual(a?.blockNumber?.value, 16)
        XCTAssertEqual(a?.timestamp, 0x6b1386b6)
    }

    func testBackendAccountJSON() throws {
        let json = #"{"address":"0x1","usdc":"5000000","stamps":[{"shopId":1,"balance":3}],"recent":[{"event":"Paid","shopId":1,"amount":"2000000","stamped":true,"blockNumber":5,"txHash":"0xab"},{"event":"Redeemed","shopId":1,"redemptionId":"7","blockNumber":6,"txHash":"0xcd"}]}"#
        let a = try JSONDecoder().decode(AccountInfo.self, from: Data(json.utf8))
        XCTAssertEqual(a.usdc.value, 5_000_000)
        XCTAssertEqual(a.recent.map(\.isRedeem), [false, true])
        let shop = try JSONDecoder().decode(Shop.self, from: Data(#"{"id":2,"owner":"0x1","payout":"0x1","requiredStamps":8,"minPurchase":"2000000","uri":"u","profile":null}"#.utf8))
        XCTAssertEqual(shop.name, "Shop #2")
    }
}

final class ParsingTests: XCTestCase {
    func testPayURL() throws {
        let p = try PayRequest.parse("punch://pay?shop=12&amount=4500000")
        XCTAssertEqual(p.shopId, 12)
        XCTAssertEqual(p.amount, 4_500_000)
        XCTAssertEqual(try PayRequest.parse("  punch://pay?amount=1&shop=3 \n").shopId, 3)
        // The shop always sets the amount: a code without one is rejected.
        XCTAssertThrowsError(try PayRequest.parse("punch://pay?shop=1")) { XCTAssertEqual($0.localizedDescription, "Ask the shop to enter the amount.") }
        XCTAssertThrowsError(try PayRequest.parse("punch://pay?shop=1&amount=0"))
        XCTAssertThrowsError(try PayRequest.parse("punch://pay?amount=1")) { XCTAssertEqual($0.localizedDescription, "That's not a Punch payment code.") }
        XCTAssertThrowsError(try PayRequest.parse("https://evil.example/pay?shop=1&amount=1"))
        XCTAssertThrowsError(try PayRequest.parse("12"))
        XCTAssertEqual(PayRequest.url(shopId: 3, amount: 2_500_000), "punch://pay?shop=3&amount=2500000")
    }

    func testUSDCParseAndFormat() {
        XCTAssertEqual(USDC.parse("4.5"), 4_500_000)
        XCTAssertEqual(USDC.parse("4,50"), 4_500_000)
        XCTAssertEqual(USDC.parse("0.000001"), 1)
        XCTAssertNil(USDC.parse("0.0000001"))
        XCTAssertNil(USDC.parse("abc"))
        XCTAssertNil(USDC.parse("-1"))
        XCTAssertEqual(USDC.format(4_500_000), (4.5).formatted(.number.precision(.fractionLength(2))))
    }

    func testNumDecodesStringsAndNumbers() throws {
        let v = try JSONDecoder().decode([Num].self, from: Data(#"[1, "42", "0x10"]"#.utf8))
        XCTAssertEqual(v.map(\.value), [1, 42, 16])
    }
}
