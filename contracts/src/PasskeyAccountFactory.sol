// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Create2} from "@openzeppelin/contracts/utils/Create2.sol";
import {PasskeyAccount, Call} from "./PasskeyAccount.sol";

/// @title PasskeyAccountFactory (Punch)
/// @notice Deploys PasskeyAccounts with CREATE2 (salt = keccak256(x, y)) so the address is known before deployment.
contract PasskeyAccountFactory {
    event AccountCreated(address indexed account, bytes32 x, bytes32 y);

    function getAddress(bytes32 x, bytes32 y) public view returns (address) {
        return Create2.computeAddress(_salt(x, y), keccak256(_initCode(x, y)));
    }

    /// @notice Deploy the account for (x, y) if needed. Idempotent: returns the existing account otherwise.
    function createAccount(bytes32 x, bytes32 y) public returns (PasskeyAccount account) {
        address predicted = getAddress(x, y);
        if (predicted.code.length > 0) return PasskeyAccount(payable(predicted));
        account = new PasskeyAccount{salt: _salt(x, y)}(x, y);
        emit AccountCreated(address(account), x, y);
    }

    /// @notice Lazily deploy the account, then run a signed batch through it.
    function createAndExecute(bytes32 x, bytes32 y, Call[] calldata calls, bytes32 r, bytes32 s)
        external
        returns (PasskeyAccount account)
    {
        account = createAccount(x, y);
        account.execute(calls, r, s);
    }

    function _salt(bytes32 x, bytes32 y) internal pure returns (bytes32) {
        return keccak256(abi.encode(x, y));
    }

    function _initCode(bytes32 x, bytes32 y) internal pure returns (bytes memory) {
        return abi.encodePacked(type(PasskeyAccount).creationCode, abi.encode(x, y));
    }
}
