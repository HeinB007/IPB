// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {BasePOLTest} from "./BasePOLTest.t.sol";

contract WithdrawalsTest is BasePOLTest {
    function setUp() public override {
        super.setUp();
        // Give seller credits by simulating a sale
        uint128 amount = 100e18;
        uint64 expiry = uint64(block.timestamp + 1 days);
        uint256 deadline = block.timestamp + 1 hours;
        vm.prank(buyer1);
        ipb.exec(6, abi.encode(1, amount, expiry, deadline)); // make offer
        vm.prank(seller);
        ipb.exec(8, abi.encode(1, deadline)); // accept offer
        // Now seller has credits, contract has POL
    }

    function test_withdraw_fullAmount_success() public {
        uint256 amount = 0; // full
        uint256 creditsBefore = ipb.credits(seller);
        uint256 polBefore = pol.balanceOf(seller);
        uint256 contractPolBefore = pol.balanceOf(address(ipb));

        vm.prank(seller);
        ipb.exec(15, abi.encode(amount));

        uint256 fee = (uint256(100e18) * 500) / 10000; // 5e18
        uint256 toSeller = 100e18 - fee;

        assertEq(ipb.credits(seller), 0);
        assertEq(pol.balanceOf(seller), polBefore + toSeller);
        assertEq(pol.balanceOf(address(ipb)), contractPolBefore - toSeller);
    }

    function test_withdraw_partialAmount_success() public {
        uint256 amount = 40e18;
        uint256 creditsBefore = ipb.credits(seller);
        uint256 polBefore = pol.balanceOf(seller);
        uint256 contractPolBefore = pol.balanceOf(address(ipb));

        vm.prank(seller);
        ipb.exec(15, abi.encode(amount));

        assertEq(ipb.credits(seller), creditsBefore - amount);
        assertEq(pol.balanceOf(seller), polBefore + amount);
        assertEq(pol.balanceOf(address(ipb)), contractPolBefore - amount);
    }

    function test_withdraw_fail_insufficientCredits() public {
        uint256 amount = 200e18; // more than credits
        vm.prank(seller);
        vm.expectRevert(bytes4(keccak256("InvalidParam()")));
        ipb.exec(15, abi.encode(amount));
    }

    function test_withdraw_fail_zeroAmount() public {
        // Set credits to 0
        vm.store(address(ipb), keccak256(abi.encode(seller, uint256(7))), bytes32(0)); // credits mapping slot
        vm.prank(seller);
        vm.expectRevert(bytes4(keccak256("InvalidParam()")));
        ipb.exec(15, abi.encode(0));
    }
}