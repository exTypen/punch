import { parseAbi } from "viem";

// Human-readable ABIs so viem infers types (JSON imports widen to `string` and lose them).
// test/backend.test.ts checks every entry against the compiled contracts/abi/*.json, so they can't drift.

export const callTuple = "(address target, uint256 value, bytes data)[]";

export const stampBookAbi = parseAbi([
  "function registerShop(address payout, uint32 requiredStamps, uint256 minPurchase, string uri) returns (uint256 shopId)",
  "function updateShop(uint256 shopId, uint32 requiredStamps, uint256 minPurchase, string uri)",
  "function setPayout(uint256 shopId, address payout)",
  "function pay(uint256 shopId, uint256 amount)",
  "function redeem(uint256 shopId) returns (uint256 redemptionId)",
  "struct Shop { address owner; address payout; uint32 requiredStamps; uint256 minPurchase; string uri; }",
  "function shops(uint256 shopId) view returns (Shop)",
  "error UnknownShop(uint256 shopId)",
  "function balanceOf(address account, uint256 id) view returns (uint256)",
  "function balanceOfBatch(address[] accounts, uint256[] ids) view returns (uint256[])",
  "function safeTransferFrom(address from, address to, uint256 id, uint256 value, bytes data)",
  "function safeBatchTransferFrom(address from, address to, uint256[] ids, uint256[] values, bytes data)",
  "function setApprovalForAll(address operator, bool approved)",
  "event Paid(uint256 indexed shopId, address indexed customer, uint256 amount, bool stamped)",
  "event Redeemed(uint256 indexed shopId, address indexed customer, uint256 indexed redemptionId)",
]);

export const factoryAbi = parseAbi([
  "function getAddress(bytes32 x, bytes32 y) view returns (address)",
  `function createAndExecute(bytes32 x, bytes32 y, ${callTuple} calls, bytes32 r, bytes32 s) returns (address account)`,
]);

export const erc20Abi = parseAbi([
  "function approve(address spender, uint256 amount) returns (bool)",
  "function transfer(address to, uint256 amount) returns (bool)",
  "function balanceOf(address owner) view returns (uint256)",
]);
