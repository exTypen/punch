// Registers demo shops around Kadikoy so the map has something to show. Each shop gets a
// throwaway P-256 owner key and goes through the same relay + EIP-1271 profile path as the app.
// Run: API=https://punch-api.yasirkilinc00.workers.dev bun scripts/seed-shops.ts
import { p256 } from "@noble/curves/p256";
import { sha256 } from "@noble/hashes/sha256";
import { createPublicClient, http, encodeAbiParameters, encodeFunctionData, hashMessage, toHex, hexToBytes, type Address, type Hex } from "viem";
import { avalancheFuji } from "viem/chains";
import { factoryAbi, stampBookAbi } from "../src/abi";

const API = process.env.API ?? "http://localhost:8787";
const STAMPBOOK = "0xF8250a94a7D585aF770314C6d88eaB772c017e22" as Address;
const FACTORY = "0x61b8a2fF4c720F69B839b8bF6d22E0Cd0abba71c" as Address;
const pub = createPublicClient({ chain: avalancheFuji, transport: http("https://avalanche-fuji-c-chain-rpc.publicnode.com") });
const post = (path: string, body: unknown) => fetch(`${API}${path}`, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body) });

const shops = [
  { name: "Harbour Coffee", description: "Espresso bar by the ferry pier.", lat: 40.9921, lng: 29.0236, address: "Rihtim, Kadikoy, Istanbul", stamps: 6, min: 1_000_000n },
  { name: "Station Roasters", description: "Small-batch roastery, filter coffee all day.", lat: 40.9897, lng: 29.0289, address: "Kadikoy center, Istanbul", stamps: 8, min: 1_500_000n },
  { name: "Moda Corner", description: "Flat whites and cinnamon buns on the corner.", lat: 40.9851, lng: 29.0262, address: "Moda, Kadikoy, Istanbul", stamps: 5, min: 1_000_000n },
  { name: "Bookshop Cafe", description: "Coffee between the shelves.", lat: 40.9874, lng: 29.0335, address: "Bahariye, Kadikoy, Istanbul", stamps: 6, min: 1_000_000n },
  { name: "Mill Street Beans", description: "Neighbourhood coffee and pastries.", lat: 40.9961, lng: 29.0294, address: "Yeldegirmeni, Kadikoy, Istanbul", stamps: 10, min: 2_000_000n },
];

for (const s of shops) {
  const priv = p256.utils.randomPrivateKey();
  const pt = p256.getPublicKey(priv, false);
  const x = toHex(pt.slice(1, 33)), y = toHex(pt.slice(33, 65));
  const account = await pub.readContract({ address: FACTORY, abi: factoryAbi, functionName: "getAddress", args: [x, y] });
  const calls = [{ target: STAMPBOOK, value: 0n, data: encodeFunctionData({ abi: stampBookAbi, functionName: "registerShop", args: [account, s.stamps, s.min, `${API}/metadata/{id}.json`] }) }];
  const msg = encodeAbiParameters(
    [{ type: "uint256" }, { type: "address" }, { type: "uint256" }, { type: "tuple[]", components: [{ name: "target", type: "address" }, { name: "value", type: "uint256" }, { name: "data", type: "bytes" }] }],
    [43113n, account, 0n, calls],
  );
  const sig = p256.sign(sha256(hexToBytes(msg)), priv, { lowS: true, prehash: false });
  const res = await post("/relay", { x, y, r: toHex(sig.r, { size: 32 }), s: toHex(sig.s, { size: 32 }), calls: calls.map((c) => ({ ...c, value: "0" })) });
  const j: any = await res.json();
  if (!res.ok) throw new Error(`${s.name}: relay ${res.status} ${JSON.stringify(j)}`);
  const rc = await pub.waitForTransactionReceipt({ hash: j.hash });
  const log = rc.logs.find((l) => l.address.toLowerCase() === STAMPBOOK.toLowerCase())!;
  const shopId = BigInt(log.topics[1]!);

  const profile = JSON.stringify({ address: s.address, description: s.description, lat: s.lat, lng: s.lng, logoUrl: "", name: s.name, timestamp: Math.floor(Date.now() / 1000) });
  const ps = p256.sign(sha256(hexToBytes(hashMessage(`Punch shop ${shopId} profile\n${profile}`))), priv, { lowS: true, prehash: false });
  const pr = await post(`/shops/${shopId}/profile`, { profile, signature: encodeAbiParameters([{ type: "bytes32" }, { type: "bytes32" }], [toHex(ps.r, { size: 32 }), toHex(ps.s, { size: 32 })]) });
  if (!pr.ok) throw new Error(`${s.name}: profile ${pr.status} ${await pr.text()}`);
  console.log(`#${shopId} ${s.name} ${j.hash}`);
}
