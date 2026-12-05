// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {ERC1155Holder} from "@openzeppelin/contracts/token/ERC1155/utils/ERC1155Holder.sol";
import {IERC1271} from "@openzeppelin/contracts/interfaces/IERC1271.sol";

struct Call {
    address target;
    uint256 value;
    bytes data;
}

/// @title PasskeyAccount (Punch)
/// @notice Minimal smart account owned by a P-256 (secp256r1) public key, e.g. a Secure Enclave passkey.
/// Signatures are checked by the ACP-204 precompile at 0x100. Anyone (a relayer) may submit a signed batch.
contract PasskeyAccount is ERC1155Holder, IERC1271 {
    /// @dev ACP-204 / RIP-7212 secp256r1 verification precompile.
    address internal constant P256_VERIFIER = address(0x100);
    /// @dev secp256r1 curve order n / 2. Signatures with s above this are rejected (malleability).
    uint256 internal constant P256_N_DIV_2 = 0x7FFFFFFF800000007FFFFFFFFFFFFFFFDE737D56D38BCF4279DCE5617E3192A8;

    bytes32 public immutable ownerX;
    bytes32 public immutable ownerY;
    uint256 public nonce;

    event Executed(uint256 indexed nonce, uint256 calls);

    error InvalidSignature();
    error HighS();
    error CallFailed(uint256 index);

    constructor(bytes32 x, bytes32 y) {
        ownerX = x;
        ownerY = y;
    }

    receive() external payable {}

    /// @notice Hash the owner signs: the device signs these bytes with ECDSA-P256-SHA256, so the
    /// signed digest is sha256(abi.encode(chainId, account, nonce, calls)).
    function digest(uint256 nonce_, Call[] calldata calls) public view returns (bytes32) {
        return sha256(abi.encode(block.chainid, address(this), nonce_, calls));
    }

    /// @notice Run `calls` in order. Reverts on bad signature, high s or any failing call (bubbling its revert data).
    function execute(Call[] calldata calls, bytes32 r, bytes32 s) external {
        uint256 n = nonce;
        _verify(digest(n, calls), r, s);
        nonce = n + 1;
        emit Executed(n, calls.length);

        for (uint256 i; i < calls.length; ++i) {
            (bool ok, bytes memory ret) = calls[i].target.call{value: calls[i].value}(calls[i].data);
            if (!ok) {
                if (ret.length == 0) revert CallFailed(i);
                assembly ("memory-safe") {
                    revert(add(ret, 32), mload(ret))
                }
            }
        }
    }

    /// @notice EIP-1271. `signature` is abi.encode(r, s) over sha256(hash), i.e. the device signs the 32 hash bytes.
    function isValidSignature(bytes32 hash, bytes calldata signature) external view returns (bytes4) {
        if (signature.length != 64) return 0xffffffff;
        (bytes32 r, bytes32 s) = abi.decode(signature, (bytes32, bytes32));
        if (uint256(s) > P256_N_DIV_2 || !_p256(sha256(abi.encodePacked(hash)), r, s)) return 0xffffffff;
        return IERC1271.isValidSignature.selector;
    }

    function _verify(bytes32 h, bytes32 r, bytes32 s) internal view {
        if (uint256(s) > P256_N_DIV_2) revert HighS();
        if (!_p256(h, r, s)) revert InvalidSignature();
    }

    function _p256(bytes32 h, bytes32 r, bytes32 s) internal view returns (bool) {
        (bool ok, bytes memory ret) = P256_VERIFIER.staticcall(abi.encode(h, r, s, ownerX, ownerY));
        return ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }
}
