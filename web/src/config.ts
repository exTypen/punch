import { zeroAddress, type Address } from "viem";

// Every network constant the web app uses lives here (mirrors deployments.json).
export const STAMPBOOK: Address = "0xF8250a94a7D585aF770314C6d88eaB772c017e22";
export const FACTORY: Address = "0x61b8a2fF4c720F69B839b8bF6d22E0Cd0abba71c";
export const DEPLOY_BLOCK = 62123202n; // StampBook deploy block, lower bound for log scans

export const USDC: Address = "0x5425890298aed601595a70AB815c96711a31Bc65"; // Circle USDC on Fuji
export const RPC_URL = "https://api.avax-test.network/ext/bc/C/rpc";
export const EXPLORER = "https://testnet.snowtrace.io";
export const API_URL = (import.meta.env.VITE_API_URL ?? "http://localhost:8787").replace(/\/$/, "");
export const GITHUB = "https://github.com/exTypen/punch";

export const deployed = STAMPBOOK !== zeroAddress;
