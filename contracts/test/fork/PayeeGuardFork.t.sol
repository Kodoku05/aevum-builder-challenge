// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {PayeeGuard} from "../../src/PayeeGuard.sol";

interface IMintableUSD8 is IERC20 {
    function configureMinter(address minter, uint256 allowance) external;
    function mint(address to, uint256 amount) external;
}

/// @notice Runs against a local fork of Aevum testnet with the real tUSD8.
///         Run: forge test --match-path 'test/fork/*' --fork-url https://rpc-test.qday.info -vv
contract PayeeGuardForkTest is Test {
    address internal constant TUSD8 = 0x456569838f1d43009A91ebA4263147Afd7233483;
    // tUSD8 master minter; impersonated on the local fork only (same pattern as the starter kit).
    address internal constant TUSD8_MM = 0x4d4b7031D35B74215bebe33F6AF6e682Ea99d0b1;

    IMintableUSD8 internal token;
    PayeeGuard internal guard;

    address internal merchant = makeAddr("merchant");
    address internal payer = makeAddr("payer");

    function setUp() public {
        token = IMintableUSD8(TUSD8);
        guard = new PayeeGuard(token);
        vm.startPrank(TUSD8_MM);
        token.configureMinter(TUSD8_MM, 1_000_000_000_000);
        token.mint(payer, 100_000_000); // 100 tUSD8
        vm.stopPrank();
    }

    function test_realTUSD8EndToEnd() public {
        vm.prank(merchant);
        guard.registerPayee("toko-kopi");
        assertEq(guard.payeeAddress("toko-kopi"), merchant);

        vm.prank(merchant);
        uint256 id = guard.createInvoice(25_000_000, uint64(block.timestamp + 1 days));

        vm.startPrank(payer);
        token.approve(address(guard), 25_000_000);
        guard.payInvoice(id, "toko-kopi");
        vm.stopPrank();

        assertTrue(guard.isPaid(id));
        assertEq(token.balanceOf(merchant), 25_000_000);
        assertEq(token.balanceOf(payer), 75_000_000);
    }
}
