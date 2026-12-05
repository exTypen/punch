// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {StampBook} from "../src/StampBook.sol";
import {Call, PasskeyAccount} from "../src/PasskeyAccount.sol";
import {PasskeyAccountFactory} from "../src/PasskeyAccountFactory.sol";
import {MockUSDC, P256Helpers} from "./Base.t.sol";

contract Reverter {
    error Nope(uint256 code);

    function fail() external pure {
        revert Nope(42);
    }

    function failEmpty() external pure {
        revert();
    }
}

contract PasskeyAccountTest is P256Helpers {
    MockUSDC usdc;
    StampBook book;
    PasskeyAccountFactory factory;

    uint256 constant PK = 0xA11CE;
    uint256 constant OTHER_PK = 0xB0B;
    bytes32 x;
    bytes32 y;
    address account;
    address relayer = makeAddr("relayer");
    address payout = makeAddr("payout");
    uint256 shopId;

    // Fixed known-good vector, generated with Python `cryptography` (SECP256R1, ECDSA-SHA256, low-s)
    // over the message "punch p256 test vector" and verified off-chain and on the Fuji precompile.
    bytes32 constant V_HASH = 0xa4d466052f984c2dbe118a449b7e014ff327e2205a6f825d99883d9306bc114a;
    bytes32 constant V_R = 0xc7bb59a34a1b7832165b03909bded3d3054f7df7fc836adf3b2b0e50a71b21b1;
    bytes32 constant V_S = 0x0d12ce1b58d8ea141b227ff9034a85f9d2ef38595743f059cb21424676f63623;
    bytes32 constant V_X = 0x9f64d560c4c18df798ee6f6f242a0027241f8136dc816c09bdc3e44eb3ba6031;
    bytes32 constant V_Y = 0xe93e01c4bb9ecb48ca7593b43b4a439b5ea0442759e380873aa3cdb516441493;

    function setUp() public {
        usdc = new MockUSDC();
        book = new StampBook(usdc);
        factory = new PasskeyAccountFactory();
        shopId = book.registerShop(payout, 2, 1e6, "u");
        (x, y) = pubKey(PK);
        account = factory.getAddress(x, y);
        usdc.mint(account, 50e6);
    }

    function _approveAndPay(uint256 amount) internal view returns (Call[] memory calls) {
        calls = new Call[](2);
        calls[0] = Call(address(usdc), 0, abi.encodeCall(usdc.approve, (address(book), amount)));
        calls[1] = Call(address(book), 0, abi.encodeCall(book.pay, (shopId, amount)));
    }

    function _run(Call[] memory calls) internal {
        uint256 n = account.code.length == 0 ? 0 : PasskeyAccount(payable(account)).nonce();
        (bytes32 r, bytes32 s) = signCalls(PK, block.chainid, account, n, calls);
        vm.prank(relayer);
        factory.createAndExecute(x, y, calls, r, s);
    }

    // ------------------------------------------------------------ precompile

    function test_precompile_fixedVector() public view {
        (bool ok, bytes memory ret) = address(0x100).staticcall(abi.encode(V_HASH, V_R, V_S, V_X, V_Y));
        assertTrue(ok);
        assertEq(abi.decode(ret, (uint256)), 1);
        (, ret) = address(0x100).staticcall(abi.encode(V_HASH, V_R, V_S, V_X, bytes32(uint256(V_Y) ^ 1)));
        assertEq(ret.length, 0);
    }

    // ------------------------------------------------------------ factory

    function test_factory_predictsAddress_andIsIdempotent() public {
        assertEq(account.code.length, 0);
        vm.expectEmit(address(factory));
        emit PasskeyAccountFactory.AccountCreated(account, x, y);
        PasskeyAccount acc = factory.createAccount(x, y);
        assertEq(address(acc), account);
        assertEq(acc.ownerX(), x);
        assertEq(acc.ownerY(), y);
        assertEq(address(factory.createAccount(x, y)), account);
        (bytes32 ox, bytes32 oy) = pubKey(OTHER_PK);
        assertTrue(factory.getAddress(ox, oy) != account);
    }

    // ------------------------------------------------------------ execute

    function test_createAndExecute_approveAndPay_lazyDeploys() public {
        _run(_approveAndPay(3e6));
        assertGt(account.code.length, 0);
        assertEq(usdc.balanceOf(payout), 3e6);
        assertEq(book.balanceOf(account, shopId), 1);
        assertEq(PasskeyAccount(payable(account)).nonce(), 1);

        _run(_approveAndPay(3e6)); // second call, account already deployed
        Call[] memory redeem = one(address(book), abi.encodeCall(book.redeem, (shopId)));
        _run(redeem);
        assertEq(book.balanceOf(account, shopId), 0);
        assertEq(PasskeyAccount(payable(account)).nonce(), 3);
    }

    function test_execute_replay_reverts() public {
        Call[] memory calls = _approveAndPay(1e6);
        (bytes32 r, bytes32 s) = signCalls(PK, block.chainid, account, 0, calls);
        factory.createAndExecute(x, y, calls, r, s);
        vm.expectRevert(PasskeyAccount.InvalidSignature.selector);
        factory.createAndExecute(x, y, calls, r, s);
        vm.expectRevert(PasskeyAccount.InvalidSignature.selector);
        PasskeyAccount(payable(account)).execute(calls, r, s);
    }

    function test_execute_wrongSigner_reverts() public {
        Call[] memory calls = _approveAndPay(1e6);
        (bytes32 r, bytes32 s) = signCalls(OTHER_PK, block.chainid, account, 0, calls);
        vm.expectRevert(PasskeyAccount.InvalidSignature.selector);
        factory.createAndExecute(x, y, calls, r, s);
    }

    function test_execute_highS_reverts() public {
        Call[] memory calls = _approveAndPay(1e6);
        (bytes32 r, bytes32 s) = signCalls(PK, block.chainid, account, 0, calls);
        bytes32 highS = bytes32(N - uint256(s));
        // Sanity: the high-s twin is a valid ECDSA signature for the precompile.
        bytes32 h = sha256(abi.encode(block.chainid, account, uint256(0), calls));
        (, bytes memory ret) = address(0x100).staticcall(abi.encode(h, r, highS, x, y));
        assertEq(abi.decode(ret, (uint256)), 1);

        vm.expectRevert(PasskeyAccount.HighS.selector);
        factory.createAndExecute(x, y, calls, r, highS);
    }

    function test_execute_wrongChainId_reverts() public {
        Call[] memory calls = _approveAndPay(1e6);
        (bytes32 r, bytes32 s) = signCalls(PK, 43114, account, 0, calls); // mainnet C-Chain
        vm.chainId(43113);
        vm.expectRevert(PasskeyAccount.InvalidSignature.selector);
        factory.createAndExecute(x, y, calls, r, s);
    }

    function test_execute_tamperedCalls_reverts() public {
        Call[] memory calls = _approveAndPay(1e6);
        (bytes32 r, bytes32 s) = signCalls(PK, block.chainid, account, 0, calls);
        calls[1].data = abi.encodeCall(book.pay, (shopId, 40e6));
        vm.expectRevert(PasskeyAccount.InvalidSignature.selector);
        factory.createAndExecute(x, y, calls, r, s);
    }

    function test_execute_otherAccountAddress_reverts() public {
        // A signature bound to account A cannot be used on account B with the same key material elsewhere.
        Call[] memory calls = _approveAndPay(1e6);
        (bytes32 r, bytes32 s) = signCalls(PK, block.chainid, address(0xdead), 0, calls);
        vm.expectRevert(PasskeyAccount.InvalidSignature.selector);
        factory.createAndExecute(x, y, calls, r, s);
    }

    function test_execute_bubblesCallRevert_andRollsBack() public {
        Reverter rev = new Reverter();
        Call[] memory calls = new Call[](2);
        calls[0] = Call(address(usdc), 0, abi.encodeCall(usdc.approve, (address(book), 1e6)));
        calls[1] = Call(address(rev), 0, abi.encodeCall(rev.fail, ()));
        (bytes32 r, bytes32 s) = signCalls(PK, block.chainid, account, 0, calls);
        vm.expectRevert(abi.encodeWithSelector(Reverter.Nope.selector, 42));
        factory.createAndExecute(x, y, calls, r, s);
        assertEq(account.code.length, 0); // whole tx rolled back, including deployment
        assertEq(usdc.allowance(account, address(book)), 0);
    }

    function test_execute_bubblesStampBookError() public {
        Call[] memory calls = one(address(book), abi.encodeCall(book.redeem, (shopId)));
        (bytes32 r, bytes32 s) = signCalls(PK, block.chainid, account, 0, calls);
        vm.expectRevert(abi.encodeWithSelector(StampBook.NotEnoughStamps.selector, shopId, 0, 2));
        factory.createAndExecute(x, y, calls, r, s);
    }

    function test_execute_emptyRevert_reportsIndex() public {
        Reverter rev = new Reverter();
        Call[] memory calls = one(address(rev), abi.encodeCall(rev.failEmpty, ()));
        (bytes32 r, bytes32 s) = signCalls(PK, block.chainid, account, 0, calls);
        vm.expectRevert(abi.encodeWithSelector(PasskeyAccount.CallFailed.selector, 0));
        factory.createAndExecute(x, y, calls, r, s);
    }

    function test_execute_sendsValue() public {
        vm.deal(account, 1 ether);
        address to = makeAddr("to");
        Call[] memory calls = new Call[](1);
        calls[0] = Call(to, 0.25 ether, "");
        _run(calls);
        assertEq(to.balance, 0.25 ether);
    }

    function test_digest_matchesOffchainEncoding() public {
        PasskeyAccount acc = factory.createAccount(x, y);
        Call[] memory calls = _approveAndPay(1e6);
        assertEq(acc.digest(0, calls), sha256(abi.encode(block.chainid, account, uint256(0), calls)));
    }

    // ------------------------------------------------------------ ERC-1155 / EIP-1271

    function test_account_receivesMintedPunches() public {
        PasskeyAccount acc = factory.createAccount(x, y);
        vm.startPrank(address(acc));
        usdc.approve(address(book), 1e6);
        book.pay(shopId, 1e6); // mint runs the onERC1155Received acceptance check on the account
        vm.stopPrank();
        assertEq(book.balanceOf(address(acc), shopId), 1);
        assertTrue(acc.supportsInterface(0x4e2312e0)); // IERC1155Receiver
    }

    function test_isValidSignature() public {
        PasskeyAccount acc = factory.createAccount(x, y);
        bytes32 hash = keccak256("profile update");
        (bytes32 r, bytes32 s) = signDigest(PK, sha256(abi.encodePacked(hash)));
        assertEq(acc.isValidSignature(hash, abi.encode(r, s)), bytes4(0x1626ba7e));

        assertEq(acc.isValidSignature(keccak256("other"), abi.encode(r, s)), bytes4(0xffffffff));
        assertEq(acc.isValidSignature(hash, abi.encode(r, bytes32(N - uint256(s)))), bytes4(0xffffffff));
        assertEq(acc.isValidSignature(hash, abi.encodePacked(r)), bytes4(0xffffffff));
        (r, s) = signDigest(OTHER_PK, sha256(abi.encodePacked(hash)));
        assertEq(acc.isValidSignature(hash, abi.encode(r, s)), bytes4(0xffffffff));
    }
}
