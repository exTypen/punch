# Punch: build spec

One stamp card for every coffee shop. Shops issue on-chain loyalty stamps (ERC-1155, one token id per shop). A customer pays a shop in USDC by scanning its QR code; the same transaction pays the shop and mints one stamp to the customer. When a customer has the shop's required number of stamps, they redeem them (burned on chain) for a free item.

Chain: Avalanche Fuji C-Chain (chainId 43113). Money: real Circle USDC on Fuji, `0x5425890298aed601595a70AB815c96711a31Bc65` (verify with the Avalanche MCP / explorer before use).

## Wallet: passkey account on C-Chain (ACP-204)
- The iOS app creates a P-256 key in the Secure Enclave (Face ID protected). On the simulator, where there is no Secure Enclave, it falls back to a software P-256 key in the Keychain. No seed phrase, no third-party wallet SDK.
- The customer's on-chain account is a minimal smart account (`PasskeyAccount`) whose owner is that P-256 public key `(x, y)`. Address is deterministic (CREATE2 from the factory, salt = keccak256(x, y)), so the app knows its address before deployment.
- Signatures are verified on chain with the secp256r1 precompile at `0x0000000000000000000000000000000000000100` (ACP-204, active on C-Chain). Input: `hash(32) | r(32) | s(32) | x(32) | y(32)`; output 32 bytes `...01` on success, empty on failure.
- The app signs `sha256(abi.encode(chainId, account, nonce, calls))` with CryptoKit (`signature(for:)` hashes the message with SHA-256, so the app signs the abi-encoded bytes and the contract checks the sha256 of the same bytes). Normalize s to low-s on the device and reject high-s on chain.
- Gas: the backend relayer submits `execute(calls, r, s)` and pays AVAX gas. The user never holds AVAX. The account is deployed lazily by the factory on the first relayed call.

## Contracts (Foundry, `contracts/`)
1. `StampBook` (ERC-1155, OpenZeppelin):
   - `registerShop(address payout, uint32 requiredStamps, uint256 minPurchase, string uri) returns (uint256 shopId)`: anyone may register; caller becomes the shop owner. `requiredStamps` 1..50.
   - `updateShop(...)` owner only; `setPayout` owner only.
   - `pay(uint256 shopId, uint256 amount)`: pulls `amount` USDC from `msg.sender` to the shop's payout address with SafeERC20; if `amount >= minPurchase`, mints 1 stamp of id `shopId` to `msg.sender`. Emits `Paid(shopId, customer, amount, stamped)`.
   - `redeem(uint256 shopId)`: burns `requiredStamps` of `shopId` from `msg.sender`; emits `Redeemed(shopId, customer, redemptionId)`. The shop sees it in its app and hands over the free item.
   - Punches are non-transferable ERC-1155 tokens (only mint and burn); a punch must be earned by buying. `uri(id)` returns the per-shop metadata URI.
   - No admin, no withdrawal path, contract never holds USDC.
2. `PasskeyAccount`: `owner = (x, y)`, `nonce`, `execute(Call[] calls, bytes32 r, bytes32 s)`; reverts on bad signature, high s, or failed call. Implements `onERC1155Received` / batch so it can hold stamps. Implements EIP-1271 `isValidSignature` with the same check.
3. `PasskeyAccountFactory`: `getAddress(x, y)`, `createAccount(x, y)` (idempotent), `createAndExecute(x, y, calls, r, s)`.

Tests (forge): every fund path including failure paths: pay below/above minPurchase, pay to unknown shop, insufficient allowance, redeem with too few stamps, redeem exact, owner-only updates, payout change, account replay (same nonce), wrong signer, high-s rejection, wrong chainId, call revert bubbling, factory address prediction, precompile verification with a real P-256 test vector (use `vm.etch` of a mock only if the local EVM lacks the precompile; prefer running against a Fuji fork with `--fork-url` for the real precompile, and keep one test that uses a fixed known-good vector).

## Backend (`backend/`, TypeScript on Bun)
- HTTP API (Hono or Express, keep it small) + SQLite (`bun:sqlite`) for off-chain shop profile data: name, description, logo URL, latitude/longitude, address text. On-chain data (payout, requiredStamps, minPurchase) is read from the contract, never duplicated as truth.
- Endpoints:
  - `GET /shops`, `GET /shops/:id` (profile + on-chain fields)
  - `POST /shops/:id/profile` (signed by the shop owner's passkey account via EIP-1271, or by the owner EOA)
  - `POST /relay` body `{x, y, calls, r, s}`: validate the calls against an allowlist (only USDC.approve to StampBook, StampBook.pay / redeem / registerShop / updateShop, stamp transfers), simulate, then send via the factory with the relayer key; return tx hash. Rate-limit per account.
  - `GET /accounts/:address` USDC balance, stamp balances per shop, recent Paid/Redeemed events (read from chain logs).
  - `GET /metadata/:id.json` ERC-1155 metadata for each shop.
  - `POST /faucet` drips a small amount of test USDC to a new account (capped per account and per day), funded from a Fuji-only key.
- Config via env: `RPC_URL`, `RELAYER_PRIVATE_KEY`, `FAUCET_PRIVATE_KEY`, `STAMPBOOK_ADDRESS`, `FACTORY_ADDRESS`, `USDC_ADDRESS`, `PORT`. Dummy values in `.env.example`. Never commit secrets.

## iOS app (`ios/`, Swift 6, SwiftUI, iOS 17+, XcodeGen `project.yml`)
No third-party wallet SDK. Use CryptoKit (Secure Enclave), MapKit, AVFoundation (QR scan), CoreImage (QR generation). Minimal dependencies; if an EVM library is needed for ABI encoding, prefer writing the few encoders by hand (address, uint256, bytes32, dynamic bytes, tuple array) with unit tests.
Screens (customer side, tab bar):
1. **Onboarding:** "Create wallet with Face ID" → key created, address shown, faucet requested.
2. **Home / Cards:** a stamp card per shop the user has stamps at: shop logo, name, N of M stamp slots filled, "Redeem" button when full; USDC balance on top.
3. **Map:** shops on a map (MapKit), tap → shop detail.
4. **Shop detail:** description, stamp progress, "Pay here" (opens scanner or amount entry), recent activity.
5. **Scan:** camera scans a shop QR (`punch://pay?shop=<id>&amount=<usdc units>` or amount entered by user) → **Payment confirmation** sheet: shop, amount, "+1 stamp" → Face ID → relayed `approve + pay` in one `execute` → success screen with stamp animation and Snowtrace link.
6. **Profile:** address (copy), USDC balance, history (pays, stamps, redemptions) with explorer links, switch to shop mode.
Shop side (same app, "Shop mode"):
7. **Register shop:** name, description, logo (URL or photo), location pin, required stamps, minimum purchase → `registerShop` relayed + profile saved.
8. **Shop dashboard:** QR code to show at the counter (optionally with a fixed amount), today's payments and stamps, redemptions to hand over.
Design: clean, warm, coffee-toned; large tap targets; works in light and dark mode.

## Web (`web/`, later)
Live deployed frontend required by the rules: landing page + live shop list and on-chain activity + a browser demo of the pay-and-stamp flow. Built after the core works.
