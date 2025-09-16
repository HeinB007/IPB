// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title A2_ContractSolvency - Invariant A2: Contract Solvency (No Deficit)
 * @notice Ensures that the contract always has sufficient POL to cover all liabilities
 * @dev Validates: address(this).balance >= totalCredits + totalOffersEscrowed + totalRentEscrowed
 *      This ensures the contract can always fulfill all withdrawal and refund obligations
 *      Note: Uses >= because receive() can accept forced funds, creating surplus
 */
contract A2_ContractSolvency is Test {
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
     * @notice Invariant A2: Contract Solvency (No Deficit)
     * @dev Checks that contract balance covers all liabilities
     */
    function invariant_contractSolvency() public view {
        uint256 contractBalance = address(ipb).balance;
        uint256 totalLiabilities = calculateTotalLiabilities();

        assertTrue(
            contractBalance >= totalLiabilities,
            string(abi.encodePacked(
                "A2 violated: Contract balance ", vm.toString(contractBalance),
                " < total liabilities ", vm.toString(totalLiabilities)
            ))
        );
    }

    /**
     * @notice Calculate total contract liabilities
     * @return totalLiabilities Sum of all credits + escrows
     */
    function calculateTotalLiabilities() public view returns (uint256 totalLiabilities) {
        uint256 totalCredits = calculateTotalCredits();
        (uint256 totalOfferEscrow, uint256 totalRentEscrow) = ipb.totalEscrowed();

        totalLiabilities = totalCredits + totalOfferEscrow + totalRentEscrow;
    }

    /**
     * @notice Calculate total credits across all known credit holders
     * @return totalCredits Sum of all user credits
     */
    function calculateTotalCredits() public view returns (uint256 totalCredits) {
        address[] memory creditHolders = handler.getCreditHolders();

        for (uint256 i = 0; i < creditHolders.length; i++) {
            address holder = creditHolders[i];
            uint256 credits = ipb.credits(holder);
            totalCredits += credits;
        }
    }

    /**
     * @notice Get detailed solvency information
     * @return contractBalance Current contract POL balance
     * @return totalCredits Sum of all user credits
     * @return totalOfferEscrow Total escrowed offer amounts
     * @return totalRentEscrow Total escrowed rent amounts
     * @return totalLiabilities Sum of all liabilities
     * @return surplus Amount of surplus (if balance > liabilities)
     * @return isSolvent Whether the contract is solvent
     * @return creditHolderCount Number of addresses with credits
     */
    function getSolvencyDetails() external view returns (
        uint256 contractBalance,
        uint256 totalCredits,
        uint256 totalOfferEscrow,
        uint256 totalRentEscrow,
        uint256 totalLiabilities,
        uint256 surplus,
        bool isSolvent,
        uint256 creditHolderCount
    ) {
        contractBalance = address(ipb).balance;
        totalCredits = calculateTotalCredits();
        (totalOfferEscrow, totalRentEscrow) = ipb.totalEscrowed();
        totalLiabilities = totalCredits + totalOfferEscrow + totalRentEscrow;

        isSolvent = (contractBalance >= totalLiabilities);
        surplus = isSolvent ? contractBalance - totalLiabilities : 0;

        address[] memory creditHolders = handler.getCreditHolders();
        creditHolderCount = creditHolders.length;
    }

    /**
     * @notice Get breakdown of all credit holders
     * @return holders Array of credit holder addresses
     * @return credits Array of credit amounts
     * @return totalAmount Sum of all credits
     */
    function getCreditHoldersBreakdown() external view returns (
        address[] memory holders,
        uint256[] memory credits,
        uint256 totalAmount
    ) {
        address[] memory creditHolders = handler.getCreditHolders();

        // Count holders with non-zero credits
        uint256 activeCount = 0;
        for (uint256 i = 0; i < creditHolders.length; i++) {
            if (ipb.credits(creditHolders[i]) > 0) {
                activeCount++;
            }
        }

        // Collect active credit holders
        holders = new address[](activeCount);
        credits = new uint256[](activeCount);

        uint256 index = 0;
        for (uint256 i = 0; i < creditHolders.length && index < activeCount; i++) {
            address holder = creditHolders[i];
            uint256 creditAmount = ipb.credits(holder);
            if (creditAmount > 0) {
                holders[index] = holder;
                credits[index] = creditAmount;
                totalAmount += creditAmount;
                index++;
            }
        }
    }

    /**
     * @notice Check if the contract is currently solvent
     * @return solvent Whether the contract is solvent
     */
    function isContractSolvent() external view returns (bool solvent) {
        uint256 contractBalance = address(ipb).balance;
        uint256 totalLiabilities = calculateTotalLiabilities();
        return (contractBalance >= totalLiabilities);
    }

    /**
     * @notice Calculate solvency ratio (balance / liabilities)
     * @return ratio Solvency ratio in basis points (10000 = 100%)
     */
    function getSolvencyRatio() external view returns (uint256 ratio) {
        uint256 totalLiabilities = calculateTotalLiabilities();
        if (totalLiabilities == 0) {
            return type(uint256).max; // Infinite ratio when no liabilities
        }

        uint256 contractBalance = address(ipb).balance;
        ratio = (contractBalance * 10000) / totalLiabilities;
    }

    /**
     * @notice Simulate withdrawal of all credits and check remaining solvency
     * @return wouldRemainSolvent Whether contract would remain solvent after all withdrawals
     * @return remainingBalance Balance after all credit withdrawals
     * @return remainingLiabilities Escrow liabilities after withdrawals
     */
    function simulateAllWithdrawals() external view returns (
        bool wouldRemainSolvent,
        uint256 remainingBalance,
        uint256 remainingLiabilities
    ) {
        uint256 contractBalance = address(ipb).balance;
        uint256 totalCredits = calculateTotalCredits();
        (uint256 totalOfferEscrow, uint256 totalRentEscrow) = ipb.totalEscrowed();

        remainingBalance = contractBalance >= totalCredits ? contractBalance - totalCredits : 0;
        remainingLiabilities = totalOfferEscrow + totalRentEscrow;
        wouldRemainSolvent = (remainingBalance >= remainingLiabilities);
    }

    /**
     * @notice Manual test for solvency with simple transactions
     */
    function test_solvencyWithSimpleTransactions() public {
        // Initially should be solvent
        assertTrue(this.isContractSolvent(), "Contract should be solvent initially");

        uint256 initialBalance = address(ipb).balance;
        assertEq(initialBalance, 0, "Contract should have no initial balance");

        // Create an offer (adds to balance and escrow)
        uint128 offerAmount = 50e18;
        vm.prank(handler.bob());
        vm.deal(handler.bob(), offerAmount);
        ipb.exec{value: offerAmount}(6, abi.encode(1, offerAmount, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Should still be solvent
        assertTrue(this.isContractSolvent(), "Contract should be solvent after offer");

        (uint256 contractBalance, uint256 totalCredits, uint256 totalOfferEscrow, uint256 totalRentEscrow, uint256 totalLiabilities, uint256 surplus, bool isSolvent, ) = this.getSolvencyDetails();

        assertEq(contractBalance, uint256(offerAmount), "Contract balance should equal offer amount");
        assertEq(totalCredits, 0, "Should have no credits yet");
        assertEq(totalOfferEscrow, uint256(offerAmount), "Offer escrow should equal offer amount");
        assertEq(totalRentEscrow, 0, "Should have no rent escrow");
        assertEq(totalLiabilities, uint256(offerAmount), "Total liabilities should equal offer amount");
        assertEq(surplus, 0, "Should have no surplus (balance exactly covers liabilities)");
        assertTrue(isSolvent, "Contract should be solvent");

        // Cancel offer (moves from escrow to credits)
        vm.prank(handler.bob());
        ipb.exec(7, abi.encode(1));

        assertTrue(this.isContractSolvent(), "Contract should be solvent after offer cancellation");

        (contractBalance, totalCredits, totalOfferEscrow, totalRentEscrow, totalLiabilities, surplus, isSolvent, ) = this.getSolvencyDetails();

        assertEq(contractBalance, uint256(offerAmount), "Contract balance should remain the same");
        assertEq(totalCredits, uint256(offerAmount), "Credits should equal former offer amount");
        assertEq(totalOfferEscrow, 0, "Offer escrow should be zero after cancellation");
        assertEq(totalLiabilities, uint256(offerAmount), "Total liabilities should remain the same");
        assertTrue(isSolvent, "Contract should still be solvent");
    }

    /**
     * @notice Manual test for solvency with credit withdrawals
     */
    function test_solvencyWithWithdrawals() public {
        // Create and cancel an offer to generate credits
        uint128 offerAmount = 50e18;
        vm.prank(handler.bob());
        vm.deal(handler.bob(), offerAmount);
        ipb.exec{value: offerAmount}(6, abi.encode(1, offerAmount, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        vm.prank(handler.bob());
        ipb.exec(7, abi.encode(1));

        // Check solvency before withdrawal
        (bool wouldRemainSolvent, uint256 remainingBalance, uint256 remainingLiabilities) = this.simulateAllWithdrawals();
        assertTrue(wouldRemainSolvent, "Contract should remain solvent after simulated withdrawals");
        assertEq(remainingBalance, 0, "Should have zero balance after withdrawing all credits");
        assertEq(remainingLiabilities, 0, "Should have no remaining liabilities");

        // Withdraw credits
        vm.prank(handler.bob());
        ipb.exec(15, abi.encode(uint256(offerAmount)));

        // Should still be solvent (now with zero balance and zero liabilities)
        assertTrue(this.isContractSolvent(), "Contract should be solvent after withdrawal");

        (uint256 contractBalance, uint256 totalCredits, , , uint256 totalLiabilities, , bool isSolvent, ) = this.getSolvencyDetails();

        assertEq(contractBalance, 0, "Contract balance should be zero after withdrawal");
        assertEq(totalCredits, 0, "Total credits should be zero after withdrawal");
        assertEq(totalLiabilities, 0, "Total liabilities should be zero after withdrawal");
        assertTrue(isSolvent, "Contract should be solvent");
    }

    /**
     * @notice Manual test for solvency with multiple liability types
     */
    function test_solvencyWithMultipleLiabilityTypes() public {
        // First, subdivide to create multiple tokens
        uint256 subdivisionFee = ipb.subdivideFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, subdivisionFee);
        ipb.exec{value: subdivisionFee}(1, abi.encode(1));

        // Create an offer
        uint128 offerAmount = 50e18;
        vm.prank(handler.bob());
        vm.deal(handler.bob(), offerAmount);
        ipb.exec{value: offerAmount}(6, abi.encode(2, offerAmount, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Create a rent proposal
        uint256 rentTotal = 30e18;
        vm.prank(handler.charlie());
        vm.deal(handler.charlie(), rentTotal);
        ipb.exec{value: rentTotal}(9, abi.encode(3, 1e18, 30, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Should be solvent with mixed liabilities
        assertTrue(this.isContractSolvent(), "Contract should be solvent with mixed liabilities");

        (uint256 contractBalance, uint256 totalCredits, uint256 totalOfferEscrow, uint256 totalRentEscrow, uint256 totalLiabilities, uint256 surplus, bool isSolvent, uint256 creditHolderCount) = this.getSolvencyDetails();

        uint256 expectedBalance = subdivisionFee + uint256(offerAmount) + rentTotal;
        uint256 expectedOfferEscrow = uint256(offerAmount);
        uint256 expectedRentEscrow = rentTotal;
        uint256 expectedCredits = subdivisionFee; // Fee goes to feeRecipient as credits

        assertEq(contractBalance, expectedBalance, "Contract balance should equal total received");
        assertEq(totalOfferEscrow, expectedOfferEscrow, "Offer escrow should match offer amount");
        assertEq(totalRentEscrow, expectedRentEscrow, "Rent escrow should match proposal amount");
        assertEq(totalCredits, expectedCredits, "Credits should match fee amount");
        assertEq(totalLiabilities, expectedCredits + expectedOfferEscrow + expectedRentEscrow, "Total liabilities should sum correctly");
        assertTrue(isSolvent, "Contract should be solvent");
        assertGt(creditHolderCount, 0, "Should have credit holders");

        // Get credit holders breakdown
        (address[] memory holders, uint256[] memory credits, uint256 totalCreditAmount) = this.getCreditHoldersBreakdown();
        assertGt(holders.length, 0, "Should have credit holders");
        assertEq(totalCreditAmount, totalCredits, "Total credit amount should match calculated credits");
    }

    /**
     * @notice Test solvency with forced funds
     */
    function test_solvencyWithForcedFunds() public {
        // Send forced funds to contract
        uint256 forcedAmount = 100e18;
        vm.deal(address(this), forcedAmount);
        (bool success, ) = address(ipb).call{value: forcedAmount}("");
        assertTrue(success, "Forced funds transfer should succeed");

        // Contract should be solvent with surplus
        assertTrue(this.isContractSolvent(), "Contract should be solvent with forced funds");

        (uint256 contractBalance, uint256 totalCredits, uint256 totalOfferEscrow, uint256 totalRentEscrow, uint256 totalLiabilities, uint256 surplus, bool isSolvent, ) = this.getSolvencyDetails();

        assertEq(contractBalance, forcedAmount, "Contract balance should include forced funds");
        assertEq(totalCredits, 0, "Should have no credits");
        assertEq(totalOfferEscrow, 0, "Should have no offer escrow");
        assertEq(totalRentEscrow, 0, "Should have no rent escrow");
        assertEq(totalLiabilities, 0, "Should have no liabilities");
        assertEq(surplus, forcedAmount, "Surplus should equal forced funds");
        assertTrue(isSolvent, "Contract should be solvent");

        // Solvency ratio should be infinite (no liabilities)
        uint256 ratio = this.getSolvencyRatio();
        assertEq(ratio, type(uint256).max, "Solvency ratio should be infinite with no liabilities");
    }

    /**
     * @notice Test edge cases for solvency calculations
     */
    function test_solvencyEdgeCases() public {
        // Test with no liabilities
        assertTrue(this.isContractSolvent(), "Contract should be solvent with no liabilities");

        uint256 ratio = this.getSolvencyRatio();
        assertEq(ratio, type(uint256).max, "Solvency ratio should be infinite with no liabilities");

        // Test simulation with no credits
        (bool wouldRemainSolvent, uint256 remainingBalance, uint256 remainingLiabilities) = this.simulateAllWithdrawals();
        assertTrue(wouldRemainSolvent, "Should remain solvent with no credits to withdraw");
        assertEq(remainingBalance, 0, "Should have zero remaining balance");
        assertEq(remainingLiabilities, 0, "Should have zero remaining liabilities");

        // Test empty credit holders breakdown
        (address[] memory holders, uint256[] memory credits, uint256 totalAmount) = this.getCreditHoldersBreakdown();
        assertEq(holders.length, 0, "Should have no credit holders initially");
        assertEq(totalAmount, 0, "Should have zero total credits initially");
    }

    /**
     * @notice Test solvency under stress conditions
     */
    function test_solvencyUnderStress() public {
        // Create many small transactions to test accounting robustness
        uint256 smallAmount = 1e18;

        for (uint256 i = 0; i < 5; i++) {
            // Create offer
            vm.prank(handler.bob());
            vm.deal(handler.bob(), smallAmount);
            ipb.exec{value: smallAmount}(6, abi.encode(1, uint128(smallAmount), block.timestamp + 1 hours, block.timestamp + 30 minutes));

            // Should remain solvent
            assertTrue(this.isContractSolvent(), "Contract should remain solvent during stress test");

            // Cancel offer
            vm.prank(handler.bob());
            ipb.exec(7, abi.encode(1));

            // Should still be solvent
            assertTrue(this.isContractSolvent(), "Contract should remain solvent after cancellation in stress test");
        }

        // Final solvency check
        (uint256 contractBalance, , , , uint256 totalLiabilities, , bool isSolvent, ) = this.getSolvencyDetails();

        assertEq(contractBalance, smallAmount * 5, "Contract balance should accumulate all payments");
        assertEq(totalLiabilities, smallAmount * 5, "Total liabilities should equal accumulated credits");
        assertTrue(isSolvent, "Contract should be solvent after stress test");
    }
}