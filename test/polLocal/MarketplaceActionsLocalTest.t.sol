// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Test} from "forge-std/Test.sol";
import {BaseLocalPOLTest} from "./BaseLocalPOLTest.sol";

contract MarketplaceActionsLocalTest is BaseLocalPOLTest {
    uint256 public constant GENESIS_TOKEN_ID = 1;
    uint256 public constant LIST_PRICE = 100 * 1e18;
    uint256 public constant OFFER_AMOUNT = 50 * 1e18;
    uint256 public constant HIGHER_OFFER = 60 * 1e18;
    uint256 public constant SALE_FEE_BPS = 500; // 5%

    function test_buyListed_Success() public {
        // Arrange: seller lists the genesis parcel
        vm.prank(seller);
        ipb.exec(3, abi.encode(GENESIS_TOKEN_ID, uint120(LIST_PRICE), uint64(30 days), uint256(block.timestamp + 1 hours)));

        // buyer1 approves IPB contract for the purchase amount
        vm.prank(buyer1);
        mockPol.approve(address(ipb), LIST_PRICE);

        uint256 buyerBalanceBefore = mockPol.balanceOf(buyer1);
        uint256 sellerCreditsBefore = ipb.credits(seller);
        uint256 feeRecipientCreditsBefore = ipb.credits(feeRecipient);
        uint256 contractBalanceBefore = mockPol.balanceOf(address(ipb));

        // Act: buyer1 buys the listed parcel
        vm.prank(buyer1);
        ipb.exec(5, abi.encode(GENESIS_TOKEN_ID, uint120(LIST_PRICE), uint256(block.timestamp + 1 hours)));

        // Assert
        uint256 buyerBalanceAfter = mockPol.balanceOf(buyer1);
        uint256 sellerCreditsAfter = ipb.credits(seller);
        uint256 feeRecipientCreditsAfter = ipb.credits(feeRecipient);
        uint256 contractBalanceAfter = mockPol.balanceOf(address(ipb));

        // Buyer's POL balance decreases by LIST_PRICE
        assertEq(buyerBalanceBefore - buyerBalanceAfter, LIST_PRICE);

        // Seller's credits increase by (LIST_PRICE - fee)
        uint256 expectedFee = (LIST_PRICE * SALE_FEE_BPS) / 10_000;
        uint256 expectedSellerAmount = LIST_PRICE - expectedFee;
        assertEq(sellerCreditsAfter - sellerCreditsBefore, expectedSellerAmount);

        // Fee recipient's credits increase by fee
        assertEq(feeRecipientCreditsAfter - feeRecipientCreditsBefore, expectedFee);

        // Contract's POL balance remains 0
        assertEq(contractBalanceBefore, contractBalanceAfter);
        assertEq(contractBalanceAfter, 0);

        // Verify ownership transfer
        assertEq(ipb.ownerOf(GENESIS_TOKEN_ID), buyer1);
    }

    function test_makeOffer_Success_EscrowsPOL() public {
        // Arrange: buyer1 approves IPB contract for offer amount
        vm.prank(buyer1);
        mockPol.approve(address(ipb), OFFER_AMOUNT);

        uint256 buyerBalanceBefore = mockPol.balanceOf(buyer1);
        uint256 contractBalanceBefore = mockPol.balanceOf(address(ipb));

        // Act: buyer1 makes an offer
        vm.prank(buyer1);
        ipb.exec(6, abi.encode(GENESIS_TOKEN_ID, uint128(OFFER_AMOUNT), uint64(block.timestamp + 7 days), uint256(block.timestamp + 1 hours)));

        // Assert
        uint256 buyerBalanceAfter = mockPol.balanceOf(buyer1);
        uint256 contractBalanceAfter = mockPol.balanceOf(address(ipb));

        // Buyer's POL balance decreases by OFFER_AMOUNT
        assertEq(buyerBalanceBefore - buyerBalanceAfter, OFFER_AMOUNT);

        // Contract's POL balance increases by OFFER_AMOUNT (escrowed)
        assertEq(contractBalanceAfter - contractBalanceBefore, OFFER_AMOUNT);

        // Verify offer is recorded
        (address offerBuyer, uint128 offerAmount,) = ipb.offers(GENESIS_TOKEN_ID);
        assertEq(offerBuyer, buyer1);
        assertEq(offerAmount, OFFER_AMOUNT);
    }

    function test_makeOffer_Fail_CEI_Pattern() public {
        // Arrange: buyer1 approves for less than offer amount
        vm.prank(buyer1);
        mockPol.approve(address(ipb), OFFER_AMOUNT - 1);

        // Act & Assert: buyer1 attempts to make offer
        vm.prank(buyer1);
        vm.expectRevert(IPB.POL_TransferFail.selector);
        ipb.exec(6, abi.encode(GENESIS_TOKEN_ID, uint128(OFFER_AMOUNT), uint64(block.timestamp + 7 days), uint256(block.timestamp + 1 hours)));

        // Crucially, verify that offers mapping is still empty
        (address offerBuyer,,) = ipb.offers(GENESIS_TOKEN_ID);
        assertEq(offerBuyer, address(0));

        // Verify no POL was escrowed
        assertEq(mockPol.balanceOf(address(ipb)), 0);
    }

    function test_acceptOffer_Success_DistributesCredits() public {
        // Arrange: buyer1 makes an offer
        vm.prank(buyer1);
        mockPol.approve(address(ipb), OFFER_AMOUNT);
        vm.prank(buyer1);
        ipb.exec(6, abi.encode(GENESIS_TOKEN_ID, uint128(OFFER_AMOUNT), uint64(block.timestamp + 7 days), uint256(block.timestamp + 1 hours)));

        uint256 contractBalanceBefore = mockPol.balanceOf(address(ipb));
        uint256 sellerCreditsBefore = ipb.credits(seller);
        uint256 feeRecipientCreditsBefore = ipb.credits(feeRecipient);

        // Act: seller accepts the offer
        vm.prank(seller);
        ipb.exec(8, abi.encode(GENESIS_TOKEN_ID, uint256(block.timestamp + 1 hours)));

        // Assert
        uint256 contractBalanceAfter = mockPol.balanceOf(address(ipb));
        uint256 sellerCreditsAfter = ipb.credits(seller);
        uint256 feeRecipientCreditsAfter = ipb.credits(feeRecipient);

        // Contract's POL balance does not change (POL stays in contract but is credited to users)
        assertEq(contractBalanceBefore, contractBalanceAfter);

        // Seller's credits increase by (OFFER_AMOUNT - fee)
        uint256 expectedFee = (OFFER_AMOUNT * SALE_FEE_BPS) / 10_000;
        uint256 expectedSellerAmount = OFFER_AMOUNT - expectedFee;
        assertEq(sellerCreditsAfter - sellerCreditsBefore, expectedSellerAmount);

        // Fee recipient's credits increase by fee
        assertEq(feeRecipientCreditsAfter - feeRecipientCreditsBefore, expectedFee);

        // Verify ownership transfer
        assertEq(ipb.ownerOf(GENESIS_TOKEN_ID), buyer1);

        // Verify offer is cleared
        (address offerBuyer,,) = ipb.offers(GENESIS_TOKEN_ID);
        assertEq(offerBuyer, address(0));
    }

    function test_outbidOffer_RefundsToCredits() public {
        // Arrange: buyer1 makes an offer
        vm.prank(buyer1);
        mockPol.approve(address(ipb), OFFER_AMOUNT);
        vm.prank(buyer1);
        ipb.exec(6, abi.encode(GENESIS_TOKEN_ID, uint128(OFFER_AMOUNT), uint64(block.timestamp + 7 days), uint256(block.timestamp + 1 hours)));

        // buyer2 makes a higher offer
        vm.prank(buyer2);
        mockPol.approve(address(ipb), HIGHER_OFFER);

        uint256 buyer1CreditsBefore = ipb.credits(buyer1);
        uint256 contractBalanceBefore = mockPol.balanceOf(address(ipb));

        // Act: buyer2 makes higher offer
        vm.prank(buyer2);
        ipb.exec(6, abi.encode(GENESIS_TOKEN_ID, uint128(HIGHER_OFFER), uint64(block.timestamp + 7 days), uint256(block.timestamp + 1 hours)));

        // Assert
        uint256 buyer1CreditsAfter = ipb.credits(buyer1);
        uint256 contractBalanceAfter = mockPol.balanceOf(address(ipb));

        // buyer1's credits increase by OFFER_AMOUNT (refunded)
        assertEq(buyer1CreditsAfter - buyer1CreditsBefore, OFFER_AMOUNT);

        // Contract's POL balance is now (OFFER_AMOUNT + HIGHER_OFFER - OFFER_AMOUNT) = HIGHER_OFFER
        assertEq(contractBalanceAfter - contractBalanceBefore, HIGHER_OFFER);

        // Verify new offer is recorded
        (address offerBuyer, uint128 offerAmount,) = ipb.offers(GENESIS_TOKEN_ID);
        assertEq(offerBuyer, buyer2);
        assertEq(offerAmount, HIGHER_OFFER);
    }

    function test_proposeRent_Success() public {
        uint256 dailyRate = 10 * 1e18;
        uint64 daysCount = 30;
        uint256 totalAmount = dailyRate * daysCount;

        // Arrange: buyer1 approves IPB contract for rent proposal
        vm.prank(buyer1);
        mockPol.approve(address(ipb), totalAmount);

        uint256 buyerBalanceBefore = mockPol.balanceOf(buyer1);
        uint256 contractBalanceBefore = mockPol.balanceOf(address(ipb));

        // Act: buyer1 proposes rent
        vm.prank(buyer1);
        ipb.exec(9, abi.encode(GENESIS_TOKEN_ID, uint128(dailyRate), daysCount, uint64(block.timestamp + 7 days), uint256(block.timestamp + 1 hours)));

        // Assert
        uint256 buyerBalanceAfter = mockPol.balanceOf(buyer1);
        uint256 contractBalanceAfter = mockPol.balanceOf(address(ipb));

        // Buyer's POL balance decreases by totalAmount
        assertEq(buyerBalanceBefore - buyerBalanceAfter, totalAmount);

        // Contract's POL balance increases by totalAmount (escrowed)
        assertEq(contractBalanceAfter - contractBalanceBefore, totalAmount);

        // Verify rent proposal is recorded
        (address proposer, uint128 total,,,) = ipb.rentProposals(GENESIS_TOKEN_ID);
        assertEq(proposer, buyer1);
        assertEq(total, totalAmount);
    }
}