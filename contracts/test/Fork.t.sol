// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import {StampBook} from "../src/StampBook.sol";
import {Call} from "../src/PasskeyAccount.sol";
import {PasskeyAccountFactory} from "../src/PasskeyAccountFactory.sol";
import {P256Helpers} from "./Base.t.sol";

/// @notice Fuji fork tests. Need network access; skip offline with `SKIP_FORK=true forge test`
/// (or `forge test --no-match-contract Fork`). RPC from FUJI_RPC_URL, default: public Fuji endpoint.
contract ForkTest is P256Helpers {
    address constant FUJI_USDC = 0x5425890298aed601595a70AB815c96711a31Bc65;
    string rpcUrl;

    // Same fixed vector as PasskeyAccountTest: Python `cryptography`, SECP256R1, low-s,
    // message "punch p256 test vector".
    bytes32 constant V_HASH = 0xa4d466052f984c2dbe118a449b7e014ff327e2205a6f825d99883d9306bc114a;
    bytes32 constant V_R = 0xc7bb59a34a1b7832165b03909bded3d3054f7df7fc836adf3b2b0e50a71b21b1;
    bytes32 constant V_S = 0x0d12ce1b58d8ea141b227ff9034a85f9d2ef38595743f059cb21424676f63623;
    bytes32 constant V_X = 0x9f64d560c4c18df798ee6f6f242a0027241f8136dc816c09bdc3e44eb3ba6031;
    bytes32 constant V_Y = 0xe93e01c4bb9ecb48ca7593b43b4a439b5ea0442759e380873aa3cdb516441493;

    function setUp() public {
        vm.skip(vm.envOr("SKIP_FORK", false));
        rpcUrl = vm.envOr("FUJI_RPC_URL", string("https://api.avax-test.network/ext/bc/C/rpc"));
        vm.createSelectFork(rpcUrl);
        assertEq(block.chainid, 43113);
    }

    /// @dev Runs eth_call against the live Fuji node, so the real ACP-204 precompile does the math
    /// (the local EVM only borrows state from a fork, not precompiles).
    function _liveP256(bytes32 r, bytes32 y) internal returns (bytes memory) {
        string memory data = vm.toString(abi.encode(V_HASH, r, V_S, V_X, y));
        string memory params =
            string.concat('[{"to":"0x0000000000000000000000000000000000000100","data":"', data, '"},"latest"]');
        return vm.rpc(rpcUrl, "eth_call", params);
    }

    function test_fork_vectorHashIsSha256OfMessage() public pure {
        assertEq(V_HASH, sha256("punch p256 test vector"));
    }

    function test_fork_realPrecompile_acceptsKnownGoodVector() public {
        assertEq(abi.decode(_liveP256(V_R, V_Y), (uint256)), 1);
    }

    function test_fork_realPrecompile_rejectsBadVector() public {
        assertEq(_liveP256(V_R, bytes32(uint256(V_Y) ^ 1)).length, 0);
        assertEq(_liveP256(bytes32(uint256(V_R) ^ 1), V_Y).length, 0);
    }

    function test_fork_usdcIsCircleUsdc() public view {
        IERC20Metadata usdc = IERC20Metadata(FUJI_USDC);
        assertEq(usdc.decimals(), 6);
        assertEq(usdc.symbol(), "USDC");
        assertEq(usdc.name(), "USD Coin");
    }

    function test_fork_passkeyPayAndStamp_withRealUsdc() public {
        StampBook book = new StampBook(IERC20Metadata(FUJI_USDC));
        PasskeyAccountFactory factory = new PasskeyAccountFactory();
        address payout = makeAddr("payout");
        uint256 shopId = book.registerShop(payout, 1, 1e6, "u");

        uint256 pk = 0xC0FFEE;
        (bytes32 x, bytes32 y) = pubKey(pk);
        address account = factory.getAddress(x, y);
        deal(FUJI_USDC, account, 5e6);

        Call[] memory calls = new Call[](3);
        calls[0] = Call(FUJI_USDC, 0, abi.encodeCall(IERC20.approve, (address(book), 2e6)));
        calls[1] = Call(address(book), 0, abi.encodeCall(book.pay, (shopId, 2e6)));
        calls[2] = Call(address(book), 0, abi.encodeCall(book.redeem, (shopId)));
        (bytes32 r, bytes32 s) = signCalls(pk, block.chainid, account, 0, calls);
        factory.createAndExecute(x, y, calls, r, s);

        assertEq(IERC20Metadata(FUJI_USDC).balanceOf(payout), 2e6);
        assertEq(IERC20Metadata(FUJI_USDC).balanceOf(account), 3e6);
        assertEq(IERC20Metadata(FUJI_USDC).balanceOf(address(book)), 0);
        assertEq(book.redemptionCount(), 1);
    }
}
