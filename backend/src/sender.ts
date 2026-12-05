import { DurableObject } from "cloudflare:workers";
import { BaseError, createWalletClient, http, nonceManager, type Address, type Hex, type WalletClient } from "viem";
import { privateKeyToAccount } from "viem/accounts";
import { avalancheFuji } from "viem/chains";
import { loadEnv, rpcTransport } from "./env";

export type Signer = "relayer" | "faucet";

/**
 * Every transaction is signed and sent here, one Durable Object instance per signer (idFromName(signer)).
 * Why: Worker isolates are many and stateless, so two concurrent requests that each fetched the pending
 * nonce would sign the same nonce, and a slightly higher fee could silently replace the first tx whose
 * hash we already returned. A Durable Object is a single instance worldwide, so viem's in-memory
 * nonceManager (local increments, reset to the chain's pending nonce on send errors) is correct again,
 * exactly as it was in the single Bun process.
 */
export class Sender extends DurableObject<Record<string, unknown>> {
  #wallet?: WalletClient;

  async send(signer: Signer, tx: { to: Address; data: Hex }): Promise<Hex> {
    const env = loadEnv(this.env);
    this.#wallet ??= createWalletClient({
      chain: avalancheFuji,
      transport: rpcTransport(env.RPC_URL),
      account: privateKeyToAccount(signer === "relayer" ? env.RELAYER_PRIVATE_KEY : env.FAUCET_PRIVATE_KEY, { nonceManager }),
    });
    try {
      return await this.#wallet.sendTransaction({ ...tx, account: this.#wallet.account!, chain: avalancheFuji });
    } catch (e) {
      // Only the message survives the RPC boundary; keep it short like the Bun version.
      throw new Error(e instanceof BaseError ? e.shortMessage : String(e));
    }
  }
}
