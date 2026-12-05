// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {IERC20Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {StampBook} from "../src/StampBook.sol";
import {MockUSDC} from "./Base.t.sol";

contract StampBookTest is Test {
    MockUSDC usdc;
    StampBook book;

    address shopOwner = makeAddr("shopOwner");
    address payout = makeAddr("payout");
    address alice = makeAddr("alice");
    address bob = makeAddr("bob");

    uint256 constant MIN = 2e6; // 2 USDC
    uint256 shopId;

    function setUp() public {
        usdc = new MockUSDC();
        book = new StampBook(usdc);
        vm.prank(shopOwner);
        shopId = book.registerShop(payout, 3, MIN, "ipfs://shop1");

        usdc.mint(alice, 100e6);
        vm.prank(alice);
        usdc.approve(address(book), type(uint256).max);
    }

    function _pay(address who, uint256 amount) internal {
        vm.prank(who);
        book.pay(shopId, amount);
    }

    // ------------------------------------------------------------ register

    function test_register() public view {
        StampBook.Shop memory s = book.shops(shopId);
        assertEq(shopId, 1);
        assertEq(book.shopCount(), 1);
        assertEq(s.owner, shopOwner);
        assertEq(s.payout, payout);
        assertEq(s.requiredStamps, 3);
        assertEq(s.minPurchase, MIN);
        assertEq(book.uri(shopId), "ipfs://shop1");
    }

    function test_register_emits() public {
        vm.expectEmit(address(book));
        emit StampBook.ShopRegistered(2, bob, payout, 50, 0);
        vm.prank(bob);
        assertEq(book.registerShop(payout, 50, 0, "u"), 2);
    }

    function test_register_revertsOnBadRequiredStamps() public {
        vm.expectRevert(abi.encodeWithSelector(StampBook.InvalidRequiredStamps.selector, 0));
        book.registerShop(payout, 0, MIN, "");
        vm.expectRevert(abi.encodeWithSelector(StampBook.InvalidRequiredStamps.selector, 51));
        book.registerShop(payout, 51, MIN, "");
    }

    function test_register_revertsOnZeroPayout() public {
        vm.expectRevert(StampBook.ZeroAddress.selector);
        book.registerShop(address(0), 3, MIN, "");
    }

    function test_constructor_revertsOnZeroUsdc() public {
        vm.expectRevert(StampBook.ZeroAddress.selector);
        new StampBook(MockUSDC(address(0)));
    }

    // ------------------------------------------------------------ pay

    function test_pay_aboveMin_stamps() public {
        vm.expectEmit(address(book));
        emit StampBook.Paid(shopId, alice, 5e6, true);
        _pay(alice, 5e6);
        assertEq(usdc.balanceOf(payout), 5e6);
        assertEq(usdc.balanceOf(alice), 95e6);
        assertEq(usdc.balanceOf(address(book)), 0);
        assertEq(book.balanceOf(alice, shopId), 1);
    }

    function test_pay_exactMin_stamps() public {
        _pay(alice, MIN);
        assertEq(book.balanceOf(alice, shopId), 1);
    }

    function test_pay_belowMin_paysWithoutStamp() public {
        vm.expectEmit(address(book));
        emit StampBook.Paid(shopId, alice, MIN - 1, false);
        _pay(alice, MIN - 1);
        assertEq(usdc.balanceOf(payout), MIN - 1);
        assertEq(book.balanceOf(alice, shopId), 0);
    }

    function test_pay_zeroAmount_reverts() public {
        vm.expectRevert(StampBook.ZeroAmount.selector);
        _pay(alice, 0);
    }

    function test_pay_unknownShop_reverts() public {
        vm.expectRevert(abi.encodeWithSelector(StampBook.UnknownShop.selector, 99));
        vm.prank(alice);
        book.pay(99, MIN);
        vm.expectRevert(abi.encodeWithSelector(StampBook.UnknownShop.selector, 0));
        vm.prank(alice);
        book.pay(0, MIN);
    }

    function test_pay_insufficientAllowance_reverts() public {
        usdc.mint(bob, 10e6);
        vm.prank(bob);
        usdc.approve(address(book), MIN - 1);
        vm.expectRevert(
            abi.encodeWithSelector(IERC20Errors.ERC20InsufficientAllowance.selector, address(book), MIN - 1, MIN)
        );
        _pay(bob, MIN);
        assertEq(book.balanceOf(bob, shopId), 0);
    }

    function test_pay_insufficientBalance_reverts() public {
        vm.prank(bob);
        usdc.approve(address(book), MIN);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, bob, 0, MIN));
        _pay(bob, MIN);
    }

    function testFuzz_pay(uint256 amount) public {
        amount = bound(amount, 1, 100e6);
        _pay(alice, amount);
        assertEq(usdc.balanceOf(payout), amount);
        assertEq(book.balanceOf(alice, shopId), amount >= MIN ? 1 : 0);
        assertEq(usdc.balanceOf(address(book)), 0);
    }

    // ------------------------------------------------------------ redeem

    function test_redeem_tooFew_reverts() public {
        _pay(alice, MIN);
        _pay(alice, MIN);
        vm.expectRevert(abi.encodeWithSelector(StampBook.NotEnoughStamps.selector, shopId, 2, 3));
        vm.prank(alice);
        book.redeem(shopId);
    }

    function test_redeem_exact() public {
        for (uint256 i; i < 3; ++i) {
            _pay(alice, MIN);
        }
        vm.expectEmit(address(book));
        emit StampBook.Redeemed(shopId, alice, 1);
        vm.prank(alice);
        assertEq(book.redeem(shopId), 1);
        assertEq(book.balanceOf(alice, shopId), 0);
        assertEq(book.redemptionCount(), 1);
    }

    function test_redeem_keepsExtraStamps_andIdsIncrease() public {
        for (uint256 i; i < 7; ++i) {
            _pay(alice, MIN);
        }
        vm.startPrank(alice);
        assertEq(book.redeem(shopId), 1);
        assertEq(book.redeem(shopId), 2);
        vm.stopPrank();
        assertEq(book.balanceOf(alice, shopId), 1);
    }

    function test_redeem_unknownShop_reverts() public {
        vm.expectRevert(abi.encodeWithSelector(StampBook.UnknownShop.selector, 7));
        vm.prank(alice);
        book.redeem(7);
    }

    function test_redeem_usesCurrentRequirement() public {
        for (uint256 i; i < 2; ++i) {
            _pay(alice, MIN);
        }
        vm.prank(shopOwner);
        book.updateShop(shopId, 2, MIN, "ipfs://shop1");
        vm.prank(alice);
        book.redeem(shopId);
        assertEq(book.balanceOf(alice, shopId), 0);
    }

    // ------------------------------------------------------------ owner-only

    function test_updateShop_ownerOnly() public {
        vm.expectRevert(abi.encodeWithSelector(StampBook.NotShopOwner.selector, shopId, bob));
        vm.prank(bob);
        book.updateShop(shopId, 5, 1, "x");

        vm.expectEmit(address(book));
        emit StampBook.ShopUpdated(shopId, 5, 1e6);
        vm.prank(shopOwner);
        book.updateShop(shopId, 5, 1e6, "ipfs://new");

        StampBook.Shop memory s = book.shops(shopId);
        assertEq(s.requiredStamps, 5);
        assertEq(s.minPurchase, 1e6);
        assertEq(book.uri(shopId), "ipfs://new");
    }

    function test_updateShop_validates() public {
        vm.startPrank(shopOwner);
        vm.expectRevert(abi.encodeWithSelector(StampBook.InvalidRequiredStamps.selector, 0));
        book.updateShop(shopId, 0, 1, "x");
        vm.expectRevert(abi.encodeWithSelector(StampBook.UnknownShop.selector, 9));
        book.updateShop(9, 3, 1, "x");
        vm.stopPrank();
    }

    function test_setPayout_ownerOnly_andRedirectsFunds() public {
        address newPayout = makeAddr("newPayout");
        vm.expectRevert(abi.encodeWithSelector(StampBook.NotShopOwner.selector, shopId, alice));
        vm.prank(alice);
        book.setPayout(shopId, alice);

        vm.prank(shopOwner);
        vm.expectRevert(StampBook.ZeroAddress.selector);
        book.setPayout(shopId, address(0));

        vm.expectEmit(address(book));
        emit StampBook.PayoutChanged(shopId, newPayout);
        vm.prank(shopOwner);
        book.setPayout(shopId, newPayout);

        _pay(alice, MIN);
        assertEq(usdc.balanceOf(newPayout), MIN);
        assertEq(usdc.balanceOf(payout), 0);
    }

    // ------------------------------------------------------------ token

    function test_transfer_reverts() public {
        _pay(alice, MIN);
        vm.expectRevert(StampBook.NonTransferable.selector);
        vm.prank(alice);
        book.safeTransferFrom(alice, bob, shopId, 1, "");
        assertEq(book.balanceOf(alice, shopId), 1);
        assertEq(book.balanceOf(bob, shopId), 0);
    }

    function test_batchTransfer_reverts() public {
        _pay(alice, MIN);
        uint256[] memory ids = new uint256[](1);
        uint256[] memory values = new uint256[](1);
        ids[0] = shopId;
        values[0] = 1;
        vm.expectRevert(StampBook.NonTransferable.selector);
        vm.prank(alice);
        book.safeBatchTransferFrom(alice, bob, ids, values, "");
    }

    function test_approvedOperatorTransfer_reverts() public {
        _pay(alice, MIN);
        vm.prank(alice);
        book.setApprovalForAll(bob, true);
        vm.expectRevert(StampBook.NonTransferable.selector);
        vm.prank(bob);
        book.safeTransferFrom(alice, bob, shopId, 1, "");
    }

    function test_tokenName() public view {
        assertEq(book.name(), "Punch Stamps");
        assertEq(book.symbol(), "PUNCH");
    }

    function test_shops_unknown_reverts() public {
        vm.expectRevert(abi.encodeWithSelector(StampBook.UnknownShop.selector, 2));
        book.shops(2);
    }
}
