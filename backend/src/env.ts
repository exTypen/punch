import { fallback, http } from "viem";

// RPC_URL is a comma-separated list; viem falls back to the next URL when one fails or rate-limits.
export const rpcTransport = (rpc: string) => fallback(rpc.split(",").map((u) => http(u.trim(), { timeout: 8_000, retryCount: 1 })));

import { isAddress, type Address, type Hex } from "viem";

export type Env = {
  RPC_URL: string;
  RELAYER_PRIVATE_KEY: Hex;
  FAUCET_PRIVATE_KEY: Hex;
  STAMPBOOK_ADDRESS: Address;
  FACTORY_ADDRESS: Address;
  USDC_ADDRESS: Address;
  DEPLOY_BLOCK: bigint;
};

/** Reads and validates config (Worker vars + secrets); throws listing every missing or malformed variable. */
export function loadEnv(src: Record<string, unknown>): Env {
  const errors: string[] = [];
  const req = (k: string) => {
    const v = typeof src[k] === "string" ? src[k].trim() : undefined;
    if (!v) errors.push(`${k} is missing`);
    return v ?? "";
  };
  const addr = (k: string) => {
    const v = req(k);
    if (v && !isAddress(v)) errors.push(`${k} is not an address`);
    return v as Address;
  };
  const key = (k: string) => {
    const v = req(k);
    if (v && !/^0x[0-9a-fA-F]{64}$/.test(v)) errors.push(`${k} is not a 32-byte hex key`);
    return v as Hex;
  };

  const env: Env = {
    RPC_URL: req("RPC_URL"),
    RELAYER_PRIVATE_KEY: key("RELAYER_PRIVATE_KEY"),
    FAUCET_PRIVATE_KEY: key("FAUCET_PRIVATE_KEY"),
    STAMPBOOK_ADDRESS: addr("STAMPBOOK_ADDRESS"),
    FACTORY_ADDRESS: addr("FACTORY_ADDRESS"),
    USDC_ADDRESS: addr("USDC_ADDRESS"),
    DEPLOY_BLOCK: 0n,
  };
  const block = req("DEPLOY_BLOCK");
  if (/^\d+$/.test(block)) env.DEPLOY_BLOCK = BigInt(block);
  else if (block) errors.push("DEPLOY_BLOCK is not a block number");
  if (errors.length) throw new Error(`Invalid environment:\n  ${errors.join("\n  ")}`);
  return env;
}
