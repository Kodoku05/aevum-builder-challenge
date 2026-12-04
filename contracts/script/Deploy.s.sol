// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {PayeeGuard} from "../src/PayeeGuard.sol";

/// @notice Deploy PayeeGuard against the real tUSD8 on Aevum testnet (chain 44005).
///         Usage: forge script script/Deploy.s.sol --rpc-url https://rpc-test.qday.info \
///                  --broadcast --legacy --private-key $DEPLOYER_KEY
contract Deploy is Script {
    address internal constant TUSD8 = 0x456569838f1d43009A91ebA4263147Afd7233483;

    function run() external returns (PayeeGuard guard) {
        vm.startBroadcast();
        guard = new PayeeGuard(IERC20(TUSD8));
        vm.stopBroadcast();
        console.log("PayeeGuard deployed at:", address(guard));
    }
}
