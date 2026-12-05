// Live end-to-end check against Fuji and the deployed API, using software P-256 keys
// that sign exactly like the iOS app (sha256 over abi.encode(chainId, account, nonce, calls), low-s).
// Run: API=https://punch-api.yasirkilinc00.workers.dev bun scripts/e2e.ts
import { p256 } from "@noble/curves/p256";
import { sha256 } from "@noble/hashes/sha256";
import {
  createPublicClient, http, encodeAbiParameters, hashMessage, encodeFunctionData, toHex, hexToBytes, type Address, type Hex,
} from "viem";
import { avalancheFuji } from "viem/chains";
import { factoryAbi, stampBookAbi } from "../src/abi";

const API = process.env.API ?? "http://localhost:8787";
const STAMPBOOK = "0xF8250a94a7D585aF770314C6d88eaB772c017e22" as Address;
const FACTORY = "0x61b8a2fF4c720F69B839b8bF6d22E0Cd0abba71c" as Address;
const USDC = "0x5425890298aed601595a70AB815c96711a31Bc65" as Address;
const pub = createPublicClient({ chain: avalancheFuji, transport: http() });
const N = p256.CURVE.n;
const accountAbi = [{ type: "function", name: "nonce", stateMutability: "view", inputs: [], outputs: [{ type: "uint256" }] }] as const;
const erc20 = [{ type: "function", name: "approve", stateMutability: "nonpayable", inputs: [{ type: "address" }, { type: "uint256" }], outputs: [{ type: "bool" }] }] as const;
type Call = { target: Address; value: bigint; data: Hex };

function wallet() {
  const priv = p256.utils.randomPrivateKey();
  const pt = p256.getPublicKey(priv, false);
  return { priv, x: toHex(pt.slice(1, 33)), y: toHex(pt.slice(33, 65)) };
}
type W = ReturnType<typeof wallet>;

async function address(w: W) {
  return pub.readContract({ address: FACTORY, abi: factoryAbi, functionName: "getAddress", args: [w.x, w.y] });
}

async function relay(w: W, calls: Call[]) {
  const account = await address(w);
  const code = await pub.getCode({ address: account });
  const nonce = code && code !== "0x" ? await pub.readContract({ address: account, abi: accountAbi, functionName: "nonce" }) : 0n;
  const msg = encodeAbiParameters(
    [{ type: "uint256" }, { type: "address" }, { type: "uint256" }, { type: "tuple[]", components: [{ name: "target", type: "address" }, { name: "value", type: "uint256" }, { name: "data", type: "bytes" }] }],
    [43113n, account, nonce, calls],
  );
  const sig = p256.sign(sha256(hexToBytes(msg)), w.priv, { lowS: true, prehash: false });
  if (sig.s > N / 2n) throw new Error("high s");
  const body = { x: w.x, y: w.y, r: toHex(sig.r, { size: 32 }), s: toHex(sig.s, { size: 32 }), calls: calls.map((c) => ({ ...c, value: c.value.toString() })) };
  const res = await fetch(`${API}/relay`, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body) });
  const j: any = await res.json();
  if (!res.ok) throw new Error(`relay ${res.status}: ${JSON.stringify(j)}`);
  const rc = await pub.waitForTransactionReceipt({ hash: j.hash });
  if (rc.status !== "success") throw new Error(`reverted ${j.hash}`);
  return j.hash as Hex;
}

const call = (target: Address, data: Hex): Call => ({ target, value: 0n, data });

const shop = wallet();
const customer = wallet();
const shopAddr = await address(shop);
const custAddr = await address(customer);
console.log("shop account", shopAddr, "\ncustomer account", custAddr);

const reg = await relay(shop, [call(STAMPBOOK, encodeFunctionData({ abi: stampBookAbi, functionName: "registerShop", args: [shopAddr, 2, 1_000_000n, ""] }))]);
console.log("registerShop", reg);
const rcpt = await pub.getTransactionReceipt({ hash: reg });
const shopIdLog = rcpt.logs.find((l) => l.address.toLowerCase() === STAMPBOOK.toLowerCase());
const shopId = BigInt(shopIdLog!.topics[1]!);
console.log("shopId", shopId);

const f = await fetch(`${API}/faucet`, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ address: custAddr }) });
const fj: any = await f.json();
if (!f.ok) throw new Error(`faucet ${f.status} ${JSON.stringify(fj)}`);
await pub.waitForTransactionReceipt({ hash: fj.hash });
console.log("faucet", fj.hash);

for (let i = 0; i < 2; i++) {
  const h = await relay(customer, [
    call(USDC, encodeFunctionData({ abi: erc20, functionName: "approve", args: [STAMPBOOK, 1_500_000n] })),
    call(STAMPBOOK, encodeFunctionData({ abi: stampBookAbi, functionName: "pay", args: [shopId, 1_500_000n] })),
  ]);
  console.log(`pay #${i + 1}`, h);
}
const red = await relay(customer, [call(STAMPBOOK, encodeFunctionData({ abi: stampBookAbi, functionName: "redeem", args: [shopId] }))]);
console.log("redeem", red);

const acct: any = await (await fetch(`${API}/accounts/${custAddr}`)).json();
console.log("account view", JSON.stringify(acct));
const check = (ok: boolean, what: string) => { if (!ok) throw new Error(`FAILED: ${what}`); console.log(`ok   ${what}`); };
check(acct.usdc === "2000000", "customer USDC 5 - 2x1.5 = 2");
check(acct.stamps.length === 0, "punches burned on redeem");
check(acct.recent.length === 3, "history has 2 Paid + 1 Redeemed");

// Shop profile signed by the passkey account (EIP-1271: abi.encode(r, s) over sha256(eip191 hash)).
const profile = JSON.stringify({ name: "E2E Roasters", description: "Test shop from the live e2e run", logoUrl: "", lat: 41.0, lng: 29.0, address: "Kadikoy, Istanbul", timestamp: Math.floor(Date.now() / 1000) });
const h = hashMessage(`Punch shop ${shopId} profile\n${profile}`);
const ps = p256.sign(sha256(hexToBytes(h)), shop.priv, { lowS: true, prehash: false });
const pr = await fetch(`${API}/shops/${shopId}/profile`, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ profile, signature: encodeAbiParameters([{ type: "bytes32" }, { type: "bytes32" }], [toHex(ps.r, { size: 32 }), toHex(ps.s, { size: 32 })]) }) });
check(pr.ok, `shop profile saved via EIP-1271 (${pr.status})`);
const wrong = await fetch(`${API}/shops/${shopId}/profile`, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ profile, signature: encodeAbiParameters([{ type: "bytes32" }, { type: "bytes32" }], [toHex(ps.r, { size: 32 }), toHex(ps.s ^ 1n, { size: 32 })]) }) });
check(!wrong.ok, `tampered profile signature rejected (${wrong.status})`);

// Payment below the shop minimum: money moves, no punch.
await relay(customer, [
  call(USDC, encodeFunctionData({ abi: erc20, functionName: "approve", args: [STAMPBOOK, 500_000n] })),
  call(STAMPBOOK, encodeFunctionData({ abi: stampBookAbi, functionName: "pay", args: [shopId, 500_000n] })),
]);
const bal = await pub.readContract({ address: STAMPBOOK, abi: stampBookAbi, functionName: "balanceOf", args: [custAddr, shopId] });
check(bal === 0n, "0.5 USDC below 1 USDC minimum earns no punch");

// Relayer refuses calls outside the allowlist (e.g. moving USDC elsewhere).
const evil = await fetch(`${API}/relay`, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ x: customer.x, y: customer.y, r: toHex(1n, { size: 32 }), s: toHex(1n, { size: 32 }), calls: [{ target: USDC, value: "0", data: encodeFunctionData({ abi: [{ type: "function", name: "transfer", stateMutability: "nonpayable", inputs: [{ type: "address" }, { type: "uint256" }], outputs: [{ type: "bool" }] }], functionName: "transfer", args: [shopAddr, 1n] }) }] }) });
check(evil.status === 403, `USDC.transfer refused by relayer allowlist (${evil.status})`);

// A bad signature never reaches the chain.
const bad = await fetch(`${API}/relay`, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ x: customer.x, y: customer.y, r: toHex(1n, { size: 32 }), s: toHex(1n, { size: 32 }), calls: [{ target: STAMPBOOK, value: "0", data: encodeFunctionData({ abi: stampBookAbi, functionName: "redeem", args: [shopId] }) }] }) });
check(bad.status === 422, `forged signature fails simulation (${bad.status})`);

// Faucet only once per account.
const again = await fetch(`${API}/faucet`, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ address: custAddr }) });
check(again.status === 429, `second faucet request refused (${again.status})`);

const listed: any = await (await fetch(`${API}/shops/${shopId}`)).json();
check(listed.profile?.name === "E2E Roasters", "shop profile served by API");
console.log("ALL CHECKS PASSED");
