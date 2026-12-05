// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Call, PasskeyAccount} from "../src/PasskeyAccount.sol";

contract MockUSDC is ERC20("USD Coin", "USDC") {
    function decimals() public pure override returns (uint8) {
        return 6;
    }

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}

abstract contract P256Helpers is Test {
    uint256 internal constant N = 0xFFFFFFFF00000000FFFFFFFFFFFFFFFFBCE6FAADA7179E84F3B9CAC2FC632551;

    /// @dev Signs sha256(abi.encode(chainId, account, nonce, calls)) the way the iOS app does; low-s normalized.
    function signCalls(uint256 pk, uint256 chainId, address account, uint256 nonce, Call[] memory calls)
        internal
        pure
        returns (bytes32 r, bytes32 s)
    {
        return signDigest(pk, sha256(abi.encode(chainId, account, nonce, calls)));
    }

    function signDigest(uint256 pk, bytes32 h) internal pure returns (bytes32 r, bytes32 s) {
        (r, s) = vm.signP256(pk, h);
        if (uint256(s) > N / 2) s = bytes32(N - uint256(s));
    }

    function pubKey(uint256 pk) internal pure returns (bytes32 x, bytes32 y) {
        (uint256 ux, uint256 uy) = vm.publicKeyP256(pk);
        return (bytes32(ux), bytes32(uy));
    }

    function one(address target, bytes memory data) internal pure returns (Call[] memory calls) {
        calls = new Call[](1);
        calls[0] = Call(target, 0, data);
    }
}
