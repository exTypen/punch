import { useCallback, useEffect, useState, type ReactNode } from "react";
import {
  AlertTriangle, ArrowLeft, BadgeCheck, Check, Coins, ExternalLink, Fuel, Gift, KeyRound, Loader2, QrCode, RotateCcw, ScanFace, Stamp, Store,
} from "lucide-react";
import QRCode from "qrcode";
import { parseUnits, type Address, type Hex } from "viem";
import { Empty, Github, Mark, errText, short, usdc } from "./App";
import { client, fetchShops, type Shop } from "./chain";
import { EXPLORER, GITHUB, STAMPBOOK, USDC } from "./config";
import { clearWallets, createWallet, erc20Abi, faucet, loadWallet, openShop, payCalls, redeemCalls, relay, stampBookAbi, type Wallet } from "./wallet";

type Tx = { label: string; hash: Hex };
type Saved = { faucetTx?: Hex; ownShopId?: number; selected?: number; txs: Tx[] };
const SAVE = "punch-demo";
const load = (): Saved => { try { return { txs: [], ...JSON.parse(localStorage.getItem(SAVE) ?? "{}") }; } catch { return { txs: [] }; } };

const TxLink = ({ hash, children }: { hash: Hex; children?: ReactNode }) => (
  <a className="mono try-tx" href={`${EXPLORER}/tx/${hash}`} target="_blank" rel="noreferrer">{children ?? short(hash)} <ExternalLink size={11} /></a>
);
const AddrLink = ({ a }: { a: Address }) => <a className="mono" href={`${EXPLORER}/address/${a}`} target="_blank" rel="noreferrer">{short(a)} <ExternalLink size={11} /></a>;

export default function Try() {
  const [saved, setSaved] = useState<Saved>(load);
  const save = (p: Partial<Saved>) => setSaved((s) => { const n = { ...s, ...p }; localStorage.setItem(SAVE, JSON.stringify(n)); return n; });
  const addTx = (label: string, hash: Hex) => setSaved((s) => { const n = { ...s, txs: [{ label, hash }, ...s.txs] }; localStorage.setItem(SAVE, JSON.stringify(n)); return n; });

  const [wallet, setWallet] = useState<Wallet | null | undefined>(undefined); // undefined = still loading
  const [shopWallet, setShopWallet] = useState<Wallet | null>(null);
  const [shops, setShops] = useState<Shop[] | null>(null);
  const [shopsErr, setShopsErr] = useState<string | null>(null);
  const [bal, setBal] = useState<{ usdc: bigint; punches: Record<number, number> } | null>(null);
  const [busy, setBusy] = useState<string | null>(null);
  const [err, setErr] = useState<string | null>(null);
  const [amount, setAmount] = useState("1.50");
  const [shopName, setShopName] = useState("My Demo Cafe");
  const [shopNeed, setShopNeed] = useState(2);
  const [qr, setQr] = useState<string | null>(null);
  const [scanned, setScanned] = useState<{ shopId: number; units: bigint } | null>(null);
  const [pop, setPop] = useState<number | null>(null);

  useEffect(() => {
    loadWallet("customer").then(setWallet, (e) => (setWallet(null), setErr(errText(e))));
    loadWallet("shop").then(setShopWallet, () => {});
  }, []);
  const reloadShops = useCallback(() => fetchShops().then((s) => (setShops(s), setShopsErr(null)), (e) => setShopsErr(errText(e))), []);
  useEffect(() => { reloadShops(); }, [reloadShops]);

  const ids = [...new Set([...(shops ?? []).map((s) => s.id), ...(saved.ownShopId ? [saved.ownShopId] : [])])];
  const idsKey = ids.join(",");
  const readBalances = useCallback(async () => {
    if (!wallet) return;
    const [u, p] = await Promise.all([
      client.readContract({ address: USDC, abi: erc20Abi, functionName: "balanceOf", args: [wallet.address] }),
      ids.length ? client.readContract({ address: STAMPBOOK, abi: stampBookAbi, functionName: "balanceOfBatch", args: [ids.map(() => wallet.address), ids.map(BigInt)] }) : [],
    ]);
    setBal({ usdc: u, punches: Object.fromEntries(ids.map((id, i) => [id, Number(p[i])])) });
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [wallet, idsKey]);
  useEffect(() => {
    readBalances().catch(() => {});
    const t = setInterval(() => readBalances().catch(() => {}), 8000);
    return () => clearInterval(t);
  }, [readBalances]);

  const shop = shops?.find((s) => s.id === saved.selected) ?? null;
  const have = shop ? bal?.punches[shop.id] ?? 0 : 0;
  // Counter side: the shop types the amount; the QR carries it. No amount, no QR.
  const counterUnits = (() => { try { return parseUnits(amount || "0", 6); } catch { return 0n; } })();
  const link = shop && counterUnits > 0n ? `punch://pay?shop=${shop.id}&amount=${counterUnits}` : null;
  useEffect(() => {
    setScanned(null);
    if (!link) return setQr(null);
    QRCode.toDataURL(link, { margin: 1, width: 260, color: { dark: "#1c1c1f", light: "#ffffff" } }).then(setQr, () => setQr(null));
  }, [link]);
  // Customer side: "scanning" parses the same punch:// link the phone camera would read.
  const scan = () => {
    const q = new URL(link!).searchParams;
    setScanned({ shopId: Number(q.get("shop")), units: BigInt(q.get("amount") ?? "0") });
  };
  const units = scanned?.units ?? 0n;

  async function run(what: string, fn: () => Promise<void>) {
    setBusy(what); setErr(null);
    try { await fn(); } catch (e) { setErr(errText(e)); } finally { setBusy(null); readBalances().catch(() => {}); }
  }

  const create = () => run("wallet", async () => {
    const w = await createWallet("customer");
    setWallet(w);
    setBusy("faucet");
    const h = await faucet(w.address);
    save({ faucetTx: h }); addTx("Faucet: 5 test USDC", h);
  });
  const drip = () => run("faucet", async () => { const h = await faucet(wallet!.address); save({ faucetTx: h }); addTx("Faucet: 5 test USDC", h); });
  const open = () => run("shop", async () => {
    const w = shopWallet ?? await createWallet("shop");
    setShopWallet(w);
    const { shopId, hash } = await openShop(w, shopName.trim() || "My Demo Cafe", shopNeed, 1_000_000n);
    save({ ownShopId: shopId, selected: shopId }); addTx(`Open shop #${shopId}`, hash);
    await reloadShops();
  });
  const pay = () => run("pay", async () => {
    const h = await relay(wallet!, payCalls(scanned!.shopId, units));
    setScanned(null);
    addTx(`Pay ${usdc(units)} USDC to ${shop!.profile?.name ?? `shop #${shop!.id}`}`, h);
    if (units >= BigInt(shop!.minPurchase)) setPop(have);
  });
  const redeem = () => run("redeem", async () => {
    const h = await relay(wallet!, redeemCalls(shop!.id));
    addTx(`Redeem at ${shop!.profile?.name ?? `shop #${shop!.id}`}`, h);
  });
  const reset = async () => {
    if (!confirm("Forget this browser wallet and start over? The keys are deleted from this browser.")) return;
    await clearWallets(); localStorage.removeItem(SAVE);
    setWallet(null); setShopWallet(null); setSaved({ txs: [] }); setBal(null); setErr(null);
  };

  const stepDone = [!!wallet, !!shop, have > 0 || saved.txs.some((t) => t.label.startsWith("Pay")), saved.txs.some((t) => t.label.startsWith("Redeem"))];
  const full = !!shop && have >= shop.requiredStamps;
  const belowMin = !!shop && units > 0n && units < BigInt(shop.minPurchase);
  const tooMuch = !!bal && units > bal.usdc;

  return (
    <div className="mk">
      <header className="mk-nav scrolled">
        <div className="mk-wrap mk-nav-in">
          <a href="/" className="brand plain"><Mark />punch</a>
          <a className="link-quiet" href="/"><ArrowLeft size={14} />Back to overview</a>
        </div>
      </header>

      <section className="mk-section try">
        <div className="mk-wrap">
          <div className="mk-head">
            <span className="mk-eyebrow">Try it in your browser</span>
            <h2>Pay, punch and redeem on Fuji in under two minutes.</h2>
            <p>Your browser plays the iPhone: it holds the key, signs every action, and a relayer submits it to the real contracts. No extension, no AVAX, no sign-up.</p>
          </div>

          <div className="try-real">
            <span className="badge good"><Check size={12} />Real Avalanche Fuji contracts</span>
            <span className="badge good"><Check size={12} />Circle test USDC (no real value)</span>
            <span className="badge good"><Check size={12} />Relayer pays the gas</span>
            <span className="badge accent"><KeyRound size={12} />Browser key replaces Face ID in this web demo only</span>
          </div>

          {err && <div className="try-err" role="alert"><AlertTriangle size={16} /><div><b>That did not go through.</b><p>{err}</p></div><button className="ghost sm" onClick={() => setErr(null)}>Dismiss</button></div>}

          <div className="try-grid">
            <ol className="try-steps">
              {/* 1 wallet */}
              <TryStep n={1} done={stepDone[0]} title="Create a browser wallet">
                <p>On the phone this key lives in the Secure Enclave behind Face ID. Here it is a non-extractable WebCrypto P-256 key stored in this browser: pages can ask it to sign, nobody can read it out. Its public key owns a smart account on Fuji.</p>
                {wallet === undefined ? <p className="muted">Looking for a saved key…</p> : !wallet ? (
                  <button className="primary mk-pill" onClick={create} disabled={!!busy}>{busy === "wallet" ? <Loader2 size={15} className="spin" /> : <ScanFace size={15} />}Create a browser wallet</button>
                ) : (
                  <div className="try-kv">
                    <div><span className="muted">Account</span><AddrLink a={wallet.address} /></div>
                    <div><span className="muted">Test USDC</span>
                      {busy === "faucet" ? <span className="row muted"><Loader2 size={13} className="spin" />Sending 5 USDC from the faucet…</span>
                        : saved.faucetTx ? <span className="row">5 USDC received <TxLink hash={saved.faucetTx} /></span>
                        : <button className="ghost sm" onClick={drip} disabled={!!busy}><Coins size={13} />Get 5 test USDC</button>}
                    </div>
                  </div>
                )}
              </TryStep>

              {/* 2 shop */}
              <TryStep n={2} done={stepDone[1]} title="Pick a shop" locked={!wallet}>
                <p>Choose a shop from the live directory, or open your own. Your shop gets its own browser key, like the barista's phone, and its rules are written on chain.</p>
                {shopsErr ? <Empty title="Shop directory unavailable">{shopsErr} <button className="ghost sm" onClick={reloadShops}>Retry</button></Empty>
                  : !shops ? <p className="muted">Loading shops from the API…</p> : (
                  <div className="try-shops">
                    {[...shops].reverse().map((s) => (
                      <button key={s.id} className={`try-shop ${saved.selected === s.id ? "on" : ""}`} onClick={() => save({ selected: s.id })} disabled={!wallet}>
                        <span className="shop-logo">{(s.profile?.name ?? "#").slice(0, 1).toUpperCase()}</span>
                        <span><b>{s.profile?.name ?? `Shop #${s.id}`}{s.id === saved.ownShopId && <em> · yours</em>}</b><small>{s.requiredStamps} punch{s.requiredStamps === 1 ? "" : "es"} · min. {usdc(s.minPurchase)} USDC</small></span>
                      </button>
                    ))}
                  </div>
                )}
                {!saved.ownShopId ? (
                  <div className="try-open">
                    <b><Store size={14} />Open your own shop</b>
                    <div className="row">
                      <input value={shopName} onChange={(e) => setShopName(e.target.value)} maxLength={80} aria-label="Shop name" />
                      <select value={shopNeed} onChange={(e) => setShopNeed(Number(e.target.value))} aria-label="Punches for a free item">
                        {[2, 3, 4, 5].map((n) => <option key={n} value={n}>{n} punches</option>)}
                      </select>
                      <button className="ghost" onClick={open} disabled={!wallet || !!busy || !shopName.trim()}>{busy === "shop" ? <Loader2 size={14} className="spin" /> : <Store size={14} />}{busy === "shop" ? "Registering on chain…" : "Open shop"}</button>
                    </div>
                    <small className="muted">Minimum purchase 1 USDC. Registers the shop on StampBook and saves a profile signed by the shop's key.</small>
                  </div>
                ) : shopWallet && <div className="row muted" style={{ fontSize: 13 }}>Your shop #{saved.ownShopId} · shop account <AddrLink a={shopWallet.address} /></div>}
                {shop && (
                  <div className="try-qr">
                    <div className="try-qr-img">{qr ? <img src={qr} alt={`QR code: ${link}`} width={150} height={150} /> : <span><QrCode size={28} />Type an amount</span>}</div>
                    <div>
                      <b><Store size={14} />Counter · {shop.profile?.name ?? `Shop #${shop.id}`}</b>
                      <p>The barista types the amount; the QR code carries it. The customer never types a price.</p>
                      <label className="try-amt"><input value={amount} onChange={(e) => setAmount(e.target.value.replace(/[^0-9.]/g, ""))} inputMode="decimal" aria-label="Amount to charge in USDC" /><span>USDC</span></label>
                      {link && <><div className="try-big">{usdc(counterUnits)} <span>USDC</span></div><code>{link}</code></>}
                    </div>
                  </div>
                )}
              </TryStep>

              {/* 3 pay */}
              <TryStep n={3} done={stepDone[2]} title="Scan, pay and collect a punch" locked={!link}>
                <p>Now you are the customer. Scan the counter QR, check the amount and pay. One signed action approves and pays in a single relayed transaction; the USDC goes straight to the shop and a purchase at or above the shop's minimum mints one punch.</p>
                {shop && !scanned && (
                  <button className="ghost mk-pill" onClick={scan} disabled={!link || !!busy || full}><ScanFace size={15} />Scan this QR as the customer</button>
                )}
                {shop && scanned && (
                  <div className="try-confirm">
                    <div className="row" style={{ justifyContent: "space-between" }}><span className="muted">Pay {shop.profile?.name ?? `Shop #${shop.id}`}</span><span className="badge">from QR</span></div>
                    <div className="try-big">{usdc(units)} <span>USDC</span></div>
                    <div className="mk-mini-row"><span className="muted">Network fee</span><b className="mono">paid by relayer</b></div>
                    {belowMin && <small className="try-warn">Below this shop's {usdc(shop.minPurchase)} USDC minimum: the money moves, but no punch.</small>}
                    {tooMuch && <small className="try-warn">More than your {usdc(bal!.usdc)} USDC balance.</small>}
                    <div className="row">
                      <button className="primary mk-pill" onClick={pay} disabled={!!busy || tooMuch}>{busy === "pay" ? <Loader2 size={15} className="spin" /> : <Coins size={15} />}{busy === "pay" ? "Paying…" : `Pay ${usdc(units)} USDC`}</button>
                      <button className="ghost mk-pill" onClick={() => setScanned(null)} disabled={!!busy}>Cancel</button>
                    </div>
                  </div>
                )}
                {full && <small className="muted">Card is full. Redeem it first.</small>}
              </TryStep>

              {/* 4 redeem */}
              <TryStep n={4} done={stepDone[3]} title="Redeem the free item" locked={!full && !stepDone[3]}>
                <p>When the card is full, redeeming burns the punches on chain. The shop sees it instantly and hands over the coffee.</p>
                {shop && full && <button className="primary mk-pill" onClick={redeem} disabled={!!busy}>{busy === "redeem" ? <Loader2 size={15} className="spin" /> : <Gift size={15} />}{busy === "redeem" ? "Redeeming…" : "Redeem free item"}</button>}
                {stepDone[3] && !full && <div className="try-win"><Gift size={16} />Free item redeemed. The punches were burned on chain.</div>}
              </TryStep>
            </ol>

            <aside className="try-side">
              <div className="card">
                <div className="card-head"><div><div className="card-title">Your wallet</div><div className="card-sub">Read live from Fuji every few seconds</div></div>{wallet && <button className="ghost sm" onClick={reset} disabled={!!busy} title="Delete the browser keys"><RotateCcw size={13} />Reset</button>}</div>
                <div className="card-body">
                  <div className="try-bal"><b>{bal ? usdc(bal.usdc) : "—"}</b><span>USDC</span></div>
                  {shop ? (
                    <div className="try-card">
                      <div className="row" style={{ justifyContent: "space-between" }}><b>{shop.profile?.name ?? `Shop #${shop.id}`}</b><span className={`badge ${full ? "accent" : ""}`}>{full ? <><Gift size={12} />Card full</> : `${have} / ${shop.requiredStamps}`}</span></div>
                      <div className="punches" aria-label={`${have} of ${shop.requiredStamps} punches`}>
                        {Array.from({ length: shop.requiredStamps }, (_, i) => <i key={`${i}-${i < have}`} className={i < have ? (i === pop ? "on pop" : "on") : ""} />)}
                      </div>
                      <div className="mk-mini-foot"><Stamp size={13} />Non-transferable ERC-1155 punches</div>
                    </div>
                  ) : <p className="muted" style={{ margin: "12px 0 0" }}>Pick a shop to see its punch card.</p>}
                  {bal && Object.entries(bal.punches).some(([, n]) => n > 0) && (
                    <div className="try-punchlist">
                      {Object.entries(bal.punches).filter(([, n]) => n > 0).map(([id, n]) => (
                        <div key={id}><span>{shops?.find((s) => s.id === Number(id))?.profile?.name ?? `Shop #${id}`}</span><b className="mono">{n} punch{n === 1 ? "" : "es"}</b></div>
                      ))}
                    </div>
                  )}
                </div>
              </div>

              <div className="card">
                <div className="card-head"><div><div className="card-title">Transactions</div><div className="card-sub">Each one is on Snowtrace; the relayer paid the gas</div></div></div>
                <div className="card-body">
                  {busy && <div className="try-txrow muted"><Loader2 size={13} className="spin" />Waiting for Fuji…</div>}
                  {saved.txs.length ? saved.txs.map((t) => <div key={t.hash} className="try-txrow"><BadgeCheck size={13} /><span>{t.label}</span><TxLink hash={t.hash} /></div>)
                    : !busy && <p className="muted" style={{ margin: 0 }}>Nothing yet.</p>}
                </div>
              </div>

              <div className="try-how">
                <div><Fuel size={14} />Signed in the browser, submitted by the relayer, verified on chain by the secp256r1 precompile (ACP-204).</div>
                <a className="link-quiet" href={GITHUB} target="_blank" rel="noreferrer"><Github size={14} />Source on GitHub</a>
              </div>
            </aside>
          </div>
        </div>
      </section>
    </div>
  );
}

function TryStep({ n, title, done, locked, children }: { n: number; title: string; done: boolean; locked?: boolean; children: ReactNode }) {
  return (
    <li className={`try-step ${locked ? "locked" : ""} ${done ? "done" : ""}`}>
      <span className="mk-n">{done ? <Check size={13} /> : n}</span>
      <div><b>{title}</b>{children}</div>
    </li>
  );
}
