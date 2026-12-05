import { Hono, type Context } from "hono";
import { cors } from "hono/cors";
import {
  BaseError, ContractFunctionRevertedError, createPublicClient, encodeEventTopics, encodeFunctionData, http, isAddress, isHex,
  parseEventLogs, toHex, type Address, type Hex,
} from "viem";
import { privateKeyToAccount } from "viem/accounts";
import { avalancheFuji } from "viem/chains";
import { erc20Abi, factoryAbi, stampBookAbi } from "./abi";
import { RejectedCall, validateCalls } from "./allowlist";
import { rpcTransport, loadEnv, type Env } from "./env";
import { hit, reserveFaucet } from "./ratelimit";
import type { Sender, Signer } from "./sender";

export { Sender } from "./sender";

type Bindings = { DB: D1Database; SENDER: DurableObjectNamespace<Sender>; CORS_ORIGIN?: string };
type Ctx = { env: Env; pub: ReturnType<typeof makePub>; relayer: Address; db: D1Database };

const makePub = (rpc: string) => createPublicClient({ chain: avalancheFuji, transport: rpcTransport(rpc), batch: { multicall: true } });
// Config is parsed once per isolate. The RPC client is per request: a shared client batches
// (multicall) promises across requests, and Workers cancel a promise owned by an ended request.
let cached: { env: Env; relayer: Address } | undefined;
const ctx = (c: Context<{ Bindings: Bindings }>): Ctx => {
  if (!cached) {
    const env = loadEnv(c.env);
    cached = { env, relayer: privateKeyToAccount(env.RELAYER_PRIVATE_KEY).address };
  }
  return { ...cached, pub: makePub(cached.env.RPC_URL), db: c.env.DB };
};
const send = (c: Context<{ Bindings: Bindings }>, signer: Signer, to: Address, data: Hex) =>
  c.env.SENDER.get(c.env.SENDER.idFromName(signer)).send(signer, { to, data });

const RELAY_LIMIT = 10; // per account per minute
const FAUCET_AMOUNT = 5_000_000n; // 5 USDC (6 decimals)
const FAUCET_DAILY_CAP = 50; // drips per UTC day
const LOG_CHUNK = 100n; // Fuji public RPC eth_getLogs block-range limit (checked 2026-12)
const LOG_CHUNKS = 40n; // fallback scan: ~2h of Fuji blocks; keeps a request under the Workers free-plan 50-subrequest cap
const RECENT_EVENTS = 20;
const ROUTESCAN = "https://api.routescan.io/v2/network/testnet/evm/43113/etherscan/api";

// Etherscan-style getLogs from Routescan (no block-range limit). Raw logs, oldest first.
// ponytail: first 1000 logs only; page through if one query ever exceeds that.
async function routescanLogs(address: Address, fromBlock: bigint, topics: Record<string, Hex> = {}): Promise<any[]> {
  const q = new URLSearchParams({ module: "logs", action: "getLogs", address, fromBlock: String(fromBlock), toBlock: "99999999", page: "1", offset: "1000", ...topics });
  const j: any = await (await fetch(`${ROUTESCAN}?${q}`)).json();
  if (j.status === "1" || /no records/i.test(j.message)) return Array.isArray(j.result) ? j.result : [];
  throw new Error(`routescan getLogs: ${j.message} ${j.result}`);
}

type Profile = { name: string; description: string; logoUrl: string; lat: number; lng: number; address: string; updatedAt: number };
const getProfile = (db: D1Database, id: number) => db.prepare("SELECT * FROM shops WHERE id = ?").bind(id).first();
const shopIds = async (db: D1Database) => (await db.prepare("SELECT id FROM shops ORDER BY id").all<{ id: number }>()).results.map((r) => r.id);
const toProfile = (r: any): Profile | null =>
  r && { name: r.name, description: r.description, logoUrl: r.logo_url, lat: r.lat, lng: r.lng, address: r.address, updatedAt: r.updated_at };

async function onchainShop({ env, pub }: Ctx, id: bigint) {
  try {
    const s = await pub.readContract({ address: env.STAMPBOOK_ADDRESS, abi: stampBookAbi, functionName: "shops", args: [id] });
    return { owner: s.owner, payout: s.payout, requiredStamps: s.requiredStamps, minPurchase: s.minPurchase.toString(), uri: s.uri };
  } catch (e) {
    // StampBook reverts UnknownShop(id) for unregistered ids.
    if (e instanceof BaseError && e.walk((x) => x instanceof ContractFunctionRevertedError)) return null;
    throw e;
  }
}

async function shopJson(x: Ctx, id: number) {
  const [chain, row] = await Promise.all([onchainShop(x, BigInt(id)), getProfile(x.db, id)]);
  return chain && { id, ...chain, profile: toProfile(row) };
}

const parseId = (s: string) => (/^\d{1,15}$/.test(s) ? Number(s) : null);
const errMsg = (e: unknown) => (e instanceof BaseError ? e.shortMessage : e instanceof Error ? e.message : String(e));

const app = new Hono<{ Bindings: Bindings }>();
app.use("*", (c, next) => cors({ origin: c.env.CORS_ORIGIN?.includes(",") ? c.env.CORS_ORIGIN.split(",") : c.env.CORS_ORIGIN || "*" })(c, next));
app.onError((e, c) => {
  console.error(e);
  return c.json({ error: "internal error" }, 500);
});

app.get("/shops", async (c) => {
  const x = ctx(c);
  const shops = await Promise.all((await shopIds(x.db)).map((id) => shopJson(x, id)));
  return c.json(shops.filter(Boolean));
});

app.get("/shops/:id", async (c) => {
  const id = parseId(c.req.param("id"));
  const shop = id === null ? null : await shopJson(ctx(c), id);
  return shop ? c.json(shop) : c.json({ error: "shop not found" }, 404);
});

// Body: { profile: string (JSON of Profile fields + timestamp), signature }.
// Signed message (EIP-191): "Punch shop <id> profile\n<profile>". Verified against the on-chain
// owner: ECDSA for an EOA; EIP-1271 for a PasskeyAccount, where the device P-256-signs the 32
// hashMessage() bytes and sends abi.encode(r, s).
app.post("/shops/:id/profile", async (c) => {
  const id = parseId(c.req.param("id"));
  const body = await c.req.json().catch(() => null);
  if (id === null || typeof body?.profile !== "string" || !isHex(body?.signature)) return c.json({ error: "bad request" }, 400);
  const x = ctx(c);
  const shop = await onchainShop(x, BigInt(id));
  if (!shop) return c.json({ error: "shop not found" }, 404);

  let p: any;
  try {
    p = JSON.parse(body.profile);
  } catch {
    return c.json({ error: "profile is not JSON" }, 400);
  }
  const str = (v: unknown, max: number, min = 0) => typeof v === "string" && v.length >= min && v.length <= max;
  const num = (v: unknown, lim: number) => typeof v === "number" && Number.isFinite(v) && Math.abs(v) <= lim;
  const logoOk = p?.logoUrl === "" || (str(p?.logoUrl, 500) && /^https?:\/\//.test(p.logoUrl));
  if (!str(p?.name, 80, 1) || !str(p?.description, 1000) || !logoOk || !str(p?.address, 200) || !num(p?.lat, 90) || !num(p?.lng, 180) || !Number.isSafeInteger(p?.timestamp))
    return c.json({ error: "invalid profile fields" }, 400);
  const now = Math.floor(Date.now() / 1000);
  const prev = toProfile(await getProfile(x.db, id));
  if (Math.abs(now - p.timestamp) > 600 || (prev && p.timestamp <= prev.updatedAt))
    return c.json({ error: "stale or replayed timestamp" }, 400);

  const ok = await x.pub
    .verifyMessage({ address: shop.owner, message: `Punch shop ${id} profile\n${body.profile}`, signature: body.signature })
    .catch(() => false);
  if (!ok) return c.json({ error: "signature is not from the shop owner" }, 401);

  await x.db.prepare(
    `INSERT INTO shops (id, name, description, logo_url, lat, lng, address, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
     ON CONFLICT(id) DO UPDATE SET name=excluded.name, description=excluded.description, logo_url=excluded.logo_url,
     lat=excluded.lat, lng=excluded.lng, address=excluded.address, updated_at=excluded.updated_at`,
  ).bind(id, p.name, p.description, p.logoUrl, p.lat, p.lng, p.address, p.timestamp).run();
  return c.json(await shopJson(x, id));
});

app.post("/relay", async (c) => {
  const b = await c.req.json().catch(() => null);
  const b32 = (v: unknown): v is Hex => typeof v === "string" && /^0x[0-9a-fA-F]{64}$/.test(v);
  const { x, y, r, s } = b ?? {};
  if (!b32(x) || !b32(y) || !b32(r) || !b32(s)) return c.json({ error: "x, y, r, s must be 0x-prefixed bytes32" }, 400);

  const { env, pub, db, relayer } = ctx(c);
  const account = await pub.readContract({ address: env.FACTORY_ADDRESS, abi: factoryAbi, functionName: "getAddress", args: [x, y] });
  if (!(await hit(db, `relay:${account.toLowerCase()}`, RELAY_LIMIT, 60_000))) return c.json({ error: "rate limited" }, 429);

  let calls;
  try {
    calls = validateCalls(b.calls, { usdc: env.USDC_ADDRESS, stampBook: env.STAMPBOOK_ADDRESS });
  } catch (e) {
    if (e instanceof RejectedCall) return c.json({ error: e.message }, 403);
    throw e;
  }

  const args = [x, y, calls, r, s] as const;
  try {
    await pub.simulateContract({ address: env.FACTORY_ADDRESS, abi: factoryAbi, functionName: "createAndExecute", args, account: relayer });
  } catch (e) {
    return c.json({ error: `simulation failed: ${errMsg(e)}` }, 422);
  }
  const hash = await send(c, "relayer", env.FACTORY_ADDRESS, encodeFunctionData({ abi: factoryAbi, functionName: "createAndExecute", args }));
  return c.json({ hash, account });
});

app.get("/accounts/:address", async (c) => {
  const address = c.req.param("address");
  if (!isAddress(address)) return c.json({ error: "bad address" }, 400);
  const { env, pub, db } = ctx(c);

  // Full history from Routescan (Paid/Redeemed both index customer as topic 2); on failure, newest-first RPC scan.
  // ponytail: fallback looks back only ~2h (never below DEPLOY_BLOCK).
  const [paid] = encodeEventTopics({ abi: stampBookAbi, eventName: "Paid" });
  const [redeemed, , customer] = encodeEventTopics({ abi: stampBookAbi, eventName: "Redeemed", args: { customer: address } });
  // Routescan indexes with a lag of a few blocks, so the newest blocks always come from the RPC as well.
  const rpcScan = async (chunks: bigint) => {
    const out: any[] = [];
    const latest = await pub.getBlockNumber();
    for (let i = 0n, to = latest; i < chunks && to >= env.DEPLOY_BLOCK && out.length < RECENT_EVENTS; i++, to -= LOG_CHUNK) {
      const from = to - LOG_CHUNK + 1n > env.DEPLOY_BLOCK ? to - LOG_CHUNK + 1n : env.DEPLOY_BLOCK;
      const chunk = await pub.request({
        method: "eth_getLogs",
        params: [{ address: env.STAMPBOOK_ADDRESS, fromBlock: toHex(from), toBlock: toHex(to), topics: [[paid!, redeemed!], null, customer!] }],
      });
      out.push(...(chunk as any[]).reverse());
    }
    return out;
  };
  let logs: any[];
  try {
    const [indexed, fresh] = await Promise.all([routescanLogs(env.STAMPBOOK_ADDRESS, env.DEPLOY_BLOCK, { topic2: customer as Hex }), rpcScan(3n)]);
    const seen = new Set<string>();
    logs = [...fresh, ...indexed.reverse()].filter((l) => {
      const k = `${l.transactionHash}:${BigInt(l.logIndex === "0x" ? 0 : l.logIndex)}`.toLowerCase();
      return seen.has(k) ? false : (seen.add(k), true);
    });
  } catch (e) {
    console.error(e);
    logs = await rpcScan(LOG_CHUNKS);
  }
  logs.sort((a, b) => Number(BigInt(b.blockNumber) - BigInt(a.blockNumber)) || Number(BigInt(b.logIndex === "0x" ? 0 : b.logIndex) - BigInt(a.logIndex === "0x" ? 0 : a.logIndex)));
  const events = parseEventLogs({ abi: stampBookAbi, eventName: ["Paid", "Redeemed"], logs });
  const recent = events.slice(0, RECENT_EVENTS).map((l) => ({
    event: l.eventName,
    shopId: Number(l.args.shopId),
    ...(l.eventName === "Paid"
      ? { amount: l.args.amount.toString(), stamped: l.args.stamped }
      : { redemptionId: l.args.redemptionId.toString() }),
    blockNumber: Number(l.blockNumber),
    txHash: l.transactionHash,
  }));

  const ids = [...new Set([
    ...(await shopIds(db)),
    ...recent.map((e) => e.shopId),
  ])];
  const [usdc, balances] = await Promise.all([
    pub.readContract({ address: env.USDC_ADDRESS, abi: erc20Abi, functionName: "balanceOf", args: [address] }),
    ids.length
      ? pub.readContract({ address: env.STAMPBOOK_ADDRESS, abi: stampBookAbi, functionName: "balanceOfBatch", args: [ids.map(() => address), ids.map(BigInt)] })
      : [],
  ]);
  const stamps = ids.map((shopId, i) => ({ shopId, balance: Number(balances[i]) })).filter((s) => s.balance > 0);
  return c.json({ address, usdc: usdc.toString(), stamps, recent });
});

// ERC-1155 metadata. Accepts the decimal id or the 64-hex-char {id} form from the ERC-1155 URI spec.
app.get("/metadata/:file", async (c) => {
  const m = /^(?:(\d{1,15})|([0-9a-fA-F]{64}))\.json$/.exec(c.req.param("file"));
  const id = m ? (m[1] ? Number(m[1]) : Number(BigInt(`0x${m[2]}`))) : null;
  const shop = id !== null && Number.isSafeInteger(id) ? await shopJson(ctx(c), id) : null;
  if (!shop) return c.json({ error: "shop not found" }, 404);
  const name = shop.profile?.name ?? `Shop #${id}`;
  return c.json({
    name: `${name} Punch stamp`,
    description: shop.profile?.description || `Loyalty stamp for ${name}. Collect ${shop.requiredStamps} to redeem a free item.`,
    image: shop.profile?.logoUrl ?? "",
    attributes: [
      { trait_type: "Shop ID", value: id },
      { trait_type: "Required stamps", value: shop.requiredStamps },
      { trait_type: "Minimum purchase (USDC units)", value: shop.minPurchase },
    ],
  });
});

// One drip per account ever, FAUCET_DAILY_CAP drips per UTC day across all accounts.
app.post("/faucet", async (c) => {
  const address = (await c.req.json().catch(() => null))?.address;
  if (!isAddress(address)) return c.json({ error: "bad address" }, 400);
  const { env, db } = ctx(c);
  const key = address.toLowerCase();
  // Reserve the slot atomically in D1 before sending, so concurrent requests can't double-drip.
  const refused = await reserveFaucet(db, key, new Date().toISOString().slice(0, 10), FAUCET_DAILY_CAP);
  if (refused) return c.json({ error: refused }, 429);
  try {
    const data = encodeFunctionData({ abi: erc20Abi, functionName: "transfer", args: [address as Address, FAUCET_AMOUNT] });
    const hash = await send(c, "faucet", env.USDC_ADDRESS, data);
    await db.prepare("UPDATE faucet SET tx = ? WHERE address = ?").bind(hash, key).run();
    return c.json({ hash, amount: FAUCET_AMOUNT.toString() });
  } catch (e) {
    await db.prepare("DELETE FROM faucet WHERE address = ?").bind(key).run();
    return c.json({ error: `faucet send failed: ${errMsg(e)}` }, 502);
  }
});

export default app;
