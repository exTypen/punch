import Foundation
import Observation

/// A pending payment from a scanned counter QR or a `punch://pay` link.
/// The shop sets the amount; the customer only confirms it.
struct PayRequest: Identifiable, Hashable {
    var shop: Shop
    var amount: UInt64    // USDC base units (6 decimals)
    var id: UInt64 { shop.id.value }

    /// Parses `punch://pay?shop=<id>&amount=<usdc base units>`; both fields are required.
    static func parse(_ text: String) throws -> (shopId: UInt64, amount: UInt64) {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme == "punch", url.host() == "pay",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let shop = items.first(where: { $0.name == "shop" })?.value.flatMap(UInt64.init)
        else { throw APIError(message: "That's not a Punch payment code.") }
        guard let amount = items.first(where: { $0.name == "amount" })?.value.flatMap(UInt64.init), amount > 0 else {
            throw APIError(message: "Ask the shop to enter the amount.")
        }
        return (shop, amount)
    }

    static func url(shopId: UInt64, amount: UInt64) -> String { "punch://pay?shop=\(shopId)&amount=\(amount)" }
}

@MainActor @Observable
final class AppModel {
    var passkey: Passkey? = Passkey.load()
    var address: String? = UserDefaults.standard.string(forKey: "accountAddress").flatMap { $0.isEmpty ? nil : $0 }
    var account: AccountInfo?
    var shops: [Shop] = []
    var loadError: String?
    /// Shown as an alert when a scanned code or `punch://` link cannot be paid.
    var payError: String?
    var pendingPayment: PayRequest?

    var hasWallet: Bool { passkey != nil && address != nil }
    var usdcBalance: UInt64 { account?.usdc.value ?? 0 }
    var myShop: Shop? { shops.first { $0.owner?.lowercased() == address?.lowercased() } }

    func stamps(at shopId: UInt64) -> Int {
        account?.stamps.first { $0.shopId.value == shopId }?.balance.int ?? 0
    }

    func shop(_ id: UInt64) -> Shop? { shops.first { $0.id.value == id } }

    // MARK: Wallet

    func createWallet() async throws {
        let key = try passkey ?? Passkey.create()
        passkey = key
        let addr = try await RPC.accountAddress(x: key.x, y: key.y)
        UserDefaults.standard.set(addr, forKey: "accountAddress")
        address = addr
    }

    func requestFaucet() async throws {
        guard let address else { return }
        refreshAfter(try await API.faucet(address).hash)
    }

    // MARK: Data

    func refresh() async {
        do {
            async let s = API.shops()
            if let address { account = try await API.account(address) }
            var list = try await s
            // A shop whose profile was never saved is on chain but not in GET /shops.
            let mine = UInt64(UserDefaults.standard.integer(forKey: "myShopId"))
            if mine > 0, !list.contains(where: { $0.id.value == mine }), let shop = try? await API.shop(mine),
               shop.owner?.lowercased() == address?.lowercased() {
                list.append(shop)
            }
            shops = list
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }

    /// Opens the confirmation sheet for a scanned code or deep link. Returns an error message, if any.
    @discardableResult
    func openPayment(_ code: String) async -> String? {
        do {
            let (id, amount) = try PayRequest.parse(code)
            let cached = shop(id)
            let shop = if let cached { cached } else { try await API.shop(id) }
            pendingPayment = PayRequest(shop: shop, amount: amount)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    // MARK: Transactions

    /// Signs `abi.encode(chainId, account, nonce, calls)` with the passkey and relays it.
    func execute(_ calls: [Call], reason: String) async throws -> String {
        guard let passkey, let address else { throw APIError(message: "No wallet") }
        let nonce = try await RPC.nonce(account: address)
        let payload = Calls.signingPayload(chainId: Config.chainId, account: address, nonce: nonce, calls: calls)
        let sig = try await passkey.sign(payload, reason: reason)
        let tx = try await API.relay(RelayRequest(x: passkey.x.hex, y: passkey.y.hex, calls: calls, r: sig.r.hex, s: sig.s.hex))
        return tx.hash
    }

    func pay(shop: Shop, amount: UInt64) async throws -> String {
        let tx = try await execute(Calls.pay(shopId: shop.id.value, amount: amount),
                                   reason: "Pay \(USDC.format(amount)) USDC to \(shop.name)")
        refreshAfter(tx)
        return tx
    }

    /// Reloads balances once the relayed transaction is mined.
    private func refreshAfter(_ tx: String) {
        Task {
            _ = try? await RPC.waitForLogs(tx: tx)
            await refresh()
        }
    }

    func redeem(shop: Shop) async throws -> String {
        let tx = try await execute(Calls.redeem(shopId: shop.id.value), reason: "Redeem your stamps at \(shop.name)")
        refreshAfter(tx)
        return tx
    }

    /// Relays `registerShop`, reads the new shop id from the receipt, then saves the signed off-chain profile.
    func registerShop(profile: ShopProfile, requiredStamps: UInt64, minPurchase: UInt64) async throws -> UInt64 {
        guard let address else { throw APIError(message: "No wallet") }
        let uri = Config.apiBaseURL.appending(path: "metadata").absoluteString + "/{id}.json"
        let tx = try await execute(Calls.registerShop(payout: address, requiredStamps: requiredStamps, minPurchase: minPurchase, uri: uri),
                                   reason: "Register \(profile.name)")
        let logs = try await RPC.waitForLogs(tx: tx)
        guard let topics = logs.lazy.compactMap({ $0["topics"] as? [String] }).first(where: { $0.first == RPC.topicShopRegistered }),
              topics.count > 1, let idWord = Data(hex: topics[1]) else {
            throw APIError(message: "Shop registered, but its id was not found in the receipt")
        }
        let shopId = idWord.suffix(8).reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
        UserDefaults.standard.set(Int(shopId), forKey: "myShopId")
        try await saveProfile(shopId: shopId, profile)
        return shopId
    }

    /// Signs the EIP-191 message "Punch shop <id> profile\n<json>". The device P-256-signs the 32-byte
    /// hashMessage (CryptoKit sha256-hashes it, matching PasskeyAccount.isValidSignature).
    func saveProfile(shopId: UInt64, _ profile: ShopProfile) async throws {
        guard let passkey else { throw APIError(message: "No wallet") }
        var p = profile
        p.timestamp = Int(Date().timeIntervalSince1970)
        let enc = JSONEncoder()
        enc.outputFormatting = .sortedKeys
        let json = String(decoding: try enc.encode(p), as: UTF8.self)
        let digest = Keccak.hashMessage("Punch shop \(shopId) profile\n\(json)")
        let sig = try await passkey.sign(digest, reason: "Sign your shop profile")
        try await API.saveProfile(shopId: shopId, SignedProfile(profile: json, signature: (sig.r + sig.s).hex))
        await refresh()
    }
}

enum USDC {
    static let unit = Decimal(1_000_000)

    static func format(_ raw: UInt64) -> String {
        (Decimal(raw) / unit).formatted(.number.precision(.fractionLength(2)))
    }

    /// Parses a user-entered amount like "4.5" or "4,50" into base units (6 decimals).
    static func parse(_ text: String) -> UInt64? {
        let t = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !t.isEmpty, let d = Decimal(string: t, locale: Locale(identifier: "en_US_POSIX")), d >= 0 else { return nil }
        var scaled = d * unit, rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .plain)
        guard rounded == d * unit else { return nil }  // more than 6 decimals
        return NSDecimalNumber(decimal: rounded).uint64Value
    }
}

enum Explorer {
    static func tx(_ hash: String) -> URL { Config.explorer.appending(path: "tx/\(hash)") }
    static func address(_ addr: String) -> URL { Config.explorer.appending(path: "address/\(addr)") }
}
