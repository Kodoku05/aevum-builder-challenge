// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {PayeeGuard} from "../src/PayeeGuard.sol";

/// @notice Minimal 6-decimal mintable token standing in for tUSD8 in unit tests.
contract MockUSD8 is ERC20 {
    constructor() ERC20("Mock USD8", "mUSD8") {}

    function decimals() public pure override returns (uint8) {
        return 6;
    }

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}

contract PayeeGuardTest is Test {
    MockUSD8 internal token;
    PayeeGuard internal guard;

    address internal merchant = makeAddr("merchant");
    address internal payer = makeAddr("payer");
    address internal stranger = makeAddr("stranger");

    uint256 internal constant AMOUNT = 25_000_000; // 25 tUSD8

    function setUp() public {
        token = new MockUSD8();
        guard = new PayeeGuard(token);
        token.mint(payer, 1_000_000_000);
        vm.prank(merchant);
        guard.registerPayee("toko-kopi");
    }

    function _createInvoice() internal returns (uint256 id) {
        vm.prank(merchant);
        id = guard.createInvoice(AMOUNT, uint64(block.timestamp + 1 days));
    }

    function test_registerAndResolve() public view {
        assertEq(guard.payeeAddress("toko-kopi"), merchant);
        assertEq(guard.nameOf(merchant), "toko-kopi");
    }

    function test_nameCannotBeTakenByAnother() public {
        vm.prank(stranger);
        vm.expectRevert();
        guard.registerPayee("toko-kopi");
    }

    function test_unregisteredCannotCreateInvoice() public {
        vm.prank(stranger);
        vm.expectRevert();
        guard.createInvoice(AMOUNT, uint64(block.timestamp + 1 days));
    }

    function test_payHappyPathExactAmount() public {
        uint256 id = _createInvoice();
        vm.startPrank(payer);
        token.approve(address(guard), AMOUNT);
        guard.payInvoice(id, "toko-kopi");
        vm.stopPrank();

        assertTrue(guard.isPaid(id));
        assertEq(token.balanceOf(merchant), AMOUNT);
        PayeeGuard.Invoice memory invoice = guard.getInvoice(id);
        assertEq(invoice.payer, payer);
        assertEq(invoice.amount, AMOUNT);
    }

    function test_wrongPayeeNameReverts() public {
        uint256 id = _createInvoice();
        vm.startPrank(payer);
        token.approve(address(guard), AMOUNT);
        vm.expectRevert();
        guard.payInvoice(id, "toko-lain");
        vm.stopPrank();
        assertFalse(guard.isPaid(id));
        assertEq(token.balanceOf(merchant), 0);
    }

    function test_doublePayReverts() public {
        uint256 id = _createInvoice();
        vm.startPrank(payer);
        token.approve(address(guard), AMOUNT * 2);
        guard.payInvoice(id, "toko-kopi");
        vm.expectRevert();
        guard.payInvoice(id, "toko-kopi");
        vm.stopPrank();
    }

    function test_expiredInvoiceReverts() public {
        uint256 id = _createInvoice();
        vm.warp(block.timestamp + 2 days);
        vm.startPrank(payer);
        token.approve(address(guard), AMOUNT);
        vm.expectRevert();
        guard.payInvoice(id, "toko-kopi");
        vm.stopPrank();
    }

    function test_cancelBlocksPayment() public {
        uint256 id = _createInvoice();
        vm.prank(merchant);
        guard.cancelInvoice(id);
        vm.startPrank(payer);
        token.approve(address(guard), AMOUNT);
        vm.expectRevert();
        guard.payInvoice(id, "toko-kopi");
        vm.stopPrank();
    }

    function test_onlyMerchantCancels() public {
        uint256 id = _createInvoice();
        vm.prank(stranger);
        vm.expectRevert();
        guard.cancelInvoice(id);
    }

    function test_nameChangeInvalidatesOpenInvoice() public {
        uint256 id = _createInvoice();
        vm.prank(merchant);
        guard.registerPayee("toko-kopi-baru");
        vm.startPrank(payer);
        token.approve(address(guard), AMOUNT);
        vm.expectRevert();
        guard.payInvoice(id, "toko-kopi");
        vm.stopPrank();
    }

    function test_zeroAmountReverts() public {
        vm.prank(merchant);
        vm.expectRevert();
        guard.createInvoice(0, uint64(block.timestamp + 1 days));
    }
}
