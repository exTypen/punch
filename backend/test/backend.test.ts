import { Database } from "bun:sqlite";
import { describe, expect, test } from "bun:test";
import { formatAbiParameters } from "abitype";
import { encodeFunctionData, toEventSelector, toFunctionSelector, type Address } from "viem";
import compiledFactory from "../../contracts/abi/PasskeyAccountFactory.json";
import compiledStampBook from "../../contracts/abi/StampBook.json";
import { erc20Abi, factoryAbi, stampBookAbi } from "../src/abi";
import { MAX_CALLS, validateCalls } from "../src/allowlist";
import { loadEnv } from "../src/env";
import { hit, reserveFaucet } from "../src/ratelimit";

// Minimal D1 shim over bun:sqlite with the same schema as the Worker, so D1 code runs under bun test.
function d1(): D1Database {
  const db = new Database(":memory:");
  db.run(require("node:fs").readFileSync(`${import.meta.dir}/../migrations/0001_init.sql`, "utf8"));
  const stmt = (sql: string, params: any[] = []): any => ({
    bind: (...p: any[]) => stmt(sql, p),
    exec: () => ({ meta: { changes: db.query(sql).run(...params).changes } }),
    run: async () => stmt(sql, params).exec(),
    first: async () => db.query(sql).get(...params) ?? null,
    all: async () => ({ results: db.query(sql).all(...params) }),
  });
  return { prepare: stmt, batch: async (s: any[]) => db.transaction(() => s.map((x) => x.exec()))() } as any;
}

const account = "0x1111111111111111111111111111111111111111" as Address;
const ctx = {
  usdc: "0x5425890298aed601595a70AB815c96711a31Bc65" as Address,
  stampBook: "0x2222222222222222222222222222222222222222" as Address,
};
const other = "0x3333333333333333333333333333333333333333" as Address;
const sb = (functionName: any, args: any) => ({ target: ctx.stampBook, value: "0", data: encodeFunctionData({ abi: stampBookAbi, functionName, args }) });
const usdc = (functionName: any, args: any) => ({ target: ctx.usdc, value: "0", data: encodeFunctionData({ abi: erc20Abi, functionName, args }) });

describe("allowlist", () => {
  test("accepts approve(StampBook) + pay", () => {
    const calls = validateCalls([usdc("approve", [ctx.stampBook, 5_000_000n]), sb("pay", [1n, 5_000_000n])], ctx);
    expect(calls).toHaveLength(2);
    expect(calls[0]!.value).toBe(0n);
  });

  test("accepts redeem, registerShop, updateShop", () => {
    expect(() =>
      validateCalls([
        sb("redeem", [1n]),
        sb("registerShop", [account, 10, 1_000_000n, "https://x/1.json"]),
        sb("updateShop", [1n, 8, 1n, "u"]),
      ], ctx),
    ).not.toThrow();
  });

  test("rejects approve to anyone but StampBook", () => {
    expect(() => validateCalls([usdc("approve", [other, 1n])], ctx)).toThrow("only USDC.approve");
  });

  test("rejects USDC.transfer", () => {
    expect(() => validateCalls([usdc("transfer", [other, 1n])], ctx)).toThrow("only USDC.approve");
  });

  test("rejects StampBook functions outside the list", () => {
    expect(() => validateCalls([sb("setPayout", [1n, other])], ctx)).toThrow("not allowed");
  });

  test("rejects stamp transfers (punches are non-transferable)", () => {
    expect(() => validateCalls([sb("safeTransferFrom", [account, other, 1n, 1n, "0x"])], ctx)).toThrow("not allowed");
    expect(() => validateCalls([sb("safeBatchTransferFrom", [account, other, [1n], [1n], "0x"])], ctx)).toThrow("not allowed");
    expect(() => validateCalls([sb("setApprovalForAll", [other, true])], ctx)).toThrow("not allowed");
  });

  test("rejects unknown target, unknown selector, trailing bytes, native value", () => {
    const pay = sb("pay", [1n, 1n]);
    expect(() => validateCalls([{ ...pay, target: other }], ctx)).toThrow("target not allowed");
    expect(() => validateCalls([{ ...pay, data: "0xdeadbeef" }], ctx)).toThrow("selector");
    expect(() => validateCalls([{ ...pay, data: pay.data + "00" }], ctx)).toThrow("non-canonical");
    expect(() => validateCalls([{ ...pay, value: "1" }], ctx)).toThrow("native value");
  });

  test("rejects malformed input", () => {
    expect(() => validateCalls([], ctx)).toThrow();
    expect(() => validateCalls("x", ctx)).toThrow();
    expect(() => validateCalls(Array(MAX_CALLS + 1).fill(sb("redeem", [1n])), ctx)).toThrow();
    expect(() => validateCalls([{ target: "nope", data: "0x12345678" }], ctx)).toThrow("bad target");
    expect(() => validateCalls([{ target: ctx.stampBook, data: "zz" }], ctx)).toThrow("bad data");
  });

  test("address comparison is case-insensitive", () => {
    expect(() => validateCalls([{ ...sb("redeem", [1n]), target: ctx.stampBook.toUpperCase().replace("0X", "0x") }], ctx)).not.toThrow();
  });
});

describe("rate limit (D1)", () => {
  test("allows up to limit per window, per key", async () => {
    const db = d1();
    expect(await hit(db, "a", 2, 1000, 0)).toBe(true);
    expect(await hit(db, "a", 2, 1000, 10)).toBe(true);
    expect(await hit(db, "a", 2, 1000, 20)).toBe(false);
    expect(await hit(db, "b", 2, 1000, 20)).toBe(true);
  });

  test("window slides", async () => {
    const db = d1();
    expect(await hit(db, "a", 1, 1000, 0)).toBe(true);
    expect(await hit(db, "a", 1, 1000, 999)).toBe(false);
    expect(await hit(db, "a", 1, 1000, 1000)).toBe(true);
  });

  test("faucet: one drip per address, daily cap", async () => {
    const db = d1();
    expect(await reserveFaucet(db, "a", "2026-01-01", 2)).toBeNull();
    expect(await reserveFaucet(db, "a", "2026-01-01", 2)).toBe("account already funded");
    expect(await reserveFaucet(db, "b", "2026-01-01", 2)).toBeNull();
    expect(await reserveFaucet(db, "c", "2026-01-01", 2)).toBe("daily faucet cap reached");
    expect(await reserveFaucet(db, "c", "2026-01-02", 2)).toBeNull();
  });
});

test("hand-typed ABIs match the compiled contracts/abi JSON", () => {
  const types = (ps: any[] = []): any[] => ps.map((p) => ({ type: p.type, components: p.components && types(p.components) }));
  const sig = (i: any) =>
    `${i.type} ${i.type === "event" ? toEventSelector(i) : toFunctionSelector({ ...i, type: "function" })} ` +
    `${formatAbiParameters(types(i.outputs) as any)} ${i.inputs.map((p: any) => (p.indexed ? 1 : 0)).join("")}`;
  for (const [mine, compiled] of [[stampBookAbi, compiledStampBook], [factoryAbi, compiledFactory]] as const) {
    const have = new Set((compiled as any[]).filter((i) => i.name).map(sig));
    expect((mine as readonly any[]).map(sig).filter((s) => !have.has(s))).toEqual([]);
  }
});

describe("loadEnv", () => {
  const good = {
    RPC_URL: "http://localhost",
    RELAYER_PRIVATE_KEY: "0x" + "ab".repeat(32),
    FAUCET_PRIVATE_KEY: "0x" + "cd".repeat(32),
    STAMPBOOK_ADDRESS: ctx.stampBook,
    FACTORY_ADDRESS: other,
    USDC_ADDRESS: ctx.usdc,
    DEPLOY_BLOCK: "123",
  };
  test("loads and parses DEPLOY_BLOCK", () => expect(loadEnv(good).DEPLOY_BLOCK).toBe(123n));
  test("fails fast listing every missing var", () => {
    expect(() => loadEnv({ ...good, RPC_URL: "", FACTORY_ADDRESS: undefined })).toThrow(/RPC_URL is missing[\s\S]*FACTORY_ADDRESS is missing/);
    expect(() => loadEnv({ ...good, RELAYER_PRIVATE_KEY: "0x12" })).toThrow("32-byte hex key");
    expect(() => loadEnv({ ...good, STAMPBOOK_ADDRESS: "REPLACE_ME", DEPLOY_BLOCK: "REPLACE_ME" })).toThrow(/not an address[\s\S]*not a block number/);
  });
});
