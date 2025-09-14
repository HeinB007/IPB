// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Test} from "forge-std/Test.sol";
import {BaseLocalPOLTest} from "./BaseLocalPOLTest.sol";

contract WithdrawalsLocalTest is BaseLocalPOLTest {
    uint256 public constant GENESIS_TOKEN_ID = 1;
    uint256 public constant SALE_PRICE = 100 * 1e18;
    uint256 public constant WITHDRAW_AMOUNT = 98 * 1e18; // After 2% fee
    uint256 public constant SALE_FEE_BPS = 500; // 5%

    function test_withdraw_Success() public {
        // First, create some credits for seller by selling a parcel
        // Arrange: seller lists the genesis parcel
        vm.prank(seller);
        ipb.exec(3, abi.encode(GENESIS_TOKEN_ID, uint120(SALE_PRICE), uint64(30 days), uint256(block.timestamp + 1 hours)));

        // buyer1 buys the parcel
        vm.prank(buyer1);
        mockPol.approve(address(ipb), SALE_PRICE);
        vm.prank(buyer1);
        ipb.exec(5, abi.encode(GENESIS_TOKEN_ID, uint120(SALE_PRICE), uint256(block.timestamp + 1 hours)));

        // Now seller has credits
        uint256 sellerCredits = ipb.credits(seller);
        uint256 expectedCredits = SALE_PRICE - ((SALE_PRICE * SALE_FEE_BPS) / 10_000);
        assertEq(sellerCredits, expectedCredits);

        // Arrange for withdrawal
        uint256 sellerBalanceBefore = mockPol.balanceOf(seller);
        uint256 contractBalanceBefore = mockPol.balanceOf(address(ipb));

        // Act: seller withdraws their credits
        vm.prank(seller);
        ipb.exec(15, abi.encode(sellerCredits));

        // Assert
        uint256 sellerBalanceAfter = mockPol.balanceOf(seller);
        uint256 contractBalanceAfter = mockPol.balanceOf(address(ipb));
        uint256 sellerCreditsAfter = ipb.credits(seller);

        // Seller's credits become 0
        assertEq(sellerCreditsAfter, 0);

        // Seller's POL balance increases by the withdrawn amount
        assertEq(sellerBalanceAfter - sellerBalanceBefore, sellerCredits);

        // Contract's POL balance decreases by the withdrawn amount
        assertEq(contractBalanceBefore - contractBalanceAfter, sellerCredits);
    }

    function test_withdraw_Fail_InsufficientContractBalance() public {
        // First, create some credits for seller
        vm.prank(seller);
        ipb.exec(3, abi.encode(GENESIS_TOKEN_ID, uint120(SALE_PRICE), uint64(30 days), uint256(block.timestamp + 1 hours)));

        vm.prank(buyer1);
        mockPol.approve(address(ipb), SALE_PRICE);
        vm.prank(buyer1);
        ipb.exec(5, abi.encode(GENESIS_TOKEN_ID, uint120(SALE_PRICE), uint256(block.timestamp + 1 hours)));

        uint256 sellerCredits = ipb.credits(seller);

        // Arrange: Simulate insufficient contract balance by manually reducing contract's POL
        // This is a bit artificial but tests the failure case
        uint256 contractBalance = mockPol.balanceOf(address(ipb));
        vm.prank(address(ipb));
        mockPol.transfer(address(0xdead), contractBalance); // Send POL away from contract

        // Verify contract has insufficient balance
        assertLt(mockPol.balanceOf(address(ipb)), sellerCredits);

        // Act & Assert: seller attempts to withdraw
        vm.prank(seller);
        vm.expectRevert(IPB.POL_TransferFail.selector);
        ipb.exec(15, abi.encode(sellerCredits));

        // Verify credits are unchanged
        assertEq(ipb.credits(seller), sellerCredits);
    }

    function test_withdraw_Fail_InsufficientCredits() public {
        uint256 sellerCredits = ipb.credits(seller);
        uint256 withdrawAmount = sellerCredits + 1;

        // Act & Assert: seller attempts to withdraw more than they have
        vm.prank(seller);
        vm.expectRevert(IPB.InvalidParam.selector);
        ipb.exec(15, abi.encode(withdrawAmount));

        // Verify credits are unchanged
        assertEq(ipb.credits(seller), sellerCredits);
    }

    function test_withdraw_PartialAmount() public {
        // First, create credits for seller
        vm.prank(seller);
        ipb.exec(3, abi.encode(GENESIS_TOKEN_ID, uint120(SALE_PRICE), uint64(30 days), uint256(block.timestamp + 1 hours)));

        vm.prank(buyer1);
        mockPol.approve(address(ipb), SALE_PRICE);
        vm.prank(buyer1);
        ipb.exec(5, abi.encode(GENESIS_TOKEN_ID, uint120(SALE_PRICE), uint256(block.timestamp + 1 hours)));

        uint256 sellerCredits = ipb.credits(seller);
        uint256 withdrawAmount = sellerCredits / 2;

        uint256 sellerBalanceBefore = mockPol.balanceOf(seller);
        uint256 contractBalanceBefore = mockPol.balanceOf(address(ipb));

        // Act: seller withdraws partial amount
        vm.prank(seller);
        ipb.exec(15, abi.encode(withdrawAmount));

        // Assert
        uint256 sellerBalanceAfter = mockPol.balanceOf(seller);
        uint256 contractBalanceAfter = mockPol.balanceOf(address(ipb));
        uint256 sellerCreditsAfter = ipb.credits(seller);

        // Seller's credits decrease by withdrawAmount
        assertEq(sellerCredits - sellerCreditsAfter, withdrawAmount);

        // Seller's POL balance increases by withdrawAmount
        assertEq(sellerBalanceAfter - sellerBalanceBefore, withdrawAmount);

        // Contract's POL balance decreases by withdrawAmount
        assertEq(contractBalanceBefore - contractBalanceAfter, withdrawAmount);
    }

    function test_withdraw_ZeroAmount() public {
        // Act & Assert: Attempt to withdraw 0 amount
        vm.prank(seller);
        vm.expectRevert(IPB.InvalidParam.selector);
        ipb.exec(15, abi.encode(0));
    }

    function test_withdraw_FullBalance() public {
        // First, create credits for seller
        vm.prank(seller);
        ipb.exec(3, abi.encode(GENESIS_TOKEN_ID, uint120(SALE_PRICE), uint64(30 days), uint256(block.timestamp + 1 hours)));

        vm.prank(buyer1);
        mockPol.approve(address(ipb), SALE_PRICE);
        vm.prank(buyer1);
        ipb.exec(5, abi.encode(GENESIS_TOKEN_ID, uint120(SALE_PRICE), uint256(block.timestamp + 1 hours)));

        uint256 sellerCredits = ipb.credits(seller);

        uint256 sellerBalanceBefore = mockPol.balanceOf(seller);
        uint256 contractBalanceBefore = mockPol.balanceOf(address(ipb));

        // Act: seller withdraws full balance (using 0 to withdraw all)
        vm.prank(seller);
        ipb.exec(15, abi.encode(0));

        // Assert
        uint256 sellerBalanceAfter = mockPol.balanceOf(seller);
        uint256 contractBalanceAfter = mockPol.balanceOf(address(ipb));
        uint256 sellerCreditsAfter = ipb.credits(seller);

        // Seller's credits become 0
        assertEq(sellerCreditsAfter, 0);

        // Seller's POL balance increases by full credit amount
        assertEq(sellerBalanceAfter - sellerBalanceBefore, sellerCredits);

        // Contract's POL balance decreases by full credit amount
        assertEq(contractBalanceBefore - contractBalanceAfter, sellerCredits);
    }
}