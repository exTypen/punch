import { decodeFunctionData, encodeFunctionData, isAddress, isAddressEqual, isHex, type Abi, type Address, type Hex } from "viem";
import { erc20Abi, stampBookAbi } from "./abi";

export type Call = { target: Address; value: bigint; data: Hex };
export type Ctx = { usdc: Address; stampBook: Address };

export const MAX_CALLS = 8;
const STAMPBOOK_FNS = new Set(["pay", "redeem", "registerShop", "updateShop"]);

export class RejectedCall extends Error {}

function decodeStrict(abi: Abi, data: Hex) {
  let d;
  try {
    d = decodeFunctionData({ abi, data });
  } catch {
    throw new RejectedCall("unknown function selector");
  }
  // Re-encode so trailing bytes or non-canonical encodings cannot slip through.
  if (encodeFunctionData({ abi, functionName: d.functionName, args: d.args } as any).toLowerCase() !== data.toLowerCase())
    throw new RejectedCall("non-canonical calldata");
  return d as { functionName: string; args: readonly unknown[] };
}

/** Parses untrusted JSON calls and enforces the relay allowlist. Throws RejectedCall. */
export function validateCalls(raw: unknown, ctx: Ctx): Call[] {
  if (!Array.isArray(raw) || raw.length === 0 || raw.length > MAX_CALLS)
    throw new RejectedCall(`calls must be an array of 1..${MAX_CALLS}`);

  return raw.map((c, i) => {
    const where = `call ${i}`;
    if (typeof c !== "object" || c === null) throw new RejectedCall(`${where}: not an object`);
    const { target, value = "0", data } = c as Record<string, unknown>;
    if (typeof target !== "string" || !isAddress(target)) throw new RejectedCall(`${where}: bad target`);
    if (typeof data !== "string" || !isHex(data) || data.length < 10) throw new RejectedCall(`${where}: bad data`);
    let v: bigint;
    try {
      v = BigInt(value as string);
    } catch {
      throw new RejectedCall(`${where}: bad value`);
    }
    if (v !== 0n) throw new RejectedCall(`${where}: native value not allowed`);

    if (isAddressEqual(target, ctx.usdc)) {
      const d = decodeStrict(erc20Abi, data);
      if (d.functionName !== "approve" || !isAddressEqual(d.args[0] as Address, ctx.stampBook))
        throw new RejectedCall(`${where}: only USDC.approve(StampBook) allowed`);
    } else if (isAddressEqual(target, ctx.stampBook)) {
      const d = decodeStrict(stampBookAbi, data);
      if (!STAMPBOOK_FNS.has(d.functionName)) throw new RejectedCall(`${where}: StampBook.${d.functionName} not allowed`);
    } else {
      throw new RejectedCall(`${where}: target not allowed`);
    }
    return { target, value: v, data };
  });
}
