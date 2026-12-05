// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {ERC1155} from "@openzeppelin/contracts/token/ERC1155/ERC1155.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

/// @title StampBook (Punch)
/// @notice Punch: on-chain loyalty stamps for coffee shops. One ERC-1155 token id per shop.
/// Paying a shop in USDC sends the funds straight to the shop's payout address and,
/// when the amount reaches the shop's minimum, mints one stamp to the payer.
/// Redeeming burns the shop's required number of stamps. No admin, never holds USDC.
/// Punches are soulbound: they can only be minted (earned by paying) or burned (redeemed), never transferred,
/// so a punch has to be earned by buying, not bought from someone else.
contract StampBook is ERC1155 {
    using SafeERC20 for IERC20;

    struct Shop {
        address owner;
        address payout;
        uint32 requiredStamps;
        uint256 minPurchase;
        string uri;
    }

    string public constant name = "Punch Stamps";
    string public constant symbol = "PUNCH";
    uint32 public constant MAX_REQUIRED_STAMPS = 50;

    IERC20 public immutable usdc;

    /// @notice Number of registered shops. Shop ids are 1..shopCount.
    uint256 public shopCount;
    /// @notice Number of redemptions so far. Redemption ids are 1..redemptionCount.
    uint256 public redemptionCount;

    mapping(uint256 shopId => Shop) internal _shops;

    event ShopRegistered(
        uint256 indexed shopId, address indexed owner, address payout, uint32 requiredStamps, uint256 minPurchase
    );
    event ShopUpdated(uint256 indexed shopId, uint32 requiredStamps, uint256 minPurchase);
    event PayoutChanged(uint256 indexed shopId, address payout);
    event Paid(uint256 indexed shopId, address indexed customer, uint256 amount, bool stamped);
    event Redeemed(uint256 indexed shopId, address indexed customer, uint256 indexed redemptionId);

    error ZeroAddress();
    error ZeroAmount();
    error InvalidRequiredStamps(uint32 requiredStamps);
    error UnknownShop(uint256 shopId);
    error NotShopOwner(uint256 shopId, address caller);
    error NotEnoughStamps(uint256 shopId, uint256 balance, uint256 required);
    error NonTransferable();

    constructor(IERC20 usdc_) ERC1155("") {
        if (address(usdc_) == address(0)) revert ZeroAddress();
        usdc = usdc_;
    }

    // ---------------------------------------------------------------- shops

    function registerShop(address payout, uint32 requiredStamps, uint256 minPurchase, string calldata uri_)
        external
        returns (uint256 shopId)
    {
        if (payout == address(0)) revert ZeroAddress();
        _checkRequired(requiredStamps);

        shopId = ++shopCount;
        _shops[shopId] = Shop(msg.sender, payout, requiredStamps, minPurchase, uri_);

        emit ShopRegistered(shopId, msg.sender, payout, requiredStamps, minPurchase);
        emit URI(uri_, shopId);
    }

    function updateShop(uint256 shopId, uint32 requiredStamps, uint256 minPurchase, string calldata uri_) external {
        Shop storage shop = _ownedShop(shopId);
        _checkRequired(requiredStamps);

        shop.requiredStamps = requiredStamps;
        shop.minPurchase = minPurchase;
        shop.uri = uri_;

        emit ShopUpdated(shopId, requiredStamps, minPurchase);
        emit URI(uri_, shopId);
    }

    function setPayout(uint256 shopId, address payout) external {
        Shop storage shop = _ownedShop(shopId);
        if (payout == address(0)) revert ZeroAddress();

        shop.payout = payout;

        emit PayoutChanged(shopId, payout);
    }

    function shops(uint256 shopId) external view returns (Shop memory) {
        return _existingShop(shopId);
    }

    // ---------------------------------------------------------------- customers

    /// @notice Pay `amount` USDC (6 decimals) to the shop. Requires a prior USDC approval to this contract.
    function pay(uint256 shopId, uint256 amount) external {
        Shop storage shop = _existingShop(shopId);
        if (amount == 0) revert ZeroAmount();

        bool stamped = amount >= shop.minPurchase;
        emit Paid(shopId, msg.sender, amount, stamped);

        // Interactions: USDC is a trusted token; the mint callback to the payer comes last.
        usdc.safeTransferFrom(msg.sender, shop.payout, amount);
        if (stamped) _mint(msg.sender, shopId, 1, "");
    }

    /// @notice Burn the shop's required number of stamps for one free item.
    function redeem(uint256 shopId) external returns (uint256 redemptionId) {
        Shop storage shop = _existingShop(shopId);
        uint256 required = shop.requiredStamps;
        uint256 balance = balanceOf(msg.sender, shopId);
        if (balance < required) revert NotEnoughStamps(shopId, balance, required);

        redemptionId = ++redemptionCount;
        _burn(msg.sender, shopId, required);

        emit Redeemed(shopId, msg.sender, redemptionId);
    }

    // ---------------------------------------------------------------- metadata

    function uri(uint256 shopId) public view override returns (string memory) {
        return _shops[shopId].uri;
    }

    // ---------------------------------------------------------------- internal

    /// @dev Soulbound: only mint (from == 0) and burn (to == 0). Covers single and batch transfers.
    function _update(address from, address to, uint256[] memory ids, uint256[] memory values) internal override {
        if (from != address(0) && to != address(0)) revert NonTransferable();
        super._update(from, to, ids, values);
    }

    function _existingShop(uint256 shopId) internal view returns (Shop storage shop) {
        shop = _shops[shopId];
        if (shop.owner == address(0)) revert UnknownShop(shopId);
    }

    function _ownedShop(uint256 shopId) internal view returns (Shop storage shop) {
        shop = _existingShop(shopId);
        if (shop.owner != msg.sender) revert NotShopOwner(shopId, msg.sender);
    }

    function _checkRequired(uint32 requiredStamps) internal pure {
        if (requiredStamps == 0 || requiredStamps > MAX_REQUIRED_STAMPS) revert InvalidRequiredStamps(requiredStamps);
    }
}
