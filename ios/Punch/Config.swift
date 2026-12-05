import Foundation

/// Every network endpoint and contract address the app talks to lives here.
/// For local runs, `apiBaseURL` and `rpcURL` can be overridden with launch
/// arguments, e.g. `-apiBaseURL http://localhost:8787`.
enum Config {
    /// Backend API (`backend/`, Cloudflare Worker).
    static var apiBaseURL: URL {
        URL(string: UserDefaults.standard.string(forKey: "apiBaseURL") ?? "https://punch-api.yasirkilinc00.workers.dev")!
    }

    /// Fuji C-Chain public RPC, used for read-only `eth_call` (account address, nonce).
    static var rpcURL: URL {
        URL(string: UserDefaults.standard.string(forKey: "rpcURL") ?? "https://api.avax-test.network/ext/bc/C/rpc")!
    }

    static let chainId: UInt64 = 43113
    static let explorer = URL(string: "https://testnet.snowtrace.io")!
    /// Etherscan-compatible log API (Routescan, behind Snowtrace). The public Fuji RPC caps
    /// eth_getLogs at 100 blocks, so the shop dashboard reads its event history from here.
    static let logsAPI = URL(string: "https://api.routescan.io/v2/network/testnet/evm/43113/etherscan/api")!

    /// Circle USDC on Fuji (6 decimals).
    static let usdc = "0x5425890298aed601595a70AB815c96711a31Bc65"
    /// StampBook (ERC-1155 punches) on Fuji.
    static let stampBook = "0xF8250a94a7D585aF770314C6d88eaB772c017e22"
    /// PasskeyAccountFactory on Fuji.
    static let factory = "0x61b8a2fF4c720F69B839b8bF6d22E0Cd0abba71c"

    static let usdcDecimals = 6
}
