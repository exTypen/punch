// D1 helpers whose atomicity matters. Workers are stateless and run as many isolates, so limits live in D1.
// A D1 batch runs as one transaction and D1 serializes writes, so check-and-insert can't race.

/** Sliding window: at most `limit` hits per `windowMs` per key. Returns false when limited. */
export async function hit(db: D1Database, key: string, limit: number, windowMs: number, now = Date.now()): Promise<boolean> {
  const [, ins] = await db.batch([
    db.prepare("DELETE FROM hits WHERE key = ?1 AND t <= ?2").bind(key, now - windowMs),
    db.prepare("INSERT INTO hits (key, t) SELECT ?1, ?2 WHERE (SELECT COUNT(*) FROM hits WHERE key = ?1) < ?3").bind(key, now, limit),
  ]);
  return ins!.meta.changes > 0;
}

/** Reserves a faucet slot: one drip per address ever, `cap` per UTC day. Returns the refusal reason, or null. */
export async function reserveFaucet(db: D1Database, address: string, day: string, cap: number): Promise<string | null> {
  const r = await db
    .prepare("INSERT INTO faucet (address, day) SELECT ?1, ?2 WHERE (SELECT COUNT(*) FROM faucet WHERE day = ?2) < ?3 ON CONFLICT(address) DO NOTHING")
    .bind(address, day, cap)
    .run();
  if (r.meta.changes > 0) return null;
  return (await db.prepare("SELECT 1 FROM faucet WHERE address = ?").bind(address).first()) ? "account already funded" : "daily faucet cap reached";
}
