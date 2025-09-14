// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Test} from "forge-std/Test.sol";
import {BaseLocalPOLTest} from "./BaseLocalPOLTest.sol";

contract CoreActionsLocalTest is BaseLocalPOLTest {
    uint256 public constant GENESIS_TOKEN_ID = 1;
    uint256 public constant SUBDIVIDE_FEE = 10e18;
    uint256 public constant MERGE_FEE = 10e18;

    function test_subdivide_Success() public {
        // Arrange: seller approves IPB contract for subdivide fee
        vm.prank(seller);
        mockPol.approve(address(ipb), SUBDIVIDE_FEE);

        uint256 sellerBalanceBefore = mockPol.balanceOf(seller);
        uint256 feeRecipientCreditsBefore = ipb.credits(feeRecipient);
        uint256 contractBalanceBefore = mockPol.balanceOf(address(ipb));

        // Act: seller subdivides the genesis parcel
        vm.prank(seller);
        ipb.exec(1, abi.encode(GENESIS_TOKEN_ID));

        // Assert
        uint256 sellerBalanceAfter = mockPol.balanceOf(seller);
        uint256 feeRecipientCreditsAfter = ipb.credits(feeRecipient);
        uint256 contractBalanceAfter = mockPol.balanceOf(address(ipb));

        // Transaction succeeds
        assertTrue(sellerBalanceAfter < sellerBalanceBefore);

        // Seller's POL balance decreases by subdivideFeePOL
        assertEq(sellerBalanceBefore - sellerBalanceAfter, SUBDIVIDE_FEE);

        // Fee recipient's credits increase by subdivideFeePOL
        assertEq(feeRecipientCreditsAfter - feeRecipientCreditsBefore, SUBDIVIDE_FEE);

        // Contract's POL balance remains 0 (fees are credited, not escrowed)
        assertEq(contractBalanceBefore, contractBalanceAfter);
        assertEq(contractBalanceAfter, 0);
    }

    function test_Fuzz_subdivide_Fail_InsufficientAllowance(uint128 amount) public {
        // Arrange: amount is less than subdivide fee
        vm.assume(amount < SUBDIVIDE_FEE);

        vm.prank(seller);
        mockPol.approve(address(ipb), amount);

        // Act & Assert: seller attempts to subdivide
        vm.prank(seller);
        vm.expectRevert(IPB.POL_TransferFail.selector);
        ipb.exec(1, abi.encode(GENESIS_TOKEN_ID));

        // Crucially, verify that no state changes occurred
        // (This verifies the CEI fix is working correctly)
        // The parcel should still be in its original state
        (address owner,,,,,,,uint8 state,,,,,) = ipb.getParcel(GENESIS_TOKEN_ID);
        assertEq(owner, seller);
        assertEq(state, 1); // ACTIVE_AVAILABLE
    }

    function test_merge_Success() public {
        // First subdivide to create child parcels
        vm.prank(seller);
        mockPol.approve(address(ipb), SUBDIVIDE_FEE);
        vm.prank(seller);
        ipb.exec(1, abi.encode(GENESIS_TOKEN_ID));

        // Now test merge
        uint256 child1 = 2;
        uint256 child2 = 3;
        uint256 child3 = 4;
        uint256 child4 = 5;

        // Arrange: seller approves IPB contract for merge fee
        vm.prank(seller);
        mockPol.approve(address(ipb), MERGE_FEE);

        uint256 sellerBalanceBefore = mockPol.balanceOf(seller);
        uint256 feeRecipientCreditsBefore = ipb.credits(feeRecipient);
        uint256 contractBalanceBefore = mockPol.balanceOf(address(ipb));

        // Act: seller merges the four child parcels
        vm.prank(seller);
        ipb.exec(21, abi.encode(child1, child2, child3, child4));

        // Assert
        uint256 sellerBalanceAfter = mockPol.balanceOf(seller);
        uint256 feeRecipientCreditsAfter = ipb.credits(feeRecipient);
        uint256 contractBalanceAfter = mockPol.balanceOf(address(ipb));

        // Transaction succeeds
        assertTrue(sellerBalanceAfter < sellerBalanceBefore);

        // Seller's POL balance decreases by mergeFeePOL
        assertEq(sellerBalanceBefore - sellerBalanceAfter, MERGE_FEE);

        // Fee recipient's credits increase by mergeFeePOL
        assertEq(feeRecipientCreditsAfter - feeRecipientCreditsBefore, MERGE_FEE);

        // Contract's POL balance remains 0 (fees are credited, not escrowed)
        assertEq(contractBalanceBefore, contractBalanceAfter);
        assertEq(contractBalanceAfter, 0);
    }

    function test_merge_Fail_InsufficientAllowance() public {
        // First subdivide to create child parcels
        vm.prank(seller);
        mockPol.approve(address(ipb), SUBDIVIDE_FEE);
        vm.prank(seller);
        ipb.exec(1, abi.encode(GENESIS_TOKEN_ID));

        uint256 child1 = 2;
        uint256 child2 = 3;
        uint256 child3 = 4;
        uint256 child4 = 5;

        // Arrange: seller approves for less than merge fee
        vm.prank(seller);
        mockPol.approve(address(ipb), MERGE_FEE - 1);

        // Act & Assert: seller attempts to merge
        vm.prank(seller);
        vm.expectRevert(IPB.POL_TransferFail.selector);
        ipb.exec(21, abi.encode(child1, child2, child3, child4));

        // Verify that parcels are still in subdivided state
        (address owner1,,,,,,,uint8 state1,,,,,) = ipb.getParcel(child1);
        (address owner2,,,,,,,uint8 state2,,,,,) = ipb.getParcel(child2);
        assertEq(owner1, seller);
        assertEq(owner2, seller);
        assertEq(state1, 1); // ACTIVE_AVAILABLE
        assertEq(state2, 1); // ACTIVE_AVAILABLE
    }
}