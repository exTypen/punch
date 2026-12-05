// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {StampBook} from "../src/StampBook.sol";
import {PasskeyAccountFactory} from "../src/PasskeyAccountFactory.sol";

/// forge script script/Deploy.s.sol --rpc-url fuji --broadcast --verify
/// Env: PRIVATE_KEY (Fuji-only deployer), USDC_ADDRESS.
contract Deploy is Script {
    function run() external returns (StampBook stampBook, PasskeyAccountFactory factory) {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        address usdc = vm.envAddress("USDC_ADDRESS");

        vm.startBroadcast(deployerKey);
        stampBook = new StampBook(IERC20(usdc));
        factory = new PasskeyAccountFactory();
        vm.stopBroadcast();

        console.log("StampBook", address(stampBook));
        console.log("PasskeyAccountFactory", address(factory));
    }
}
