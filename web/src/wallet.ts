// Browser stand-in for the iOS wallet: a non-extractable WebCrypto P-256 key in IndexedDB signs exactly
// like the Secure Enclave key (ECDSA over sha256(message), low-s). Mirrors backend/scripts/e2e.ts byte for byte.
import { bytesToHex, encodeAbiParameters, encodeFunctionData, hashMessage, hexToBytes, parseAbi, type Address, type Hex } from "viem";
import { client } from "./chain";
import { API_URL, FACTORY, STAMPBOOK, USDC } from "./config";

export const stampBookAbi = parseAbi([
  "function registerShop(address payout, uint32 requiredStamps, uint256 minPurchase, string uri) returns (uint256 shopId)",
  "function pay(uint256 shopId, uint256 amount)",
  "function redeem(uint256 shopId) returns (uint256 redemptionId)",
  "function balanceOfBatch(address[] accounts, uint256[] ids) view returns (uint256[])",
]);
const factoryAbi = parseAbi(["function getAddress(bytes32 x, bytes32 y) view returns (address)"]);
const accountAbi = parseAbi(["function nonce() view returns (uint256)"]);
export const erc20Abi = parseAbi(["function approve(address spender, uint256 amount) returns (bool)", "function balanceOf(address owner) view returns (uint256)"]);

const N = 0xffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551n; // P-256 group order

export type Call = { target: Address; value: bigint; data: Hex };
export type Wallet = { keys: CryptoKeyPair; x: Hex; y: Hex; address: Address };

// ---------------------------------------------------------------- key storage (IndexedDB holds CryptoKey objects as-is)
function store<T>(mode: IDBTransactionMode, fn: (s: IDBObjectStore) => IDBRequest<T>): Promise<T> {
  return new Promise((ok, fail) => {
    const open = indexedDB.open("punch-demo", 1);
    open.onupgradeneeded = () => open.result.createObjectStore("keys");
    open.onerror = () => fail(open.error);
    open.onsuccess = () => {
      const req = fn(open.result.transaction("keys", mode).objectStore("keys"));
      req.onsuccess = () => (ok(req.result), open.result.close());
      req.onerror = () => fail(req.error);
    };
  });
}

async function toWallet(keys: CryptoKeyPair): Promise<Wallet> {
  const raw = new Uint8Array(await crypto.subtle.exportKey("raw", keys.publicKey)); // 0x04 || x || y
  const x = bytesToHex(raw.slice(1, 33));
  const y = bytesToHex(raw.slice(33, 65));
  const address = await client.readContract({ address: FACTORY, abi: factoryAbi, functionName: "getAddress", args: [x, y] });
  return { keys, x, y, address };
}

export async function loadWallet(name: string): Promise<Wallet | null> {
  const keys = await store<CryptoKeyPair | undefined>("readonly", (s) => s.get(name));
  return keys ? toWallet(keys) : null;
}

export async function createWallet(name: string): Promise<Wallet> {
  const keys = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  await store("readwrite", (s) => s.put(keys, name));
  return toWallet(keys);
}

export const clearWallets = () => store("readwrite", (s) => s.clear());

/** P-256 signature over sha256(message bytes), r and s as bytes32 with s normalized to low-s. */
export async function sign(w: Wallet, message: Hex) {
  const sig = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, w.keys.privateKey, new Uint8Array(hexToBytes(message))));
  const r = BigInt(bytesToHex(sig.slice(0, 32)));
  let s = BigInt(bytesToHex(sig.slice(32, 64)));
  if (s > N / 2n) s = N - s;
  return { r: `0x${r.toString(16).padStart(64, "0")}` as Hex, s: `0x${s.toString(16).padStart(64, "0")}` as Hex };
}

// ---------------------------------------------------------------- API
async function api<T>(path: string, body?: unknown): Promise<T> {
  let res: Response;
  try {
    res = await fetch(`${API_URL}${path}`, body === undefined ? undefined : { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body) });
  } catch {
    throw new Error(`Network error: could not reach the Punch API (${API_URL}). Check your connection and try again.`);
  }
  const j = await res.json().catch(() => ({}));
  if (res.ok) return j as T;
  const msg = String(j?.error ?? res.statusText);
  if (res.status === 429 && path === "/relay") throw new Error("Rate limited: the relayer takes 10 actions per minute per account. Wait a minute and try again.");
  if (res.status === 429 && /already funded/.test(msg)) throw new Error("Faucet already used: each account gets 5 test USDC once.");
  if (res.status === 429) throw new Error(`Faucet refused: ${msg}. Try again tomorrow (UTC).`);
  if (res.status === 422) throw new Error(`Rejected before reaching the chain: ${msg}`);
  throw new Error(`Punch API answered ${res.status}: ${msg}`);
}

export const call = (target: Address, data: Hex): Call => ({ target, value: 0n, data });

/** Signs abi.encode(chainId, account, nonce, calls) and hands it to the relayer; resolves once the tx is mined. */
export async function relay(w: Wallet, calls: Call[]): Promise<Hex> {
  const code = await client.getCode({ address: w.address });
  const nonce = code && code !== "0x" ? await client.readContract({ address: w.address, abi: accountAbi, functionName: "nonce" }) : 0n;
  const msg = encodeAbiParameters(
    [{ type: "uint256" }, { type: "address" }, { type: "uint256" }, { type: "tuple[]", components: [{ name: "target", type: "address" }, { name: "value", type: "uint256" }, { name: "data", type: "bytes" }] }],
    [43113n, w.address, nonce, calls],
  );
  const { r, s } = await sign(w, msg);
  const { hash } = await api<{ hash: Hex }>("/relay", { x: w.x, y: w.y, r, s, calls: calls.map((c) => ({ ...c, value: c.value.toString() })) });
  const rc = await client.waitForTransactionReceipt({ hash });
  if (rc.status !== "success") throw new Error(`Transaction reverted: ${hash}`);
  return hash;
}

export async function faucet(address: Address): Promise<Hex> {
  const { hash } = await api<{ hash: Hex }>("/faucet", { address });
  await client.waitForTransactionReceipt({ hash });
  return hash;
}

export const payCalls = (shopId: number, amount: bigint) => [
  call(USDC, encodeFunctionData({ abi: erc20Abi, functionName: "approve", args: [STAMPBOOK, amount] })),
  call(STAMPBOOK, encodeFunctionData({ abi: stampBookAbi, functionName: "pay", args: [BigInt(shopId), amount] })),
];
export const redeemCalls = (shopId: number) => [call(STAMPBOOK, encodeFunctionData({ abi: stampBookAbi, functionName: "redeem", args: [BigInt(shopId)] }))];

/** Registers a shop owned (and paid out) to `w`, then saves its profile signed via EIP-1271. */
export async function openShop(w: Wallet, name: string, requiredStamps: number, minPurchase: bigint) {
  const hash = await relay(w, [call(STAMPBOOK, encodeFunctionData({ abi: stampBookAbi, functionName: "registerShop", args: [w.address, requiredStamps, minPurchase, `${API_URL}/metadata/{id}.json`] }))]);
  const rc = await client.getTransactionReceipt({ hash });
  const log = rc.logs.find((l) => l.address.toLowerCase() === STAMPBOOK.toLowerCase());
  const shopId = Number(BigInt(log!.topics[1]!));
  const profile = JSON.stringify({ name, description: "Opened from the Punch browser demo.", logoUrl: "", lat: 0, lng: 0, address: "Browser demo", timestamp: Math.floor(Date.now() / 1000) });
  const { r, s } = await sign(w, hashMessage(`Punch shop ${shopId} profile\n${profile}`));
  await api(`/shops/${shopId}/profile`, { profile, signature: encodeAbiParameters([{ type: "bytes32" }, { type: "bytes32" }], [r, s]) });
  return { shopId, hash };
}
