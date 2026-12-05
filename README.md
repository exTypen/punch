# Punch

**One loyalty punch card for every coffee shop: pay a shop in USDC by scanning its QR code, and the same Avalanche transaction pays the shop and punches your card. The wallet is your Face ID.**

<p align="center"><img src="docs/assets/app-06-shop-qr.png" width="230"> <img src="docs/assets/app-07-pay-confirm.png" width="230"> <img src="docs/assets/app-08-pay-success.png" width="230"></p>

---

## 1. At a glance

| | |
|---|---|
| **Event** | DeFi Hackathon · 4Vision × Team1 Türkiye · 2–5 Dec 2026 · Arkhaus İstanbul |
| **Challenge / track** | Payments & Stablecoins |
| **Short description** | Every coffee shop runs its own paper card or its own app, so a customer ends up with ten half-full cards and ten apps. Punch is one native iOS app (plus a browser demo) where any shop registers in a minute, shows a QR code at the counter, and gets paid in USDC on Avalanche; the payment and the loyalty punch happen in one transaction, and a full card is redeemed on chain. The customer's wallet is a P-256 key in the iPhone's Secure Enclave, verified on C-Chain by the ACP-204 precompile, and a relayer pays the gas, so there is no seed phrase, no AVAX and no browser extension. |
| **Repository** | https://github.com/exTypen/punch |
| **Live demo** | https://punch.yasirkilinc00.workers.dev |
| **Demo video** | DEMO_VIDEO_URL |
| **Pitch deck** | N/A |
| **Network** | Avalanche Fuji (43113) |
| **L1 bonus claimed** | No |
| **Tech stack** | Solidity, Foundry, OpenZeppelin, ACP-204 secp256r1 precompile, Circle USDC, Swift/SwiftUI with CryptoKit Secure Enclave, Cloudflare Workers + D1 (Hono, viem), React + Vite |
| **Team** | [Yasir Kılınç, Berat Karaca](#14-team) |
| **Status** | Working end to end on Fuji (iOS app, relayer, contracts, web) |

## 2. Event partner technologies

**Partner(s) of this event:** Avalanche (main). DT Cloud and Boundless (supporters).

**Did you use the partner's products?** Yes: Avalanche C-Chain (Fuji), its ACP-204 secp256r1 precompile, and Circle USDC on Fuji. DT Cloud and Boundless were not needed.

**What Avalanche does in this product:** the customer's wallet is a smart account owned by a P-256 public key. Face ID unlocks the key in the iPhone's Secure Enclave, the phone signs, and the account contract verifies the signature on chain by calling Avalanche's secp256r1 precompile at `0x…0100` (ACP-204). That is what makes "the wallet is your face" possible with no seed phrase, no browser extension and no third-party wallet SDK. Payments settle in Circle USDC on C-Chain with sub-second finality, so the barista sees the payment and the punch before the cup is handed over.

**What you would lose on another EVM chain:** on a chain without a P-256 precompile, verifying a Secure Enclave signature costs a Solidity elliptic-curve library (hundreds of thousands of gas per payment) or a third-party key custodian; we call one precompile. And "paid" must mean final at the counter: C-Chain finality is under a second, with no reorg window to wait out.

| Partner | Product | What it does in your project | How central is it? |
|---|---|---|---|
| Avalanche | C-Chain (Fuji) | Hosts StampBook (USDC payments, soulbound punches, redemptions) and every customer and shop account | Core |
| Avalanche | ACP-204 secp256r1 precompile | Verifies every Face ID / Secure Enclave signature inside `PasskeyAccount.execute` and `isValidSignature` | Core |
| Avalanche | Circle USDC on Fuji | The money customers pay shops with | Core |
| Avalanche | Avalanche MCP server, Routescan explorer API | Docs and RPC lookups while building; contract verification and event history | Supporting |

**Bonus tasks attempted:** None.

## 3. Onchain deployments

### 3.1 Contracts

| Network | Contract / purpose | Address | Explorer link | Verified source |
|---|---|---|---|---|
| Avalanche Fuji | StampBook: shop registry, USDC pay, soulbound ERC-1155 punches, redeem | `0xF8250a94a7D585aF770314C6d88eaB772c017e22` | https://testnet.snowtrace.io/address/0xF8250a94a7D585aF770314C6d88eaB772c017e22 | Yes |
| Avalanche Fuji | PasskeyAccountFactory: deploys one P-256 smart account per key with CREATE2 | `0x61b8a2fF4c720F69B839b8bF6d22E0Cd0abba71c` | https://testnet.snowtrace.io/address/0x61b8a2fF4c720F69B839b8bF6d22E0Cd0abba71c | Yes |
| Avalanche Fuji | Circle USDC (not ours; the payment token) | `0x5425890298aed601595a70AB815c96711a31Bc65` | https://testnet.snowtrace.io/address/0x5425890298aed601595a70AB815c96711a31Bc65 | Yes (Circle) |

Each customer and shop gets its own `PasskeyAccount`, deployed by the factory on its first relayed transaction, so those accounts have no separate deploy transaction of their own.

### 3.2 Transactions the demo shows

All sent by the relayer for P-256 signed accounts; each one carries the account owner's secp256r1 signature, checked on chain by the precompile.

| What happens | Network | Explorer link |
|---|---|---|
| A shop owner's new passkey account is created and registers a shop (2 punches for a free item, 1 USDC minimum) | Avalanche Fuji | https://testnet.snowtrace.io/tx/0xc09573b907774f6422836363921cc0e64b20210a8c4dd18a5a434a303fcc8936 |
| A new customer receives 5 test USDC from the faucet | Avalanche Fuji | https://testnet.snowtrace.io/tx/0xd56f94badac7a1f85978cf00137c2ac1f1850e86e36ba8b5b55dbb2588fae792 |
| The customer's account is created and pays the shop 1.50 USDC; the same transaction mints punch 1 | Avalanche Fuji | https://testnet.snowtrace.io/tx/0x2f26ff5e2c8c9646f66bbdac2378274166c077f0b760e12dc68518a0db7a46d0 |
| The customer pays 1.50 USDC again; punch 2, the card is full | Avalanche Fuji | https://testnet.snowtrace.io/tx/0xe09f674e3da7758eeb610eda3ad323241400db4d3cfeb2ed027f201df7f3b691 |
| The customer redeems the full card; both punches are burned and the shop sees redemption #1 | Avalanche Fuji | https://testnet.snowtrace.io/tx/0xbd761621c7961119b5da7df9a688aa9f5db918634f88cbe7a36c7718430f924a |
| On a real iPhone: the customer scans the shop's counter QR (2.00 USDC set by the shop), confirms with Face ID (Secure Enclave key), pays shop #12 and receives a punch in the same transaction | Avalanche Fuji | https://testnet.snowtrace.io/tx/0x074199475d741e205e46766b8f25fe62e11c6b08b668afc7c4ac8c10a243af46 |

### 3.3 Own Avalanche L1

N/A: we run on C-Chain. Punch needs the public USDC liquidity and the ACP-204 precompile that C-Chain already has.

## 4. Built at the event

- **First commit of the project:** 2026-12-05 07:09 +03:00 (Istanbul), after kickoff (2026-12-02 19:00 Istanbul). The idea of a shared coffee punch card is one a team member explored before; every line of code, every contract and every deployment here was written and made at this event.
- **Open-source libraries / starter kits:** [OpenZeppelin Contracts 5.1](https://github.com/OpenZeppelin/openzeppelin-contracts) (ERC-1155, SafeERC20, Create2), [forge-std](https://github.com/foundry-rs/forge-std), [viem](https://viem.sh), [Hono](https://hono.dev), [@noble/curves](https://github.com/paulmillr/noble-curves) (tests and e2e only), [React](https://react.dev) + [Vite](https://vite.dev), [lucide-react](https://lucide.dev), [Geist](https://vercel.com/font) fonts, [XcodeGen](https://github.com/yonaskolb/XcodeGen). The iOS app uses only Apple frameworks (SwiftUI, CryptoKit, LocalAuthentication, MapKit, AVFoundation, CoreImage).
- **How you used AI:** Claude Code (Anthropic) with the Avalanche MCP server: specification, Solidity contracts and Foundry tests, the P-256 test vector and fork tests against the live precompile, the Cloudflare Worker relayer, the SwiftUI app, the landing page, the live end-to-end script, and this README. A human reviewed every step, chose the product and approved every deployment.

---

## 5. Problem

A coffee customer in Istanbul carries a stack of paper stamp cards, or one app per chain: every shop runs its own loyalty program, so most cards are never completed. Small independent shops cannot afford to build an app at all and stay on paper, which is easy to fake and impossible to measure. Paying is a separate step from earning the stamp: the barista has to remember to stamp the card, and the shop has no record of which customers come back.

Crypto payments do not fix this today: a customer would need a wallet app, a seed phrase and gas tokens before buying a coffee, and the shop would need a separate system to give the stamp.

## 6. Solution

Punch makes the payment and the punch the same transaction, and makes the wallet as simple as Face ID.

1. The shop owner opens the Punch app, switches to shop mode and registers the shop: name, location, how many punches earn a free item and the minimum purchase that counts. The rules live in `StampBook` on C-Chain.
2. At the counter the shop shows its QR code (optionally with a fixed amount).
3. The customer scans it in Punch and confirms with Face ID. The Secure Enclave signs; the relayer submits; the customer's account checks the signature with the ACP-204 precompile, pays the shop in USDC and receives one soulbound punch, all in one transaction.
4. When the card is full the customer taps Redeem: the punches are burned on chain and the shop's dashboard shows the redemption to hand over the free item.

**What makes it different:** loyalty that cannot be faked or traded (punches only come from a real payment to that shop and cannot be transferred), one card for every shop, and a crypto payment that feels like Apple Pay: no seed phrase, no gas, no extension.

**Business model:** shops pay. Free for the first 100 punches a month, then a flat 1% of punched payments, below typical card acquiring fees, collected by the relayer. The relayer's gas cost is a fraction of a cent per payment on C-Chain.

## 7. Demo

**The iOS app** (simulator captures of the real app talking to the live Fuji deployment):

| 1. Face ID wallet | 2. Shop types the amount, shows the QR | 3. Customer confirms | 4. Paid and punched |
|---|---|---|---|
| <img src="docs/assets/app-01-onboarding.png" width="200"> | <img src="docs/assets/app-06-shop-qr.png" width="200"> | <img src="docs/assets/app-07-pay-confirm.png" width="200"> | <img src="docs/assets/app-08-pay-success.png" width="200"> |

| 5. Full card | 6. Redeemed | Shop dashboard | Map of shops |
|---|---|---|---|
| <img src="docs/assets/app-09-cards-full.png" width="200"> | <img src="docs/assets/app-11-redeem-done.png" width="200"> | <img src="docs/assets/app-05-shop-dashboard.png" width="200"> | <img src="docs/assets/app-12-map.png" width="200"> |

All app screens are in [`ios/screenshots/`](ios/screenshots).

**How to try it:**
- **In the browser (2 minutes):** open https://punch.yasirkilinc00.workers.dev/try → "Create a browser wallet" (a non-extractable WebCrypto P-256 key stands in for Face ID) → you get 5 test USDC → open your own shop → type an amount at the counter, a QR appears → "Scan this QR as the customer" → Pay → the punch lands, with the Snowtrace link → repeat until the card is full → Redeem.
- **On the live landing page:** the "Live network" section reads every payment and redemption straight from Fuji with explorer links.
- **On an iPhone:** build `ios/` with Xcode (section 11). No wallet or faucet needed: the app creates the key and asks the faucet for 5 test USDC.

## 8. Architecture

```mermaid
flowchart LR
    Customer([Customer, Face ID]) --> App[Punch iOS app<br/>Secure Enclave P-256 key]
    Shop([Shop owner]) --> App
    Judge([Judge]) --> Web[Web app + /try<br/>WebCrypto P-256 key]
    App -- signed calls --> API[Relayer API<br/>Cloudflare Worker + D1]
    Web -- signed calls --> API
    API -- createAndExecute, pays gas --> Factory[(PasskeyAccountFactory)]
    Factory --> Account[(PasskeyAccount<br/>per P-256 key)]
    Account -- verify signature --> P256[[ACP-204 secp256r1<br/>precompile 0x0100]]
    Account -- approve + pay / redeem --> StampBook[(StampBook<br/>ERC-1155 punches)]
    StampBook -- USDC --> USDC[(Circle USDC)]
    API -- event history --> Routescan[Routescan logs API]
    Web -- reads --> StampBook
```

**Components**

| Component | Responsibility | Tech |
|---|---|---|
| `contracts/src/StampBook.sol` | Shop registry; `pay` moves USDC from customer to shop and mints one soulbound punch if the amount reaches the shop's minimum; `redeem` burns a full card; no admin, never holds USDC | Solidity 0.8.24, OpenZeppelin ERC-1155, SafeERC20 |
| `contracts/src/PasskeyAccount.sol` | Smart account owned by a P-256 key; `execute` checks the signature over `sha256(abi.encode(chainId, account, nonce, calls))` with the precompile, rejects high-s, bumps the nonce; EIP-1271 for signed shop profiles | Solidity, ACP-204 precompile |
| `contracts/src/PasskeyAccountFactory.sol` | CREATE2 accounts (address known before deployment), `createAndExecute` for the first transaction | Solidity, OpenZeppelin Create2 |
| `backend/` | Relayer (strict call allowlist, simulation before sending, per-account rate limit, nonce serialization in a Durable Object), faucet, shop profiles, account history, ERC-1155 metadata | Cloudflare Workers, D1, Hono, viem |
| `ios/` | Customer and shop app: Secure Enclave key behind Face ID, QR scan and counter QR, punch cards, map, redeem, shop dashboard | Swift 6, SwiftUI, CryptoKit, MapKit, AVFoundation |
| `web/` | Landing page with live Fuji activity, and a browser demo that signs like the app | React, Vite, viem, WebCrypto |

**Key flows:** when the customer confirms a payment, the app builds two calls (`USDC.approve(StampBook, amount)`, `StampBook.pay(shopId, amount)`), reads the account's nonce, signs `abi.encode(43113, account, nonce, calls)` in the Secure Enclave (CryptoKit hashes it with SHA-256) and normalizes s to the low half. The relayer checks the calls against its allowlist, simulates `factory.createAndExecute(x, y, calls, r, s)` and sends it. On chain the factory deploys the account if needed, the account verifies the signature with the precompile, increments its nonce and runs both calls; `StampBook.pay` transfers USDC straight to the shop's payout address and mints punch `shopId` to the account.

**Design decisions:**
- *Secure Enclave key + ACP-204 instead of a wallet SDK:* the private key never leaves the phone, Face ID is the confirmation, and on-chain verification is one precompile call. No vendor holds keys.
- *Soulbound ERC-1155 punches:* ERC-1155 gives one token id per shop and shows up in wallets and explorers; transfers are disabled so a punch can only be earned by paying, never bought.
- *Gas-free through a constrained relayer:* the relayer can only submit calls the account owner signed, and only to an allowlist (USDC approve to StampBook, pay, redeem, register/update shop). It cannot move anyone's money on its own.

### 8.1 Security and risks

| Risk | Applies? | How it is handled | Test |
|---|---|---|---|
| Reentrancy | Yes (USDC transfer, ERC-1155 mint callback) | `pay` transfers with SafeERC20 then mints; `redeem` burns before emitting; StampBook holds no funds; the account increments its nonce before running calls | `StampBook.t.sol` pay/redeem paths, `PasskeyAccount.t.sol` replay |
| Signature forgery / replay / malleability | Yes (core) | Digest binds chainId, account address, nonce and the exact calls; high-s signatures rejected; signature checked by the ACP-204 precompile | `PasskeyAccount.t.sol` (wrong signer, replay, high-s, wrong chainId, revert bubbling); `Fork.t.sol` against the live Fuji precompile with a real P-256 vector; live e2e (forged signature refused) |
| Oracle manipulation / stale prices | N/A | No price oracle: payments are in USDC at face value | — |
| Liquidation / insolvency / bad debt | N/A | No lending; StampBook never holds USDC (it moves straight from customer to shop) | `StampBook.t.sol` balance assertions |
| Access control (admin, upgrade, pause) | Yes | No admin, no upgrade, no pause, no withdrawal function. Only a shop's owner can update its rules or payout. Accounts only act on their owner's signature | `StampBook.t.sol` owner-only tests |
| Relayer abuse | Yes | Relayer only submits owner-signed calls from an allowlist, simulates first, rate-limits per account; faucet once per account and capped per day | backend `bun test` (allowlist, rate limit); live e2e (`USDC.transfer` refused, second faucet refused) |
| Loyalty fraud (buying or moving punches) | Yes | Punches are non-transferable (only mint on a qualifying payment, burn on redeem); below-minimum payments earn nothing | `StampBook.t.sol` transfer and batch-transfer revert, below-minimum test; live e2e |
| Decimals and rounding | Yes | USDC 6 decimals used as integers end to end; amounts parsed in base units in the app and the web | `StampBook.t.sol`, iOS `USDC.parse` unit tests |
| Front-running / MEV | Low | A front-runner cannot use a signature for anything other than its signed calls; the nonce makes it single-use | `PasskeyAccount.t.sol` replay |
| First-depositor / share inflation (vaults) | N/A | No vault or shares | — |

**Static analysis:** `slither .` (0.11, lib/test/script filtered): 7 informational results, none exploitable: arbitrary call and calls in a loop in `PasskeyAccount.execute` (by design: the owner-signed batch), low-level call to the precompile, inline assembly to bubble revert data, long literals (the P-256 half order).

## 9. Tech stack

| Layer | Technology | Why this choice |
|---|---|---|
| Contracts | Solidity 0.8.24, Foundry, OpenZeppelin 5.1 | Standard, audited building blocks; fork tests against the real Fuji precompile |
| Frontend | Native iOS (Swift 6, SwiftUI) and React + Vite web | Secure Enclave and Face ID need a native app; the web shows the network live and lets judges try the flow |
| Backend / indexing | Cloudflare Workers, D1, Durable Objects, Hono, viem; Routescan logs API | Always-on relayer with no server to run; Durable Object serializes the relayer's nonce; Routescan for full event history |
| Oracles / data | N/A | No prices needed: USDC at face value |
| AI / ML | N/A | The product has no AI component |
| Blockchain | Avalanche Fuji C-Chain, ACP-204 precompile, Circle USDC | P-256 verification in one call, sub-second finality, real stablecoin |

## 10. AI and agents

N/A: the product has no AI component. (AI was used to build it; see section 4.)

## 11. Getting started

**Prerequisites:** Foundry, Bun 1.2+ (or Node.js 22+), a Cloudflare account for the Worker, Xcode 16+ and XcodeGen for the iOS app, and Fuji test AVAX from https://build.avax.network/console/primary-network/faucet plus test USDC from https://faucet.circle.com for the relayer key.

```bash
git clone https://github.com/exTypen/punch.git
cd punch
cp .env.example .env            # add your own Fuji-only key

# contracts
cd contracts && forge build && forge test     # SKIP_FORK=true to skip the live-precompile tests
forge script script/Deploy.s.sol --rpc-url $FUJI_RPC_URL --broadcast

# relayer API (Cloudflare Worker)
cd ../backend && bun install && bun test
npx wrangler secret put RELAYER_PRIVATE_KEY && npx wrangler secret put FAUCET_PRIVATE_KEY
bun run deploy
API=https://<your-worker>.workers.dev bun scripts/e2e.ts   # live end-to-end check on Fuji

# web
cd ../web && npm install && VITE_API_URL=https://<your-worker>.workers.dev npm run build

# iOS
cd ../ios && xcodegen && open Punch.xcodeproj
```

**Environment variables:**

| Variable | Required | What it is for |
|---|---|---|
| `FUJI_RPC_URL` | Yes | Fuji RPC endpoint for Foundry |
| `PRIVATE_KEY` | Only to deploy | Fuji-only deployer key |
| `USDC_ADDRESS` | Yes | Circle USDC on Fuji, passed to the StampBook constructor |
| `RELAYER_PRIVATE_KEY` | Worker secret | Key that pays gas for relayed transactions |
| `FAUCET_PRIVATE_KEY` | Worker secret | Key that holds test USDC for new accounts |
| `RPC_URL`, `STAMPBOOK_ADDRESS`, `FACTORY_ADDRESS`, `USDC_ADDRESS`, `DEPLOY_BLOCK` | Yes (in `backend/wrangler.toml`) | Worker configuration |
| `VITE_API_URL` | Yes (web build) | URL of the relayer API |

**Tests:**
- `cd contracts && forge test`: 47 tests. StampBook (26): register, update, pay above/below minimum, unknown shop, missing allowance, zero amount, redeem exact and short, soulbound transfer reverts, owner-only rules. PasskeyAccount (16): valid signature, wrong signer, replay, high-s, wrong chain, call revert bubbling, EIP-1271, factory address prediction. Fork (5): the real ACP-204 precompile on Fuji with a fixed P-256 vector.
- `cd backend && bun test`: 15 tests for the relay allowlist, rate limiting, env loading and ABI parity with the contracts.
- `cd backend && API=… bun scripts/e2e.ts`: 10 live checks on Fuji (register, faucet, pay twice, redeem, EIP-1271 profile, tampered signature, below-minimum payment, allowlist refusal, forged signature, faucet repeat).
- iOS: `xcodebuild test -scheme Punch` runs 16 unit tests: ABI encoding, the signing digest checked against the contract's, low-s normalization, EIP-191, QR pay URLs, relay JSON and USDC amount parsing.

## 12. Project structure

```text
.
├── contracts/        StampBook, PasskeyAccount, factory, Foundry tests, deploy script, ABIs
├── backend/          relayer API on Cloudflare Workers (src/), D1 migrations, live e2e script
├── ios/              SwiftUI app (Punch/), unit tests, XcodeGen project.yml, screenshots
├── web/              landing page and browser demo (React + Vite)
├── docs/             spec, submission checklist, README images
├── deployments.json  deployed addresses and transactions
└── hackathon.json    facts for the jury and the judge tool
```

## 13. What works, what does not

| Feature | Status | Notes |
|---|---|---|
| Passkey wallet (Secure Enclave + Face ID, ACP-204 verification) | ✅ Working | On device; the simulator uses a software P-256 key |
| Gas-free transactions through the relayer | ✅ Working | Relayer pays AVAX; allowlist and rate limit enforced |
| Shop registration and signed shop profile | ✅ Working | Rules on chain, profile off chain signed by the shop's account (EIP-1271) |
| QR pay: USDC to the shop and a punch in one transaction | ✅ Working | Counter QR with optional fixed amount; deep link `punch://pay?...` |
| Redeem a full card | ✅ Working | Punches burned on chain; shown on the shop dashboard |
| Test USDC faucet for new users | ✅ Working | 5 test USDC once per account; Fuji only |
| Browser demo (`/try`) | ✅ Working | WebCrypto P-256 key instead of Face ID |
| Live activity on the landing page | ✅ Working | Read from Fuji and Routescan |
| Demo shops | 🧪 Mocked | Shops in the directory are created by the team and test runs; no real coffee shop has joined yet |

**Known limitations:** the relayer and faucet are run by the team (users depend on it for gas, but it cannot move funds without their signature); Fuji test USDC, not mainnet; a lost phone means a lost key (no recovery yet; iCloud-synced passkeys or a second device key are next); the shop directory has no moderation.

**Next steps:** pilot with three independent coffee shops in Kadıköy, add account recovery with a second key and a TL on-ramp partner. We need a mainnet relayer budget and one payments partner for TL.

## 14. Team

| Name | Role in this project | GitHub | Contact (X / LinkedIn) |
|---|---|---|---|
| Yasir Kılınç | Developer | [exTypen](https://github.com/exTypen) | [X](https://x.com/exTypenn) · [LinkedIn](https://www.linkedin.com/in/yasir-k%C4%B1l%C4%B1n%C3%A7-94316115b/) |
| Berat Karaca | Product | N/A (no GitHub account) | [X](https://x.com/caesar0sum) · [LinkedIn](https://www.linkedin.com/in/mustafaberatkaraca/) |

**After the hackathon:** yes, we plan to keep building and to run a pilot with coffee shops in Istanbul, part time at first.

## 15. Anything else

**Answers to the questions judges usually ask**

1. *What is real and what is mocked?* Real: the contracts, Circle test USDC, the P-256 signatures verified by the ACP-204 precompile, the relayer, the faucet, the app on real iPhones and every transaction linked above. Mocked: the shops are ours, not real cafés yet.
2. *Biggest security risk?* A forged or replayed signature moving a customer's USDC. The digest binds chain, account, nonce and calls, high-s is rejected, the precompile verifies, and the relayer only submits allowlisted, owner-signed calls; all tested, including live on Fuji.
3. *Who uses it first?* Independent coffee shops that today use paper stamp cards, and their regulars who carry ten cards.
4. *Why Avalanche?* The ACP-204 precompile makes a Face ID wallet a single on-chain call, and C-Chain's sub-second finality means "paid" is final at the counter.
5. *Why your own L1?* We do not use one; C-Chain has the precompile and the USDC.
6. *How does it make money?* Shops pay 1% of punched payments after a free tier.
7. *What existed before kickoff?* Only the idea of a shared coffee punch card; all code, contracts and deployments are from this week.
8. *Will you keep building?* Yes, part time, starting with a café pilot.
9. *Next 3 months?* Three-shop pilot, key recovery, a TL on-ramp partner.

## 16. License

MIT, see [LICENSE](LICENSE).

---

<sub>Built at the DeFi Hackathon by 4Vision × Team1 Türkiye. Started from the DeFi Hackathon template, based on the <a href="https://github.com/Team1-Turkiye/hackathon-template">Team1 Türkiye hackathon template</a>.</sub>
