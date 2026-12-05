import { useEffect, useRef, useState, type ReactNode } from "react";
import {
  ArrowDown, ArrowRight, BadgeCheck, Coffee, Coins, ExternalLink, Fingerprint, Fuel, Gift, KeyRound, MapPin,
  QrCode, RefreshCw, ScanFace, ShieldCheck, Stamp, Timer, Zap,
} from "lucide-react";
import { formatUnits } from "viem";
import { fetchShops, readCounts, recentActivity, client, type Activity, type Shop } from "./chain";
import { API_URL, EXPLORER, GITHUB, STAMPBOOK, deployed } from "./config";

type Load<T> = { s: "loading" } | { s: "ok"; v: T } | { s: "error"; msg: string } | { s: "off" };

const scrollTo = (id: string) => document.getElementById(id)?.scrollIntoView({ behavior: "smooth", block: "start" });
export const short = (a: string) => `${a.slice(0, 6)}…${a.slice(-4)}`;
export const usdc = (v: bigint | string) => Number(formatUnits(BigInt(v), 6)).toLocaleString("en-US", { maximumFractionDigits: 2 });
export const errText = (e: unknown) => (e as { shortMessage?: string }).shortMessage ?? (e as Error).message ?? String(e);

function useLoad<T>(fn: () => Promise<T>, enabled = true, deps: unknown[] = []): [Load<T>, () => void] {
  const [st, set] = useState<Load<T>>(enabled ? { s: "loading" } : { s: "off" });
  const [n, setN] = useState(0);
  useEffect(() => {
    if (!enabled) return;
    let live = true;
    set({ s: "loading" });
    fn().then((v) => live && set({ s: "ok", v }), (e) => live && set({ s: "error", msg: errText(e) }));
    return () => { live = false; };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [n, enabled, ...deps]);
  return [st, () => setN((x) => x + 1)];
}

/** Becomes true once visible, so reveal animations start when they enter the viewport. */
function useInView<T extends Element>() {
  const ref = useRef<T>(null);
  const [seen, setSeen] = useState(false);
  useEffect(() => {
    const el = ref.current;
    if (!el || seen) return;
    const io = new IntersectionObserver(([e]) => e?.isIntersecting && (setSeen(true), io.disconnect()), { threshold: 0.15 });
    io.observe(el);
    return () => io.disconnect();
  }, [seen]);
  return [ref, seen] as const;
}

function Reveal({ children, delay = 0, className = "" }: { children: ReactNode; delay?: number; className?: string }) {
  const [ref, seen] = useInView<HTMLDivElement>();
  return <div ref={ref} className={`mk-reveal ${seen ? "in" : ""} ${className}`} style={{ transitionDelay: `${delay}ms` }}>{children}</div>;
}

export const Github = ({ size = 16 }: { size?: number }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill="currentColor" aria-hidden className="lucide"><path d="M12 .5a11.5 11.5 0 0 0-3.64 22.41c.58.1.79-.25.79-.56v-2c-3.2.7-3.88-1.37-3.88-1.37-.52-1.33-1.28-1.69-1.28-1.69-1.05-.71.08-.7.08-.7 1.16.08 1.77 1.19 1.77 1.19 1.03 1.77 2.7 1.26 3.36.96.1-.75.4-1.26.73-1.55-2.55-.29-5.24-1.28-5.24-5.68 0-1.26.45-2.28 1.19-3.09-.12-.29-.52-1.46.11-3.05 0 0 .97-.31 3.17 1.18a11 11 0 0 1 5.77 0c2.2-1.49 3.17-1.18 3.17-1.18.63 1.59.23 2.76.11 3.05.74.81 1.19 1.83 1.19 3.09 0 4.41-2.69 5.38-5.26 5.67.41.36.78 1.06.78 2.14v3.17c0 .31.21.67.8.56A11.5 11.5 0 0 0 12 .5Z" /></svg>
);

export const Mark = () => <span className="brand-mark" aria-hidden><Coffee size={15} strokeWidth={2.4} /></span>;

/** Phone frame with an app screenshot; falls back to a drawn placeholder until public/screens/*.png exists. */
function Phone({ src, label, className = "" }: { src: string; label: string; className?: string }) {
  const [ok, setOk] = useState(true);
  return (
    <div className={`phone ${className}`}>
      <div className="phone-screen">
        {ok ? (
          <img src={src} alt={`Punch app: ${label} screen`} onError={() => setOk(false)} />
        ) : (
          <div className="phone-ph" aria-label={`${label} screen, screenshot coming soon`}>
            <span className="phone-ph-mark"><Coffee size={22} /></span>
            <b>{label}</b>
            <div className="punches sm" aria-hidden>{Array.from({ length: 8 }, (_, i) => <i key={i} className={i < 5 ? "on" : ""} />)}</div>
            <span className="phone-ph-note">Screenshot coming soon</span>
          </div>
        )}
      </div>
    </div>
  );
}

export default function App() {
  const [scrolled, setScrolled] = useState(false);
  useEffect(() => {
    const on = () => setScrolled(window.scrollY > 8);
    on();
    window.addEventListener("scroll", on, { passive: true });
    return () => window.removeEventListener("scroll", on);
  }, []);

  const [shops, reloadShops] = useLoad(fetchShops);
  const [counts, reloadCounts] = useLoad(readCounts, deployed);
  const [activity, reloadActivity] = useLoad(() => recentActivity(10), deployed);
  const [block, setBlock] = useState<Load<bigint>>({ s: "loading" });
  useEffect(() => client.watchBlockNumber({
    pollingInterval: 4000, emitOnBegin: true,
    onBlockNumber: (v) => setBlock({ s: "ok", v }),
    onError: (e) => setBlock({ s: "error", msg: errText(e) }),
  }), []);
  const refresh = () => { reloadShops(); reloadCounts(); reloadActivity(); };

  const shopName = (id: number) => (shops.s === "ok" && shops.v.find((x) => x.id === id)?.profile?.name) || `Shop #${id}`;

  return (
    <div className="mk">
      <header className={scrolled ? "mk-nav scrolled" : "mk-nav"}>
        <div className="mk-wrap mk-nav-in">
          <a href="#" className="brand plain" onClick={(e) => (e.preventDefault(), window.scrollTo({ top: 0, behavior: "smooth" }))}><Mark />punch</a>
          <nav className="mk-links">
            <button onClick={() => scrollTo("how")}>How it works</button>
            <button onClick={() => scrollTo("avalanche")}>Why Avalanche</button>
            <button onClick={() => scrollTo("network")}>Live network</button>
            <button onClick={() => scrollTo("shops")}>Shops</button>
            <button onClick={() => scrollTo("try")}>Try it</button>
          </nav>
          <a className="btn ghost mk-pill" href={GITHUB} target="_blank" rel="noreferrer"><Github size={15} />GitHub</a>
        </div>
      </header>

      {/* ---------------- hero */}
      <section className="mk-hero">
        <div className="mk-sky" aria-hidden />
        <div className="mk-wrap mk-hero-in">
          <span className="mk-badge"><i className="dot" />On Avalanche Fuji C-Chain · real USDC</span>
          <h1>One punch card for every coffee shop.</h1>
          <p className="mk-lede">Scan the shop's QR and pay in USDC. The same transaction pays the shop and stamps a punch on your card. Collect enough and the coffee is on the house. Your wallet is Face ID: no seed phrase, no gas.</p>
          <div className="mk-cta">
            <a className="btn primary mk-pill lg" href="/try">Try it in your browser <ArrowRight size={16} /></a>
            <button className="ghost mk-pill lg" onClick={() => scrollTo("network")}>See the live network <ArrowDown size={16} /></button>
          </div>
          <ul className="mk-works">
            <li className="k">Built on</li>
            <li><span className="chip-ic"><ScanFace size={14} /></span>Passkeys (ACP-204)</li>
            <li><span className="chip-ic"><Fuel size={14} /></span>Gasless relay</li>
            <li><span className="chip-ic"><Coins size={14} /></span>USDC</li>
            <li><span className="chip-ic"><Stamp size={14} /></span>ERC-1155</li>
          </ul>
          <div className="phones">
            <Phone src="/screens/pay.png" label="Pay" className="side l" />
            <Phone src="/screens/home.png" label="Cards" className="main" />
            <Phone src="/screens/card.png" label="Redeem" className="side r" />
          </div>
        </div>
      </section>

      {/* ---------------- how it works */}
      <section className="mk-section" id="how">
        <div className="mk-wrap">
          <Reveal className="mk-head center">
            <span className="mk-eyebrow">How it works</span>
            <h2>Scan, pay, punch, redeem.</h2>
            <p>One app for every shop that joins. Each shop sets how many punches earn a free item and the minimum purchase that counts.</p>
          </Reveal>
          <ol className="mk-steps">
            <Step n={1} title="Scan" text="Point the camera at the QR code at the counter. It names the shop and, if the shop set one, the amount." delay={0}>
              <div className="mk-mini">
                <div className="qr-box"><QrCode size={64} strokeWidth={1.4} /></div>
                <div className="mk-mini-foot"><span className="mono">punch://pay?shop=…</span></div>
              </div>
            </Step>
            <Step n={2} title="Pay" text="Confirm with Face ID. USDC goes straight to the shop's payout address; a relayer pays the gas." delay={80}>
              <div className="mk-mini">
                <div className="mk-mini-row"><span>Pay with Face ID</span><span className="icon-chip sm"><ScanFace size={14} /></span></div>
                <div className="mk-mini-row"><span className="muted">Currency</span><b className="mono">USDC</b></div>
                <div className="mk-mini-row"><span className="muted">Network fee</span><b className="mono">paid by relayer</b></div>
                <div className="mk-mini-foot"><Zap size={13} />One transaction</div>
              </div>
            </Step>
            <Step n={3} title="Punch" text="If the purchase meets the shop's minimum, the same transaction mints one punch to your card." delay={160}>
              <div className="mk-mini">
                <div className="mk-mini-row"><span>Your card</span><span className="badge good">+1 punch</span></div>
                <div className="punches anim" aria-hidden>{Array.from({ length: 10 }, (_, i) => <i key={i} className={i < 6 ? "on" : i === 6 ? "new" : ""} />)}</div>
                <div className="mk-mini-foot"><Stamp size={13} />Non-transferable ERC-1155</div>
              </div>
            </Step>
            <Step n={4} title="Redeem" text="Card full? Redeem at the counter. The punches are burned on chain and the shop sees it instantly." delay={240}>
              <div className="mk-mini">
                <div className="mk-mini-row"><span>Card full</span><span className="badge accent"><Gift size={12} />Free item</span></div>
                <div className="punches" aria-hidden>{Array.from({ length: 10 }, (_, i) => <i key={i} className="on" />)}</div>
                <div className="mk-mini-foot"><BadgeCheck size={13} />Punches burned on chain</div>
              </div>
            </Step>
          </ol>
        </div>
      </section>

      {/* ---------------- try it */}
      <section className="mk-section tight" id="try">
        <div className="mk-wrap">
          <Reveal>
            <div className="mk-dark insight try-band">
              <div>
                <span className="insight-tag"><Zap size={14} />Live demo</span>
                <h2>Try it in your browser, on the real contracts.</h2>
                <p>Create a browser wallet, get 5 test USDC from the faucet, open a shop or pick one, pay twice and redeem a free item. Every step is a real Fuji transaction; the relayer pays the gas. About two minutes.</p>
                <div className="mk-cta" style={{ justifyContent: "flex-start", marginTop: 24 }}><a className="btn primary mk-pill lg" href="/try">Start the demo <ArrowRight size={16} /></a></div>
              </div>
              <ol className="try-band-steps">
                {["Create a browser wallet", "Pick or open a shop", "Pay 1.50 USDC, get a punch", "Redeem the full card"].map((t, i) => <li key={t}><span className="mk-n">{i + 1}</span>{t}</li>)}
              </ol>
            </div>
          </Reveal>
        </div>
      </section>

      {/* ---------------- why avalanche */}
      <section className="mk-section tight" id="avalanche">
        <div className="mk-wrap">
          <Reveal className="mk-head">
            <span className="mk-eyebrow">Why Avalanche</span>
            <h2>Checkout speed, with a wallet that is just your face.</h2>
            <p>A loyalty card only works if paying is as fast as tapping a bank card. C-Chain gives Punch the pieces to get there without a custodian.</p>
          </Reveal>
          <div className="mk-who">
            <Reveal><div className="mk-card"><span className="icon-chip"><KeyRound size={16} /></span><b>Passkeys verified on chain</b><p>ACP-204 adds a secp256r1 precompile to C-Chain, so the account contract checks the iPhone's P-256 Face ID signature directly.</p></div></Reveal>
            <Reveal delay={80}><div className="mk-card"><span className="icon-chip"><Fuel size={16} /></span><b>Gasless for customers</b><p>A relayer submits each signed call and pays the AVAX gas. Customers never buy AVAX or see a gas prompt.</p></div></Reveal>
            <Reveal delay={160}><div className="mk-card"><span className="icon-chip"><Coins size={16} /></span><b>Real USDC</b><p>Payments use Circle's USDC on Fuji. The contract moves it straight to the shop and never holds any.</p></div></Reveal>
            <Reveal delay={240}><div className="mk-card"><span className="icon-chip"><Timer size={16} /></span><b>Sub-second finality</b><p>The payment is final before the barista finishes the cup, so the punch and the free item are never "pending".</p></div></Reveal>
          </div>
        </div>
      </section>

      {/* ---------------- passkey (dark) */}
      <section className="mk-section tight">
        <div className="mk-wrap">
          <div className="mk-dark insight">
            <div>
              <span className="insight-tag"><Fingerprint size={14} />Wallet</span>
              <h2>The key never leaves the Secure Enclave.</h2>
              <p>The app creates a P-256 key in the iPhone's Secure Enclave, behind Face ID. Its public key owns a small smart account whose address is known before it is deployed. Every action is signed on the device and checked on chain.</p>
              <ul className="mk-dark-list">
                <li><ShieldCheck size={14} />No seed phrase, no browser extension, no third-party wallet SDK</li>
                <li><ShieldCheck size={14} />Nonce, chain id and low-s checks stop replays and malleable signatures</li>
                <li><ShieldCheck size={14} />The relayer can only submit calls the account signed</li>
              </ul>
            </div>
            <div className="pk">
              <div className="pk-label">secp256r1 precompile · <span className="mono">0x…0100</span></div>
              <div className="pk-in">
                {["hash", "r", "s", "x", "y"].map((k) => <div key={k}><b className="mono">{k}</b><span>32 B</span></div>)}
              </div>
              <div className="pk-arrow"><ArrowDown size={16} /></div>
              <div className="pk-out"><span className="mono">0x…01</span><span>valid signature, the call runs</span></div>
              <div className="pk-flow">
                <span><ScanFace size={14} />Face ID signs</span><ArrowRight size={14} />
                <span><Fuel size={14} />Relayer submits</span><ArrowRight size={14} />
                <span><BadgeCheck size={14} />C-Chain verifies</span>
              </div>
            </div>
          </div>
        </div>
      </section>

      {/* ---------------- live network */}
      <section className="mk-section tight" id="network">
        <div className="mk-wrap">
          <Reveal className="mk-head">
            <span className="mk-eyebrow">Live network</span>
            <h2>Read straight from Fuji, right now.</h2>
            <p>Numbers below come from the StampBook contract and the Punch backend as this page loads. Nothing here is precomputed.</p>
          </Reveal>
          <div className="mk-stats">
            <Stat label="shops registered on chain" v={counts} show={(c) => c.shops.toString()} />
            <Stat label="shops listed in the directory" v={shops} show={(s) => s.length.toString()} />
            <Stat label="free items redeemed, all time" v={counts} show={(c) => c.redemptions.toString()} />
            <Stat label="latest Fuji C-Chain block" v={block} show={(b) => b.toLocaleString("en-US")} live />
          </div>

          <div className="card activity">
            <div className="card-head">
              <div>
                <div className="card-title">Recent activity</div>
                <div className="card-sub">
                  Paid and Redeemed events from{" "}
                  {deployed ? <a href={`${EXPLORER}/address/${STAMPBOOK}`} target="_blank" rel="noreferrer" className="mono">{short(STAMPBOOK)}</a> : "StampBook"}
                  {activity.s === "ok" && <> · newest first, {activity.v.scanned === null ? "all time" : `last ${activity.v.scanned.toLocaleString("en-US")} blocks`}</>}
                </div>
              </div>
              <button className="ghost sm" onClick={refresh} disabled={activity.s === "loading" || shops.s === "loading"}><RefreshCw size={13} />Refresh</button>
            </div>
            <div className="card-body flush">
              <ActivityTable a={activity} shopName={shopName} />
            </div>
          </div>
        </div>
      </section>

      {/* ---------------- shops */}
      <section className="mk-section tight" id="shops">
        <div className="mk-wrap">
          <Reveal className="mk-head">
            <span className="mk-eyebrow">Shops</span>
            <h2>Where your card works.</h2>
            <p>Every shop below is registered on chain; its rules come from the contract, its name and address from the shop's own signed profile.</p>
          </Reveal>
          <ShopList shops={shops} />
        </div>
      </section>

      {/* ---------------- final call */}
      <section className="mk-final">
        <div className="mk-sky" aria-hidden />
        <div className="mk-wrap mk-final-in">
          <h2>Open source, from contract to counter.</h2>
          <p>Contracts, relayer, iOS app and this page are all on GitHub.</p>
          <div className="mk-cta"><a className="btn primary mk-pill lg" href={GITHUB} target="_blank" rel="noreferrer"><Github size={16} />View on GitHub</a></div>
        </div>
      </section>

      <footer className="mk-wrap mk-foot">
        <span className="brand plain small"><Mark />punch</span>
        <span className="row" style={{ gap: 6 }}><span className="mock">Avalanche Fuji testnet</span><span className="mock">Circle test USDC</span></span>
        <a className="link-quiet" href={GITHUB} target="_blank" rel="noreferrer"><Github size={14} />github.com/exTypen/punch</a>
      </footer>
    </div>
  );
}

function Step({ n, title, text, delay, children }: { n: number; title: string; text: string; delay: number; children: ReactNode }) {
  return (
    <Reveal delay={delay}>
      <li className="mk-step">
        <div className="mk-vis">{children}</div>
        <div className="mk-step-t"><span className="mk-n">{n}</span><div><b>{title}</b><p>{text}</p></div></div>
      </li>
    </Reveal>
  );
}

function Stat<T>({ label, v, show, live }: { label: string; v: Load<T>; show: (x: T) => string; live?: boolean }) {
  const why = v.s === "off" ? "contracts not deployed yet" : v.s === "error" ? "unavailable right now" : null;
  return (
    <div className="mk-stat">
      <b className={v.s === "ok" ? "" : "dim"}>{v.s === "ok" ? show(v.v) : "—"}</b>
      <span>{live && v.s === "ok" && <i className="dot" />}{label}{why && <em> · {why}</em>}</span>
    </div>
  );
}

function ActivityTable({ a, shopName }: { a: Load<{ items: Activity[] }>; shopName: (id: number) => string }) {
  if (a.s === "off") return <Empty title="Contracts not deployed yet">Activity appears here as soon as StampBook is live on Fuji.</Empty>;
  if (a.s === "loading") return <Empty title="Reading Fuji…">Scanning recent blocks for payments and redemptions.</Empty>;
  if (a.s === "error") return <Empty title="Could not reach the Fuji RPC">{a.msg.slice(0, 140)}</Empty>;
  if (!a.v.items.length) return <Empty title="No payments yet">No Paid or Redeemed events in the recent blocks. The first coffee is still to be bought.</Empty>;
  return (
    <table>
      <thead><tr><th>Event</th><th>Shop</th><th>Customer</th><th className="r">Amount</th><th className="r">Block</th><th className="r">Transaction</th></tr></thead>
      <tbody>
        {a.v.items.map((e) => (
          <tr key={`${e.tx}-${e.kind}-${e.shopId}`}>
            <td>{e.kind === "Paid" ? <span className="badge good"><Coins size={12} />Paid{e.stamped && " +1 punch"}</span> : <span className="badge accent"><Gift size={12} />Redeemed</span>}</td>
            <td className="cell-main">{shopName(e.shopId)}</td>
            <td><a className="mono" href={`${EXPLORER}/address/${e.customer}`} target="_blank" rel="noreferrer">{short(e.customer)}</a></td>
            <td className="r mono">{e.amount !== undefined ? `${usdc(e.amount)} USDC` : "—"}</td>
            <td className="r mono muted">{e.block.toString()}</td>
            <td className="r"><a className="mono" href={`${EXPLORER}/tx/${e.tx}`} target="_blank" rel="noreferrer">{short(e.tx)} <ExternalLink size={11} /></a></td>
          </tr>
        ))}
      </tbody>
    </table>
  );
}

function ShopList({ shops }: { shops: Load<Shop[]> }) {
  if (shops.s === "loading") return <div className="card"><Empty title="Loading shops…" /></div>;
  if (shops.s === "error") return <div className="card"><Empty title="Shop directory unavailable">Could not reach the Punch backend at <span className="mono">{API_URL}</span>.</Empty></div>;
  if (shops.s !== "ok" || !shops.v.length) return <div className="card"><Empty title="No shops yet">The first shop to register from the app shows up here.</Empty></div>;
  return (
    <div className="shop-grid">
      {shops.v.map((s) => {
        const name = s.profile?.name || `Shop #${s.id}`;
        return (
          <article key={s.id} className="mk-card shop">
            <div className="shop-top">
              {s.profile?.logoUrl ? <img className="shop-logo" src={s.profile.logoUrl} alt="" /> : <span className="shop-logo">{name.slice(0, 1).toUpperCase()}</span>}
              <div>
                <b>{name}</b>
                {s.profile?.address && <div className="shop-addr"><MapPin size={12} />{s.profile.address}</div>}
              </div>
            </div>
            {s.profile?.description && <p>{s.profile.description}</p>}
            <div className="shop-rule">
              <span><Stamp size={13} />{s.requiredStamps} punches for a free item</span>
              <span className="muted">min. {usdc(s.minPurchase)} USDC</span>
            </div>
            <a className="shop-link mono" href={`${EXPLORER}/address/${s.payout}`} target="_blank" rel="noreferrer">payout {short(s.payout)} <ExternalLink size={11} /></a>
          </article>
        );
      })}
    </div>
  );
}

export const Empty = ({ title, children }: { title: string; children?: ReactNode }) => (
  <div className="empty">
    <div className="empty-title">{title}</div>
    {children}
  </div>
);
