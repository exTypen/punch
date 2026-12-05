# Submission checklist: DeFi Hackathon (4Vision × Team1 Türkiye)

Everything a team must deliver or satisfy, deduplicated from the hackathon site, the template and `scripts/check-submission.mjs`. Compiled on 2026-12-05 from the live site. Dates and rules may change: re-read [HACKATHON.md][H] before submitting.

**HUMAN** marks items only a person on the team can do. Everything else an agent can prepare, but a human approves it.

## Sources

Each item cites one of these:

| Key | URL |
|---|---|
| H | https://avax-defi-hackathon.vercel.app/HACKATHON.md |
| SITE | https://avax-defi-hackathon.vercel.app/ (content in https://avax-defi-hackathon.vercel.app/config.js) |
| AG | https://avax-defi-hackathon.vercel.app/AGENTS.md (= template `AGENTS.md`) |
| LLMS | https://avax-defi-hackathon.vercel.app/llms.txt |
| TR | https://avax-defi-hackathon.vercel.app/template/README.md |
| PG | https://avax-defi-hackathon.vercel.app/template/docs/PARTICIPANT_GUIDE.md (= `docs/PARTICIPANT_GUIDE.md`) |
| SCH | https://avax-defi-hackathon.vercel.app/template/hackathon.schema.json (= `hackathon.schema.json`) |
| EX | https://avax-defi-hackathon.vercel.app/template/docs/example.hackathon.json and https://avax-defi-hackathon.vercel.app/template/docs/EXAMPLE_README.md |
| CHK | https://avax-defi-hackathon.vercel.app/template/scripts/check-submission.mjs (= `scripts/check-submission.mjs`) |
| WF | https://avax-defi-hackathon.vercel.app/template/.github/workflows/submission-check.yml |
| PR | https://avax-defi-hackathon.vercel.app/prompts/README.md (one prompt per track, e.g. https://avax-defi-hackathon.vercel.app/prompts/lending.md) |

The local copies in this repo of PG, SCH, CHK and the EX files are byte-identical to the live template files (checked 2026-12-05).

## 1. Deadlines and timeline

Istanbul is UTC+3. All UTC timestamps are from H (Facts) and SITE `schedule`.

| When (UTC) | When (Istanbul) | What | Source |
|---|---|---|---|
| 2026-12-02T16:00:00Z | Wed 2 Dec 19:00 | Online kickoff. Development starts. Submission dashboard link shared here. Nothing committed or deployed before this counts. | H Facts, Q-001 |
| evening of 2026-12-04 | evening of 4 Dec | Feature freeze target: README section 8.1 risk table filled in. | H Procedure 2 |
| 2026-12-05T08:00:00Z | Sat 5 Dec 11:00 | In-person day starts at Arkhaus İstanbul (opening and briefing). | H Facts, SITE program |
| 2026-12-05T08:45:00Z | 11:45 | Building and mentor sessions. | SITE program |
| **2026-12-05T13:00:00Z** | **16:00** | Run `node scripts/check-submission.mjs`, fix every ✗, hand the human the submission block. | H Procedure 6 |
| **2026-12-05T13:30:00Z** | **16:30** | **Submissions close.** The human submits the fork link on the dashboard before this. The checker also uses this as its deadline. | H Facts, CHK `DEADLINE` |
| 2026-12-05T13:30:00Z to 15:00:00Z | 16:30 to 18:00 | Judging: demo video plus 2 minutes of questions per team. | H Facts, SITE program |
| 2026-12-05T15:00:00Z | 18:00 | Winners final. | H Facts |
| 2026-12-05T15:30:00Z (evening) | evening | Winners announced on the 4Vision Live stage. | SITE program |

- [ ] Repo stays public, live demo stays up, L1 RPC (if any) stays reachable **until results are announced** (evening of 5 Dec). (H Q-012, Q-013; TR 3.3; SCH `l1.rpcUrl`)

## 2. Eligibility and people (HUMAN)

- [ ] **HUMAN**: every team member applied individually through the 4Vision form https://4visiontalks.com/etkinlikler/hackathon. A Luma registration is not an application. (H Start here 1; SITE faq, cta; PG)
- [ ] Team of 1 to 3 people. (H Facts; SCH `team` maxItems 3; CHK)
- [ ] One submission per project. Do not submit a second time; if a submission has a mistake, **HUMAN** contacts the organizers before 13:30Z. (H Facts, Q-016)
- [ ] **HUMAN**: team is at Arkhaus İstanbul (Terrace Fulya Center 2, Hakkı Yeten Cad. No: 13, Kat 18, Teşvikiye, Şişli) on 5 Dec for judging and questions. (H Facts, Start here 6)
- [ ] **HUMAN** decides (agent must not guess or invent): project name, one-liner, members with GitHub handles and roles, problem and first user, track ids, network, what is mocked, AI tools used, public repo, demo video, live demo URL, dashboard description text. (H What the human decides)

## 3. Repository rules

- [ ] Repo is a **Fork** (not "Use this template") of https://github.com/Zireaelst/defi-hackathon-template; the fork is how the jury links the project to the event. Renaming the fork is fine. (H Q-003, Procedure 1; TR header; PG)
- [ ] Oldest project commit is after 2026-12-02T16:00:00Z. No pre-kickoff code, no existing project. An earlier idea is fine. (H Q-001, Q-002)
- [ ] Commit small and often; the judge tool reads the history. Checker warns below 5 commits since kickoff. (H Procedure 2; PG; CHK)
- [ ] Never rewrite history or force-push. (AG rule 6; H Never without confirmation)
- [ ] **HUMAN**: make the repo public (from submission until results are announced). (H Q-013; PG rule 5)
- [ ] Any license; template ships MIT. README section 16 names it. (H Q-013; TR 16)
- [ ] No secrets committed: no `.env`, private keys, seed phrases, API keys. `.env` is gitignored; `.env.example` holds dummy values for every variable. Use a fresh Fuji-only deployer key. A leaked key must be rotated even after deletion. (H; AG rules 8-9; PG Secrets)
- [ ] Template files stay in place: `README.md`, `hackathon.json`, `hackathon.schema.json`, `AGENTS.md`, `scripts/check-submission.mjs`, MCP configs, `.env.example`. (H Procedure 1)
- [ ] Optional: enable GitHub Actions on the fork so the check runs on every push (Actions tab, "I understand my workflows..."). (WF; PG)
- [ ] Open-source libraries and starter kits are allowed but listed in README section 4. AI use is unlimited but declared. (H Q-004)

## 4. Onchain: deploy, verify, record

- [ ] Contracts deployed on Avalanche: Fuji (43113) is enough, C-Chain mainnet (43114) optional, or own L1. Every deployment after kickoff. (H Q-005, Q-002)
- [ ] Every contract's source **verified** on the explorer (Routescan/Snowtrace). Fuji command: `forge verify-contract <ADDRESS> src/X.sol:X --chain-id 43113 --verifier-url 'https://api.routescan.io/v2/network/testnet/evm/43113/etherscan' --etherscan-api-key verifyContract`. (H Procedure 2-3; AG rule 3)
- [ ] Every contract in **both** README section 3.1 and `hackathon.json` → `deployments` with `chainId`, `address`, `deployTx`. (H Procedure 3; AG rule 3)
- [ ] Every transaction the demo shows in **both** README section 3.2 and `hackathon.json` → `demoTransactions`. They must have succeeded and happened after kickoff. (H Procedure 3; AG rule 4; CHK)
- [ ] Prices from Chainlink or Pyth, never a spot DEX price as an oracle. (H Procedure 2; PR trading)
- [ ] Every code path that moves funds has a test, including the failure path. (H Procedure 2; AG rule 7)
- [ ] On Fuji, check which protocols/feeds actually exist on testnet before designing around them; if mainnet-only, mock it, declare it, keep the interface identical. (H Partner notes)
- [ ] Proxies/factories: if `deployTx` created a different address, explain it in the README (checker warns). (H Check results; CHK)

## 5. README.md (template structure; never remove, rename or renumber sections)

General (TR header; H Procedure 4; AG rule 1):

- [ ] Every `TODO` replaced with real content. Any `TODO` text outside HTML comments **fails** the check. Sections that do not apply: `N/A` plus one line why.
- [ ] Delete the template's top comment block and the `> [!IMPORTANT] **Participant?** Fork this repo...` notice (checker fails on the notice).
- [ ] No marketing; written for a machine and a human. "The jury reads this README first and often only this README."
- [ ] Only true claims: no invented links, addresses, hashes, metrics or test results. (AG rule 2)

Section by section:

- [ ] **Title + one sentence**: what it does and for whom. (TR)
- [ ] **1. At a glance** table, every row filled with full URLs: Event, Challenge/track, Short description (2-3 sentences), **Repository** (link), **Live demo** (link), **Demo video** (link, ≤2.5 min), Pitch deck (link or N/A), Network (Fuji 43113 / C-Chain 43114 / L1 name+ID), L1 bonus claimed (Yes/No), Tech stack, Team, Status (Working end to end / Partially working / Prototype with mocked parts). Checker fails if the Repository, Live demo or Demo video row is missing or has no `http(s)://` link. (TR 1; CHK; PG)
- [ ] **2. Event partner technologies** (Avalanche Integration 20%): used partner products yes/no; "What Avalanche does in this product" (the feature, not "deployed on Avalanche"); "What you would lose on another EVM chain"; partner table with product, role and centrality (Core/Supporting/Minor); DT Cloud / Boundless rows if used; "Bonus tasks attempted". Name the track hints you lean on. Heading `## 2. Event partner technologies` must exist. (TR 2; AG rule 5; H Tracks; CHK)
- [ ] **3. Onchain deployments**: 3.1 contracts (network, purpose, address, explorer link, verified Yes/No); 3.2 demo transactions (what happens, network, explorer link); 3.3 own L1 table or "N/A: we run on C-Chain." Heading `## 3. Onchain deployments` must exist. (TR 3; CHK)
- [ ] **4. Built at the event**: first commit date and time with timezone (after kickoff); open-source libraries/starter kits with links (or None); "How you used AI": tools and what for. (TR 4; H Q-004; AG rule 6)
- [ ] **5. Problem**: who has it, how they handle it today, why that falls short; one concrete scenario. (TR 5)
- [ ] **6. Solution**: user path step by step; what makes it different; **business model** (who pays, for what, how much). (TR 6)
- [ ] **7. Demo**: screenshots of key screens (in `docs/assets/`); "How to try it": "do X - see Y" steps a judge finishes in **under two minutes**, plus test wallet / faucet link / sample input. No secrets. (TR 7; H Procedure 4)
- [ ] **8. Architecture**: Mermaid diagram of the real components and data flow; components table; key flows; design decisions. Kept in sync with code. (TR 8; AG rule 8)
- [ ] **8.1 Security and risks** (part of 25%): rows for reentrancy, oracle manipulation/stale prices, liquidation/insolvency/bad debt, access control (admin/upgrade/pause), decimals and rounding, front-running/MEV, first-depositor/share inflation; each with Applies?, how handled, covering test. "N/A + reason" is valid, an empty row is not. Static analysis line (e.g. `slither .` results or "Not run"). Heading `### 8.1 Security and risks` must exist. Due by feature freeze (evening 4 Dec). (TR 8.1; H Procedure 2; CHK)
- [ ] **9. Tech stack** table with "why this choice" per layer. (TR 9; AG rule 8)
- [ ] **10. AI and agents**: model/provider, what the AI decides alone, tools/onchain actions and limits, agent loop, guardrails; or N/A. (TR 10)
- [ ] **11. Getting started**: prerequisites with versions and the Fuji faucet; clone/install/run commands; environment variables table (names only, matching `.env.example`); how to run tests and what they cover. (TR 11; AG rule 8)
- [ ] **12. Project structure** tree. (TR 12)
- [ ] **13. What works, what does not**: feature table with ✅ Working / 🟡 Partial / 🧪 Mocked / ❌ Not started; known limitations; next steps (3 months and what you need). Every mock listed here. Heading `## 13. What works, what does not` must exist. (TR 13; H Q-011; CHK)
- [ ] **14. Team**: name, role, GitHub, contact (X/LinkedIn); "After the hackathon": will you keep building, how much time. (TR 14)
- [ ] **15. Anything else**: put one-or-two-sentence answers to the judge questions (section 9 below) here or in `QA.md`. (TR 15; H Procedure 6)
- [ ] **16. License**. (TR 16)

## 6. hackathon.json (repo root)

Schema: SCH. Example: EX. Never write untrue values to make a check pass. (H Submission manifest)

| Field | Requirement | Checked by CHK? |
|---|---|---|
| `event` | exactly `"defi-hackathon-2026-12"` | no (schema only) |
| `project.name` | 2-80 chars, no `TODO` | fails if empty/TODO |
| `project.oneLiner` | 20-200 chars | fails if < 20 |
| `project.tracks` | ≥1, unique, from `trading`, `lending`, `payments`, `infra`, `rwa`, `tokenization` | fails on unknown id |
| `team[]` | 1-3 objects, each `name`, `github`, `role` | fails outside 1-3 |
| `links.repository` | URL of the public fork | fails if not a URL |
| `links.demoVideo` | public URL, ≤ 2.5 min | fails if not a URL |
| `links.liveDemo` | public deployed frontend; no localhost, 127.0.0.1, ngrok, trycloudflare, loca.lt | fails; also fetched, must return HTTP 2xx |
| `links.pitchDeck` | optional | no |
| `network` | `fuji`, `c-chain` or `l1` | fails otherwise |
| `l1Bonus` | `true` only when all of Q-009 holds | triggers L1 checks |
| `l1` | `null`, or `name`, `chainId` (int), `rpcUrl`, `explorer`, `gasToken`, `whyNotCChain` (≥ 40 chars) | fails on missing field if `l1Bonus`; warns if reason < 40 |
| `deployments[]` | ≥1; each `name`, `role`, `chainId` (int), `address` (0x+40 hex), `deployTx` (0x+64 hex, required), `verified` (bool) | yes, see section 7 |
| `demoTransactions[]` | each `what`, `chainId` (int), `txHash` (0x+64 hex) | warns if empty; each checked onchain |
| `mocked` | array of strings, every mocked part; `[]` if none | fails if not an array |
| `aiTools` | string: tools and what for, or `"None"`; no `TODO` | fails if empty/TODO |
| (forbidden) `priorWork`, `deployments[].preExisting` | must not exist | fails if present |

Source for all rows: H Submission manifest, SCH, CHK `checkManifest`.

## 7. What `scripts/check-submission.mjs` checks

Run `node scripts/check-submission.mjs` (human report) or `--json` (judge-tool format; `--offline` skips network). Node 18+, no deps. Exit 0 = ready; any ✗ blocks; ! warnings do not block. (CHK; H Procedure 6)

README
- ✗ `README.md` missing
- ✗ any `TODO` outside HTML comments (reports line numbers)
- ✗ participant notice still present
- ✗ At a glance row `| **Demo video**`, `| **Repository**` or `| **Live demo**` missing or without an `http(s)://` link
- ✗ heading missing: `## 2. Event partner technologies`, `## 3. Onchain deployments`, `### 8.1 Security and risks`, `## 13. What works, what does not`

hackathon.json
- ✗ missing or invalid JSON; plus every "fails" in the table in section 6
- ! `demoTransactions` empty
- ✗ L1 fields missing when `l1Bonus: true`; ! `whyNotCChain` < 40 chars

Git and secrets
- ! not a git repo (git checks skipped)
- ✗ any non-template file committed before kickoff (template files exempt: README, AGENTS, CLAUDE, LICENSE, hackathon(.schema).json, .gitignore, .env.example, .mcp.json, .cursor/, .vscode/, .github/, scripts/, docs/, contracts/README.md)
- ! fewer than 5 commits since kickoff
- ✗ a tracked `.env`
- ✗ tracked file matching `private_key`/`PRIVATE_KEY`/`DEPLOYER_KEY` `=`/`:` 64-hex value, or `mnemonic`/`seed phrase` with 12-24 words (skips images, lockfiles, `broadcast/`, `out/`, `cache/`, `node_modules/`, `lib/`, files > 400 KB)

Live demo
- ✗ `links.liveDemo` does not return HTTP 2xx (15 s timeout, user-agent `defi-hackathon-check`). Note: Vercel Deployment Protection or any login wall returns 401/403 and fails this.

Onchain (RPC for 43113, 43114, or the `l1` chain)
- ✗ L1 RPC does not answer `eth_chainId`, or answers a different chain ID
- ✗ deployment `chainId` not 43113, 43114 or the L1's
- ✗ no contract code at an address
- ✗ `deployTx` not found; ✗ deploy block before kickoff; ! deployed after the deadline; ! `deployTx` created a different address
- ! source not verified (Routescan API, Fuji/C-Chain only); ✗ `verified: true` but explorer says not verified
- ✗ demo tx not found, reverted, or before kickoff; unknown chainId
- ✗ `l1Bonus: true` but no demo transaction on the L1 chain

Note: PG says the check "warns" about pre-kickoff contracts; the script actually fails them.

## 8. Live demo, video, pitch

Live demo (H Q-012; PG; TR 1; SITE faq)
- [ ] Deployed frontend (Vercel or similar) that judges can open and use against the deployed contracts. Not localhost, not a temporary tunnel.
- [ ] Publicly reachable without login/protection; stays up until results are announced.
- [ ] Mocked parts disclosed in the UI too. (H Q-011; SITE faq)

Demo video (H Procedure 5; SCH; SITE program, judgingLead)
- [ ] **HUMAN** records it. At most **2.5 minutes**. Public link (YouTube, Loom, Drive with public access), viewable without requesting access. (TR 1; PG)
- [ ] Opens with the user problem in one sentence.
- [ ] Shows one complete live moment: real user action, the transaction, the result on the explorer. No intros, architecture slides or setup.
- [ ] Says concretely what Avalanche does in the product (not "built on Avalanche").
- [ ] Says what is real and what is mocked.
- [ ] Judges watch this video in the judging slot, then ask 2 minutes of questions. (SITE judgingLead)

Pitch deck: optional (`links.pitchDeck`, README row 1 "N/A" otherwise). (SCH; TR 1)

## 9. Judging and what costs points

Five human judges score each criterion 1-10; points = score/10 × weight; final = average of five judges + L1 bonus (max 105). Weights are a draft. (H Judging; SITE criteriaNote)

| Criterion | Weight | Scores high | Costs points |
|---|---|---|---|
| Technical Execution & Security | 25% | End to end, deployed, reentrancy/oracle/liquidation handled: 9-10 | Important parts mocked: ~5-6 (H Q-011) |
| Market Need & Problem | 20% | Clear real problem for a specific user, why existing solutions fall short | General: middle; undefined: low |
| Avalanche Integration | 20% | Avalanche contributes to the core function; deployment verifiable. Meaningful C-Chain use can reach 7-8 without an L1 | Works the same on any EVM: middle; nothing deployed: low (TR 3) |
| Business Plan & Commercial Viability | 10% | Revenue model, target user | |
| UI/UX & Branding | 10% | Usable, tidy | |
| Pitching & Presentation | 10% | Clear story, good demo, straight answers | |
| Innovation & Originality | 5% | Different from existing solutions | |

- Tracks do not affect the score; one ranking. (H Q-006)
- RWA/tokenization need a real financial use, not only asset creation. (H Q-007)
- Mocks presented as real cost more than declared mocks. (TR 13; PG)
- Ties: higher Technical Execution & Security average, then Market Need & Problem, then the jury. (H Q-014)
- Judge tool screens, does not decide: it reads README, `hackathon.json`, commit history, deployments and the live demo, and summarizes for judges. (H Q-010)
- Track-specific expectations (PR "What judges will look for here"): trading: real fills on Fuji, Chainlink/Pyth with staleness check, slippage + deadline protection, price-shock and manipulation tests. lending: health factor + liquidation executed in a test, 40% price drop stays solvent, first-depositor and rounding handled, interest model explained. payments: flow a non-crypto user completes, accountant-usable receipts/exports, failed/partial payment handling, why Avalanche. infra: something other builders use, real chain data, reproducible setup, L1 rules. rwa: real financial use, who may hold/transfer and how enforced onchain, price/NAV source, why a permissioned L1. tokenization: post-mint behaviour is the product, rules enforced and tested, 2-minute holder flow, token standard choice explained.

### L1 bonus (+5, all or nothing, jury decides jointly)

(H Q-009; SITE l1Checks; TR 3.3; CHK)
- [ ] Real transactions on the team's own L1 during the demo (deployed but unused does not count), recorded in `demoTransactions` with the L1 chainId.
- [ ] L1 and its activity verifiable over RPC, explorer or the judge tool summary; RPC reachable through judging.
- [ ] Technical reason it cannot be C-Chain (own gas token, permissioned access, compliance, custom fee model, custom VM) in `l1.whyNotCChain` (≥ 40 chars) and README 3.3.
- [ ] Set `l1Bonus: true` and fill `l1` only when all three hold.

## 10. Judge questions to prepare (2 minutes per team)

Write a 1-2 sentence answer to each in README section 15 or `QA.md`, and **HUMAN** rehearses them. (H Procedure 6)

1. Which parts of the demo run on real contracts and which on mock data?
2. What is the biggest security risk, and how did you handle it?
3. Who uses this first, and how do they solve the problem today?
4. Why Avalanche? What would you lose on another EVM chain?
5. (L1 teams) Why your own L1 instead of C-Chain?
6. How does it make money?
7. What existed before kickoff, and what did you build this week?
8. Will you keep building after the hackathon, and how much time can the team give it?
9. What do you want to achieve in the next 3 months, and what do you need for it?

## 11. Submission steps and who does them

| # | Step | Who | Source |
|---|---|---|---|
| 1 | Every member applies via the 4Vision form | **HUMAN** | H Start here 1 |
| 2 | Fork the template, build in the fork from kickoff | **HUMAN** forks; agent builds | H Procedure 1 |
| 3 | Deploy, verify, record contracts and demo txs (README 3 + `hackathon.json`) | Agent, with human OK for any funded key / mainnet | H Procedure 3, Never without confirmation |
| 4 | Deploy the live frontend publicly | Agent/human | H Q-012 |
| 5 | Record and upload the ≤ 2.5 min demo video (agent may write the script) | **HUMAN** | H What the human decides |
| 6 | At 13:00Z: `node scripts/check-submission.mjs` until exit 0, fix every ✗ | Agent | H Procedure 6 |
| 7 | Make the repo public; push | **HUMAN** (or agent with explicit OK) | H Q-013, Never without confirmation |
| 8 | Agent hands the human one block: project name, description, fork URL, video URL, live demo URL, contract addresses | Agent | H Procedure 6 |
| 9 | Approve the dashboard description text | **HUMAN** | H What the human decides |
| 10 | Submit the fork link (plus repo, video, description) on the submission dashboard (link shared at kickoff) **before 2026-12-05T13:30:00Z** | **HUMAN** only; agents never submit | H Start here 5; SITE program; PG rule 7 |
| 11 | Attend judging at Arkhaus, answer 2 minutes of questions | **HUMAN** | H Start here 6 |
| 12 | Keep repo public, demo and L1 RPC up until results are announced | Team | H Q-012, Q-013 |
| 13 | Mistake after submitting: contact organizers before 13:30Z, do not resubmit | **HUMAN** | H Q-016 |

Never without explicit human confirmation: submitting anything, making the repo public, push/force-push/history rewrite, mainnet deploys, signing with a funded key, spending tokens, posting on social networks, committing secrets. (H Never without confirmation; AG rule 10)

## 12. Final pre-submit pass

- [ ] `node scripts/check-submission.mjs` exits 0 (warnings reviewed: verified source, ≥ 5 commits, demo txs present).
- [ ] Live demo opens in a private browser window with no login.
- [ ] Demo video opens in a private window, ≤ 2:30.
- [ ] README links (repo, demo, video, explorer links for every address and tx) all work. (PG Links that must work)
- [ ] `mocked` in `hackathon.json`, README 13, the UI and the video all say the same thing.
- [ ] README and `hackathon.json` agree (name, tracks, network, contracts, txs, team).
- [ ] Repo is public.
- [ ] Dashboard submission done by **HUMAN** before 16:30 Istanbul / 13:30 UTC.

[H]: https://avax-defi-hackathon.vercel.app/HACKATHON.md
