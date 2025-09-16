// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title A1_EscrowAccounting - Invariant A1: Escrow Accounting Equals Live Sums
 * @notice Ensures that escrow totals match the sum of active offers and rent proposals
 * @dev Validates:
 *      - totalOffersEscrowed == sum_over_tokens(offers[tokenId].amount)
 *      - totalRentEscrowed == sum_over_tokens(rentProposals[tokenId].totalAmount)
 *      This ensures perfect accounting without leaks or double-counting
 */
contract A1_EscrowAccounting is Test {
    Handler public handler;
    IPB public ipb;

    address public alice;
    address public feeRecipient;

    function setUp() public {
        alice = tx.origin;
        feeRecipient = makeAddr("feeRecipient");
        ipb = new IPB(alice, feeRecipient);
        handler = new Handler(ipb);
        targetContract(address(handler));
    }

    /**
     * @notice Invariant A1: Escrow Accounting Equals Live Sums
     * @dev Checks that stored escrow totals match calculated sums from mappings
     */
    function invariant_escrowAccounting() public view {
        (uint256 storedOfferEscrow, uint256 storedRentEscrow) = ipb.totalEscrowed();

        (uint256 calculatedOfferEscrow, uint256 calculatedRentEscrow) = calculateLiveEscrowTotals();

        assertEq(
            storedOfferEscrow, calculatedOfferEscrow,
            string(abi.encodePacked(
                "A1 violated: Stored offer escrow ", vm.toString(storedOfferEscrow),
                " != calculated offer escrow ", vm.toString(calculatedOfferEscrow)
            ))
        );

        assertEq(
            storedRentEscrow, calculatedRentEscrow,
            string(abi.encodePacked(
                "A1 violated: Stored rent escrow ", vm.toString(storedRentEscrow),
                " != calculated rent escrow ", vm.toString(calculatedRentEscrow)
            ))
        );
    }

    /**
     * @notice Calculate live escrow totals from mappings
     * @return offerEscrowTotal Sum of all active offer amounts
     * @return rentEscrowTotal Sum of all active rent proposal amounts
     */
    function calculateLiveEscrowTotals() public view returns (uint256 offerEscrowTotal, uint256 rentEscrowTotal) {
        uint256 maxTokenId = ipb.nextTokenId();

        // Sum all active offers
        for (uint256 tokenId = 1; tokenId < maxTokenId; tokenId++) {
            (address offerBuyer, uint128 offerAmount, ) = ipb.offers(tokenId);
            if (offerBuyer != address(0)) {
                offerEscrowTotal += uint256(offerAmount);
            }

            (address proposer, uint128 totalAmount, , , ) = ipb.rentProposals(tokenId);
            if (proposer != address(0)) {
                rentEscrowTotal += uint256(totalAmount);
            }
        }
    }

    /**
     * @notice Get detailed escrow accounting information
     * @return storedOfferEscrow Stored total offer escrow
     * @return storedRentEscrow Stored total rent escrow
     * @return calculatedOfferEscrow Calculated total offer escrow
     * @return calculatedRentEscrow Calculated total rent escrow
     * @return offerDiscrepancy Absolute difference in offer escrow
     * @return rentDiscrepancy Absolute difference in rent escrow
     * @return activeOfferCount Number of active offers
     * @return activeProposalCount Number of active rent proposals
     */
    function getEscrowAccountingDetails() external view returns (
        uint256 storedOfferEscrow,
        uint256 storedRentEscrow,
        uint256 calculatedOfferEscrow,
        uint256 calculatedRentEscrow,
        uint256 offerDiscrepancy,
        uint256 rentDiscrepancy,
        uint256 activeOfferCount,
        uint256 activeProposalCount
    ) {
        (storedOfferEscrow, storedRentEscrow) = ipb.totalEscrowed();
        (calculatedOfferEscrow, calculatedRentEscrow) = calculateLiveEscrowTotals();

        offerDiscrepancy = storedOfferEscrow > calculatedOfferEscrow
            ? storedOfferEscrow - calculatedOfferEscrow
            : calculatedOfferEscrow - storedOfferEscrow;

        rentDiscrepancy = storedRentEscrow > calculatedRentEscrow
            ? storedRentEscrow - calculatedRentEscrow
            : calculatedRentEscrow - storedRentEscrow;

        // Count active offers and proposals
        uint256 maxTokenId = ipb.nextTokenId();
        for (uint256 tokenId = 1; tokenId < maxTokenId; tokenId++) {
            (address offerBuyer, , ) = ipb.offers(tokenId);
            if (offerBuyer != address(0)) {
                activeOfferCount++;
            }

            (address proposer, , , , ) = ipb.rentProposals(tokenId);
            if (proposer != address(0)) {
                activeProposalCount++;
            }
        }
    }

    /**
     * @notice Get breakdown of all active offers
     * @return tokenIds Array of token IDs with active offers
     * @return buyers Array of buyer addresses
     * @return amounts Array of offer amounts
     */
    function getActiveOffersBreakdown() external view returns (
        uint256[] memory tokenIds,
        address[] memory buyers,
        uint256[] memory amounts
    ) {
        uint256 maxTokenId = ipb.nextTokenId();

        // First pass: count active offers
        uint256 activeCount = 0;
        for (uint256 tokenId = 1; tokenId < maxTokenId; tokenId++) {
            (address offerBuyer, , ) = ipb.offers(tokenId);
            if (offerBuyer != address(0)) {
                activeCount++;
            }
        }

        // Second pass: collect offer data
        tokenIds = new uint256[](activeCount);
        buyers = new address[](activeCount);
        amounts = new uint256[](activeCount);

        uint256 index = 0;
        for (uint256 tokenId = 1; tokenId < maxTokenId && index < activeCount; tokenId++) {
            (address offerBuyer, uint128 offerAmount, ) = ipb.offers(tokenId);
            if (offerBuyer != address(0)) {
                tokenIds[index] = tokenId;
                buyers[index] = offerBuyer;
                amounts[index] = uint256(offerAmount);
                index++;
            }
        }
    }

    /**
     * @notice Get breakdown of all active rent proposals
     * @return tokenIds Array of token IDs with active proposals
     * @return proposers Array of proposer addresses
     * @return amounts Array of proposal total amounts
     */
    function getActiveProposalsBreakdown() external view returns (
        uint256[] memory tokenIds,
        address[] memory proposers,
        uint256[] memory amounts
    ) {
        uint256 maxTokenId = ipb.nextTokenId();

        // First pass: count active proposals
        uint256 activeCount = 0;
        for (uint256 tokenId = 1; tokenId < maxTokenId; tokenId++) {
            (address proposer, , , , ) = ipb.rentProposals(tokenId);
            if (proposer != address(0)) {
                activeCount++;
            }
        }

        // Second pass: collect proposal data
        tokenIds = new uint256[](activeCount);
        proposers = new address[](activeCount);
        amounts = new uint256[](activeCount);

        uint256 index = 0;
        for (uint256 tokenId = 1; tokenId < maxTokenId && index < activeCount; tokenId++) {
            (address proposer, uint128 totalAmount, , , ) = ipb.rentProposals(tokenId);
            if (proposer != address(0)) {
                tokenIds[index] = tokenId;
                proposers[index] = proposer;
                amounts[index] = uint256(totalAmount);
                index++;
            }
        }
    }

    /**
     * @notice Check if escrow accounting is correct
     * @return correct Whether escrow accounting matches
     */
    function isEscrowAccountingCorrect() external view returns (bool correct) {
        (uint256 storedOfferEscrow, uint256 storedRentEscrow) = ipb.totalEscrowed();
        (uint256 calculatedOfferEscrow, uint256 calculatedRentEscrow) = calculateLiveEscrowTotals();

        return (storedOfferEscrow == calculatedOfferEscrow && storedRentEscrow == calculatedRentEscrow);
    }

    /**
     * @notice Manual test for escrow accounting with offers
     */
    function test_escrowAccountingWithOffers() public {
        // Initially no escrow
        assertTrue(this.isEscrowAccountingCorrect(), "Initial escrow accounting should be correct");

        (uint256 storedOffer, uint256 storedRent) = ipb.totalEscrowed();
        assertEq(storedOffer, 0, "Should have no offer escrow initially");
        assertEq(storedRent, 0, "Should have no rent escrow initially");

        // Create an offer
        uint128 offerAmount = 50e18;
        vm.prank(handler.bob());
        vm.deal(handler.bob(), offerAmount);
        ipb.exec{value: offerAmount}(6, abi.encode(1, offerAmount, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Check escrow accounting after offer
        assertTrue(this.isEscrowAccountingCorrect(), "Escrow accounting should be correct after offer");

        (uint256 calculatedOffer, uint256 calculatedRent) = calculateLiveEscrowTotals();
        (storedOffer, storedRent) = ipb.totalEscrowed();

        assertEq(calculatedOffer, uint256(offerAmount), "Calculated offer escrow should match offer amount");
        assertEq(storedOffer, calculatedOffer, "Stored offer escrow should match calculated");
        assertEq(calculatedRent, 0, "Should still have no rent escrow");
        assertEq(storedRent, 0, "Stored rent escrow should be zero");

        // Cancel the offer
        vm.prank(handler.bob());
        ipb.exec(7, abi.encode(1));

        // Check escrow accounting after cancellation
        assertTrue(this.isEscrowAccountingCorrect(), "Escrow accounting should be correct after cancellation");

        (calculatedOffer, calculatedRent) = calculateLiveEscrowTotals();
        (storedOffer, storedRent) = ipb.totalEscrowed();

        assertEq(calculatedOffer, 0, "Calculated offer escrow should be zero after cancellation");
        assertEq(storedOffer, 0, "Stored offer escrow should be zero after cancellation");
    }

    /**
     * @notice Manual test for escrow accounting with rent proposals
     */
    function test_escrowAccountingWithRentProposals() public {
        // Create a rent proposal
        uint128 dailyRate = 1e18;
        uint64 daysCount = 30;
        uint256 totalAmount = uint256(dailyRate) * uint256(daysCount);

        vm.prank(handler.bob());
        vm.deal(handler.bob(), totalAmount);
        ipb.exec{value: totalAmount}(9, abi.encode(1, dailyRate, daysCount, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Check escrow accounting after proposal
        assertTrue(this.isEscrowAccountingCorrect(), "Escrow accounting should be correct after proposal");

        (uint256 calculatedOffer, uint256 calculatedRent) = calculateLiveEscrowTotals();
        (uint256 storedOffer, uint256 storedRent) = ipb.totalEscrowed();

        assertEq(calculatedRent, totalAmount, "Calculated rent escrow should match proposal amount");
        assertEq(storedRent, calculatedRent, "Stored rent escrow should match calculated");
        assertEq(calculatedOffer, 0, "Should have no offer escrow");
        assertEq(storedOffer, 0, "Stored offer escrow should be zero");

        // Accept the proposal
        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(11, abi.encode(1, block.timestamp + 30 minutes));

        // Check escrow accounting after acceptance (should clear escrow)
        assertTrue(this.isEscrowAccountingCorrect(), "Escrow accounting should be correct after acceptance");

        (calculatedOffer, calculatedRent) = calculateLiveEscrowTotals();
        (storedOffer, storedRent) = ipb.totalEscrowed();

        assertEq(calculatedRent, 0, "Calculated rent escrow should be zero after acceptance");
        assertEq(storedRent, 0, "Stored rent escrow should be zero after acceptance");
    }

    /**
     * @notice Manual test for escrow accounting with multiple intents
     */
    function test_escrowAccountingWithMultipleIntents() public {
        // First, subdivide to create multiple tokens
        uint256 fee = ipb.subdivideFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1));

        // Create offers on multiple tokens
        uint128 offer1Amount = 50e18;
        uint128 offer2Amount = 75e18;

        vm.prank(handler.bob());
        vm.deal(handler.bob(), offer1Amount);
        ipb.exec{value: offer1Amount}(6, abi.encode(2, offer1Amount, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        vm.prank(handler.charlie());
        vm.deal(handler.charlie(), offer2Amount);
        ipb.exec{value: offer2Amount}(6, abi.encode(3, offer2Amount, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Create rent proposals on different tokens
        uint256 rent1Total = 30e18;
        uint256 rent2Total = 45e18;

        vm.prank(handler.dave());
        vm.deal(handler.dave(), rent1Total);
        ipb.exec{value: rent1Total}(9, abi.encode(4, 1e18, 30, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        vm.prank(handler.eve());
        vm.deal(handler.eve(), rent2Total);
        ipb.exec{value: rent2Total}(9, abi.encode(5, 1.5e18, 30, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Check escrow accounting with multiple intents
        assertTrue(this.isEscrowAccountingCorrect(), "Escrow accounting should be correct with multiple intents");

        (uint256 calculatedOffer, uint256 calculatedRent) = calculateLiveEscrowTotals();
        (uint256 storedOffer, uint256 storedRent) = ipb.totalEscrowed();

        uint256 expectedOfferTotal = uint256(offer1Amount) + uint256(offer2Amount);
        uint256 expectedRentTotal = rent1Total + rent2Total;

        assertEq(calculatedOffer, expectedOfferTotal, "Calculated offer escrow should match sum of offers");
        assertEq(calculatedRent, expectedRentTotal, "Calculated rent escrow should match sum of proposals");
        assertEq(storedOffer, calculatedOffer, "Stored offer escrow should match calculated");
        assertEq(storedRent, calculatedRent, "Stored rent escrow should match calculated");

        // Get detailed breakdown
        (uint256[] memory offerTokens, address[] memory buyers, uint256[] memory offerAmounts) = this.getActiveOffersBreakdown();
        (uint256[] memory proposalTokens, address[] memory proposers, uint256[] memory proposalAmounts) = this.getActiveProposalsBreakdown();

        assertEq(offerTokens.length, 2, "Should have 2 active offers");
        assertEq(proposalTokens.length, 2, "Should have 2 active proposals");

        uint256 sumOfferAmounts = 0;
        for (uint256 i = 0; i < offerAmounts.length; i++) {
            sumOfferAmounts += offerAmounts[i];
        }
        assertEq(sumOfferAmounts, expectedOfferTotal, "Sum of offer amounts should match expected total");

        uint256 sumProposalAmounts = 0;
        for (uint256 i = 0; i < proposalAmounts.length; i++) {
            sumProposalAmounts += proposalAmounts[i];
        }
        assertEq(sumProposalAmounts, expectedRentTotal, "Sum of proposal amounts should match expected total");
    }

    /**
     * @notice Test escrow accounting edge cases
     */
    function test_escrowAccountingEdgeCases() public {
        // Test with no active intents
        (uint256 storedOffer, uint256 storedRent, uint256 calculatedOffer, uint256 calculatedRent, uint256 offerDiscrepancy, uint256 rentDiscrepancy, uint256 activeOfferCount, uint256 activeProposalCount) = this.getEscrowAccountingDetails();

        assertEq(storedOffer, 0, "Should have no stored offer escrow initially");
        assertEq(storedRent, 0, "Should have no stored rent escrow initially");
        assertEq(calculatedOffer, 0, "Should have no calculated offer escrow initially");
        assertEq(calculatedRent, 0, "Should have no calculated rent escrow initially");
        assertEq(offerDiscrepancy, 0, "Should have no offer discrepancy initially");
        assertEq(rentDiscrepancy, 0, "Should have no rent discrepancy initially");
        assertEq(activeOfferCount, 0, "Should have no active offers initially");
        assertEq(activeProposalCount, 0, "Should have no active proposals initially");

        // Test empty breakdowns
        (uint256[] memory offerTokens, address[] memory buyers, uint256[] memory offerAmounts) = this.getActiveOffersBreakdown();
        (uint256[] memory proposalTokens, address[] memory proposers, uint256[] memory proposalAmounts) = this.getActiveProposalsBreakdown();

        assertEq(offerTokens.length, 0, "Should have empty offer breakdown initially");
        assertEq(proposalTokens.length, 0, "Should have empty proposal breakdown initially");
    }

    /**
     * @notice Negative test - verify escrow accounting remains consistent after failed operations
     */
    function test_escrowAccountingAfterFailedOperations() public {
        // Verify initial accounting is correct
        (uint256 initialStoredOffer, uint256 initialStoredRent) = ipb.totalEscrowed();
        (uint256 initialCalcOffer, uint256 initialCalcRent) = calculateLiveEscrowTotals();
        assertEq(initialStoredOffer, initialCalcOffer, "Initial offer escrow should be consistent");
        assertEq(initialStoredRent, initialCalcRent, "Initial rent escrow should be consistent");

        vm.startPrank(tx.origin, tx.origin);

        // Try to make offer with insufficient funds (should fail)
        vm.deal(tx.origin, 100e18 - 1);  // Insufficient funds
        vm.expectRevert();
        ipb.exec{value: 100e18 - 1}(6, abi.encode(1, 100e18, block.timestamp + 1 hours, block.timestamp + 1 hours));

        // Escrow should remain unchanged after failed offer
        (uint256 afterFailedOfferStored, uint256 afterFailedRentStored) = ipb.totalEscrowed();
        (uint256 afterFailedOfferCalc, uint256 afterFailedRentCalc) = calculateLiveEscrowTotals();
        assertEq(afterFailedOfferStored, initialStoredOffer, "Stored offer escrow should be unchanged after failed operation");
        assertEq(afterFailedOfferCalc, initialCalcOffer, "Calculated offer escrow should be unchanged after failed operation");

        // Try to make rent proposal with insufficient funds (should fail)
        uint128 dailyRate = 10e18;
        uint64 daysCount = 7;
        uint128 totalAmount = dailyRate * daysCount;

        vm.deal(tx.origin, totalAmount - 1);  // Insufficient funds
        vm.expectRevert();
        ipb.exec{value: totalAmount - 1}(9, abi.encode(1, dailyRate, daysCount, block.timestamp + 1 hours, block.timestamp + 1 hours));

        // Escrow should remain unchanged after failed rent proposal
        (uint256 afterFailedRent2Stored, uint256 afterFailedRent2StoredRent) = ipb.totalEscrowed();
        (uint256 afterFailedRent2Calc, uint256 afterFailedRent2CalcRent) = calculateLiveEscrowTotals();
        assertEq(afterFailedRent2Stored, initialStoredOffer, "Stored offer escrow should be unchanged after failed rent proposal");
        assertEq(afterFailedRent2StoredRent, initialStoredRent, "Stored rent escrow should be unchanged after failed rent proposal");

        vm.stopPrank();

        // Final verification: accounting should be perfectly consistent
        (uint256 finalStoredOffer, uint256 finalStoredRent) = ipb.totalEscrowed();
        (uint256 finalCalcOffer, uint256 finalCalcRent) = calculateLiveEscrowTotals();

        assertEq(finalStoredOffer, finalCalcOffer, "Final offer escrow should be consistent after all failed operations");
        assertEq(finalStoredRent, finalCalcRent, "Final rent escrow should be consistent after all failed operations");
        assertEq(finalStoredOffer, initialStoredOffer, "Final stored offer should equal initial after no successful operations");
        assertEq(finalStoredRent, initialStoredRent, "Final stored rent should equal initial after no successful operations");
    }
}