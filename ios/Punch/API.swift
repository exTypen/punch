import Foundation

// MARK: - Models (shapes of the backend JSON, see docs/SPEC.md "Backend")

/// A chain integer that the backend may send as a JSON number or a decimal string (bigint).
struct Num: Codable, Hashable, Sendable, ExpressibleByIntegerLiteral {
    var value: UInt64
    init(_ v: UInt64) { value = v }
    init(integerLiteral v: UInt64) { value = v }
    var int: Int { Int(clamping: value) }

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let v = try? c.decode(UInt64.self) { value = v; return }
        let s = try c.decode(String.self)
        guard let v = s.hasPrefix("0x") ? UInt64(s.dropFirst(2), radix: 16) : UInt64(s) else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "not an integer: \(s)")
        }
        value = v
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(String(value))
    }
}

struct Shop: Codable, Identifiable, Hashable, Sendable {
    var id: Num
    var owner: String?
    var payout: String?
    var requiredStamps: Num
    var minPurchase: Num
    var uri: String?
    /// Off-chain profile from the backend's SQLite; nil until the owner saves one.
    var profile: ShopProfile?

    var name: String { profile?.name ?? "Shop #\(id.value)" }
    var description: String? { profile?.description }
    var logoUrl: String? { profile?.logoUrl.isEmpty == false ? profile?.logoUrl : nil }
    var latitude: Double? { profile?.lat }
    var longitude: Double? { profile?.lng }
    var address: String? { profile?.address }
}

struct ShopProfile: Codable, Hashable, Sendable {
    var name: String
    var description: String
    var logoUrl: String
    var lat: Double
    var lng: Double
    var address: String
    /// Unix seconds; set when signing so the backend can reject replays.
    var timestamp: Int?
}

/// A StampBook `Paid` or `Redeemed` event.
struct Activity: Codable, Identifiable, Hashable, Sendable {
    var event: String               // "Paid" | "Redeemed"
    var shopId: Num
    var customer: String?
    var amount: Num?
    var stamped: Bool?
    var redemptionId: Num?
    var txHash: String
    var blockNumber: Num?
    var timestamp: Double?          // unix seconds, when known

    var date: Date? { timestamp.map(Date.init(timeIntervalSince1970:)) }
    var id: String { "\(txHash)-\(event)-\(redemptionId?.value ?? 0)" }
    var isRedeem: Bool { event == "Redeemed" }
}

struct StampBalance: Codable, Hashable, Sendable {
    var shopId: Num
    var balance: Num
}

/// `GET /accounts/:address`
struct AccountInfo: Codable, Sendable {
    var usdc: Num
    var stamps: [StampBalance]
    var recent: [Activity]
}

/// `POST /relay`
struct RelayRequest: Encodable, Sendable {
    var x: String, y: String
    var calls: [Call]
    var r: String, s: String
}

struct TxResponse: Decodable, Sendable { var hash: String }

/// `POST /shops/:id/profile`: `profile` is the exact JSON string that was signed as the EIP-191
/// message "Punch shop <id> profile\n<profile>"; `signature` is abi.encode(r, s) for EIP-1271.
struct SignedProfile: Encodable, Sendable {
    var profile: String
    var signature: String
}

// MARK: - Client

struct APIError: LocalizedError {
    var message: String
    var errorDescription: String? { message }
}

enum API {
    static func shops() async throws -> [Shop] { try await get("shops") }
    static func shop(_ id: UInt64) async throws -> Shop { try await get("shops/\(id)") }
    static func account(_ address: String) async throws -> AccountInfo { try await get("accounts/\(address)") }
    static func relay(_ body: RelayRequest) async throws -> TxResponse { try await post("relay", body) }
    static func faucet(_ address: String) async throws -> TxResponse { try await post("faucet", ["address": address]) }
    static func saveProfile(shopId: UInt64, _ body: SignedProfile) async throws {
        _ = try await send("shops/\(shopId)/profile", method: "POST", body: body)
    }

    /// Reads are idempotent, so one retry smooths over a flaky network or backend.
    private static func get<T: Decodable>(_ path: String) async throws -> T {
        do {
            return try await JSONDecoder().decode(T.self, from: send(path, method: "GET", body: Optional<String>.none))
        } catch {
            try await Task.sleep(for: .seconds(1))
            return try await JSONDecoder().decode(T.self, from: send(path, method: "GET", body: Optional<String>.none))
        }
    }

    private static func post<T: Decodable>(_ path: String, _ body: some Encodable) async throws -> T {
        try await JSONDecoder().decode(T.self, from: send(path, method: "POST", body: body))
    }

    private static func send(_ path: String, method: String, body: (some Encodable)?) async throws -> Data {
        var req = URLRequest(url: Config.apiBaseURL.appending(path: path))
        req.httpMethod = method
        req.timeoutInterval = method == "GET" ? 20 : 60  // relays simulate and send on chain before answering
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONEncoder().encode(body)
        }
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let msg = (try? JSONDecoder().decode([String: String].self, from: data))?["error"]
            throw APIError(message: msg ?? "Server error (\((resp as? HTTPURLResponse)?.statusCode ?? 0))")
        }
        return data
    }
}

/// Read-only JSON-RPC against the C-Chain.
enum RPC {
    static func call(to: String, data: Data) async throws -> Data {
        guard let result = try await request("eth_call", [["to": to, "data": data.hex], "latest"]) as? String,
              let out = Data(hex: result) else { throw APIError(message: "Bad RPC response") }
        return out
    }

    /// Counterfactual account address from `factory.getAddress(x, y)`.
    static func accountAddress(x: Data, y: Data) async throws -> String {
        let word = try await call(to: Config.factory, data: ABI.call(Selector.getAddress, [.bytes32(x), .bytes32(y)]))
        guard word.count == 32, word.contains(where: { $0 != 0 }) else {
            throw APIError(message: "Account factory is not reachable. Check Config.factory.")
        }
        return word.suffix(20).hex
    }

    static func request(_ method: String, _ params: [Any]) async throws -> Any {
        var req = URLRequest(url: Config.rpcURL)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": 1, "method": method, "params": params] as [String: Any])
        let (resp, _) = try await URLSession.shared.data(for: req)
        let json = try JSONSerialization.jsonObject(with: resp) as? [String: Any]
        if let err = json?["error"] as? [String: Any] { throw APIError(message: err["message"] as? String ?? "RPC error") }
        return json?["result"] ?? NSNull()
    }

    static func blockNumber() async throws -> UInt64 {
        guard let hex = try await request("eth_blockNumber", []) as? String, let n = UInt64(hex.dropFirst(2), radix: 16) else {
            throw APIError(message: "Bad block number")
        }
        return n
    }

    /// Waits for a transaction receipt and returns its logs.
    static func waitForLogs(tx: String, timeout: Int = 60) async throws -> [[String: Any]] {
        for _ in 0..<timeout {
            if let receipt = try await request("eth_getTransactionReceipt", [tx]) as? [String: Any] {
                guard receipt["status"] as? String == "0x1" else { throw APIError(message: "Transaction reverted") }
                return receipt["logs"] as? [[String: Any]] ?? []
            }
            try await Task.sleep(for: .seconds(1))
        }
        throw APIError(message: "Transaction not confirmed yet")
    }

    static let topicShopRegistered = "0xdd28797f3998f8b5f93f1a4ccc304d71edc41f37dfe07460b20fef5a18127c82"
    static let topicPaid = "0xe75e684988a1cd1b4e0f251cbf36c431c83fe8d03f7962d68e506911ac81e14c"
    static let topicRedeemed = "0xa18626381edd3d7a115c4a09f678bb79665034a541affcdba9fe65a1d3d107ee"

    /// Paid / Redeemed events for one shop from block `from` on, newest first (via `Config.logsAPI`).
    static func shopActivity(shopId: UInt64, from: UInt64) async throws -> [Activity] {
        var c = URLComponents(url: Config.logsAPI, resolvingAgainstBaseURL: false)!
        c.queryItems = [
            .init(name: "module", value: "logs"), .init(name: "action", value: "getLogs"),
            .init(name: "address", value: Config.stampBook), .init(name: "topic1", value: ABI.word(shopId).hex),
            .init(name: "fromBlock", value: String(from)), .init(name: "toBlock", value: "latest"),
        ]
        let (data, _) = try await URLSession.shared.data(from: c.url!)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        // status "0" with "No records found" is an empty result, not an error.
        guard let logs = json?["result"] as? [[String: Any]] else { return [] }
        return logs.compactMap(parseActivity).reversed()
    }

    static func parseActivity(_ log: [String: Any]) -> Activity? {
        guard let topics = log["topics"] as? [String], topics.count >= 3, let tx = log["transactionHash"] as? String,
              let shop = Data(hex: topics[1]), let customer = Data(hex: topics[2]) else { return nil }
        let data = Data(hex: log["data"] as? String ?? "0x") ?? Data()
        let block = (log["blockNumber"] as? String).flatMap { UInt64($0.dropFirst(2), radix: 16) }.map { Num($0) }
        let time = (log["timeStamp"] as? String).flatMap { UInt64($0.dropFirst(2), radix: 16) }.map { Double($0) }
        func u64(_ d: Data) -> UInt64 { d.suffix(8).reduce(0) { $0 << 8 | UInt64($1) } }
        if topics[0] == topicPaid, data.count >= 64 {
            return Activity(event: "Paid", shopId: Num(u64(shop)), customer: customer.suffix(20).hex,
                            amount: Num(u64(data.prefix(32))), stamped: data[data.startIndex + 63] == 1, txHash: tx, blockNumber: block, timestamp: time)
        }
        if topics[0] == topicRedeemed, topics.count >= 4, let rid = Data(hex: topics[3]) {
            return Activity(event: "Redeemed", shopId: Num(u64(shop)), customer: customer.suffix(20).hex,
                            redemptionId: Num(u64(rid)), txHash: tx, blockNumber: block, timestamp: time)
        }
        return nil
    }

    /// Account nonce; an undeployed account has no code, so `eth_call` returns empty and the nonce is 0.
    static func nonce(account: String) async throws -> Data {
        let word = try await call(to: account, data: Data(hex: Selector.nonce)!)
        return word.count == 32 ? word : Data(count: 32)
    }
}
