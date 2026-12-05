import { createPublicClient, http, parseAbi, parseEventLogs, type Address, type Hash } from "viem";
import { avalancheFuji } from "viem/chains";
import { API_URL, DEPLOY_BLOCK, RPC_URL, STAMPBOOK } from "./config";

export const client = createPublicClient({ chain: avalancheFuji, transport: http(RPC_URL) });

const stampBookAbi = parseAbi([
  "function shopCount() view returns (uint256)",
  "function redemptionCount() view returns (uint256)",
]);
const events = parseAbi([
  "event Paid(uint256 indexed shopId, address indexed customer, uint256 amount, bool stamped)",
  "event Redeemed(uint256 indexed shopId, address indexed customer, uint256 indexed redemptionId)",
]);

export type Profile = { name: string; description: string; logoUrl: string; lat: number; lng: number; address: string; updatedAt: number };
export type Shop = { id: number; owner: Address; payout: Address; requiredStamps: number; minPurchase: string; uri: string; profile: Profile | null };

export type Activity = {
  kind: "Paid" | "Redeemed";
  shopId: number;
  customer: Address;
  amount?: bigint;
  stamped?: boolean;
  block: bigint;
  tx: Hash;
};

export async function fetchShops(): Promise<Shop[]> {
  const r = await fetch(`${API_URL}/shops`);
  if (!r.ok) throw new Error(`backend answered ${r.status}`);
  return r.json();
}

export async function readCounts() {
  const [shops, redemptions] = await Promise.all([
    client.readContract({ address: STAMPBOOK, abi: stampBookAbi, functionName: "shopCount" }),
    client.readContract({ address: STAMPBOOK, abi: stampBookAbi, functionName: "redemptionCount" }),
  ]);
  return { shops, redemptions };
}

const ROUTESCAN = "https://api.routescan.io/v2/network/testnet/evm/43113/etherscan/api";
const CHUNK = 100n; // Fuji public RPC eth_getLogs block-range limit
const MAX_CHUNKS = 10;

/** All StampBook Paid/Redeemed logs from Routescan (oldest first); falls back to a short recent RPC scan. */
// ponytail: first 1000 Routescan logs only; page through once the contract has more.
async function stampBookLogs() {
  try {
    const q = new URLSearchParams({ module: "logs", action: "getLogs", address: STAMPBOOK, fromBlock: String(DEPLOY_BLOCK), toBlock: "99999999", page: "1", offset: "1000" });
    const j = await (await fetch(`${ROUTESCAN}?${q}`)).json();
    if (j.status !== "1" && !/no records/i.test(j.message)) throw new Error(`routescan getLogs: ${j.message}`);
    const logs = parseEventLogs({ abi: events, logs: Array.isArray(j.result) ? j.result : [] });
    return { logs, scanned: null };
  } catch (e) {
    console.warn(e);
  }
  const latest = await client.getBlockNumber();
  const logs = [];
  let to = latest;
  for (let i = 0; i < MAX_CHUNKS && to >= DEPLOY_BLOCK; i++) {
    const from = to - CHUNK + 1n > DEPLOY_BLOCK ? to - CHUNK + 1n : DEPLOY_BLOCK;
    logs.unshift(...(await client.getLogs({ address: STAMPBOOK, events, fromBlock: from, toBlock: to })));
    to = from - 1n;
  }
  return { logs, scanned: latest - to };
}

/** Newest-first StampBook activity; `scanned` is null when the full history came from Routescan. */
export async function recentActivity(limit = 10) {
  const { logs, scanned } = await stampBookLogs();
  const items: Activity[] = logs.slice(-limit).reverse().map((l) => ({
    kind: l.eventName,
    shopId: Number(l.args.shopId),
    customer: l.args.customer!,
    amount: l.eventName === "Paid" ? l.args.amount : undefined,
    stamped: l.eventName === "Paid" ? l.args.stamped : undefined,
    block: BigInt(l.blockNumber),
    tx: l.transactionHash,
  }));
  return { items, scanned };
}
