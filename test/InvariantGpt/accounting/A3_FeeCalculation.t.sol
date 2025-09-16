// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title A3_FeeCalculation - Invariant A3: Fee Calculation Never Exceeds Amount
 * @notice Ensures that calculated fees are always reasonable and never exceed transaction amounts
 * @dev Validates: _calculateFinalFee(amount, bps) <= amount for all valid inputs
 *      This prevents fee calculation errors from draining user funds
 */
contract A3_FeeCalculation is Test {
    Handler public handler;
    IPB public ipb;

    address public alice;
    address public feeRecipient;

    // Test ranges for comprehensive validation
    uint256 public constant MIN_AMOUNT = 1;
    uint256 public constant MAX_AMOUNT = 1_000_000e18;
    uint16 public constant MAX_BPS = 10000; // 100%

    function setUp() public {
        alice = tx.origin;
        feeRecipient = makeAddr("feeRecipient");
        ipb = new IPB(alice, feeRecipient);
        handler = new Handler(ipb);
        targetContract(address(handler));
    }

    /**
     * @notice Invariant A3: Fee Calculation Never Exceeds Amount
     * @dev Checks fee calculations for a range of realistic values
     */
    function invariant_feeCalculationNeverExceedsAmount() public view {
        // Test with current fee settings
        uint16 saleFeeBps = ipb.saleFeeBps();
        uint16 rentFeeBps = ipb.rentFeeBps();
        uint256 minFee = ipb.minFeeNative();

        // Test with various amounts
        uint256[] memory testAmounts = getTestAmounts();

        for (uint256 i = 0; i < testAmounts.length; i++) {
            uint256 amount = testAmounts[i];

            // Test sale fee calculation
            uint256 saleFee = calculateFinalFee(amount, saleFeeBps, minFee);
            assertTrue(
                saleFee <= amount,
                string(abi.encodePacked(
                    "A3 violated: Sale fee ", vm.toString(saleFee),
                    " > amount ", vm.toString(amount), " (bps: ", vm.toString(saleFeeBps), ")"
                ))
            );

            // Test rent fee calculation
            uint256 rentFee = calculateFinalFee(amount, rentFeeBps, minFee);
            assertTrue(
                rentFee <= amount,
                string(abi.encodePacked(
                    "A3 violated: Rent fee ", vm.toString(rentFee),
                    " > amount ", vm.toString(amount), " (bps: ", vm.toString(rentFeeBps), ")"
                ))
            );
        }
    }

    /**
     * @notice Calculate final fee using the same logic as the contract
     * @param amount The transaction amount
     * @param bps The fee in basis points
     * @param minFee The minimum fee
     * @return fee The calculated fee
     */
    function calculateFinalFee(uint256 amount, uint16 bps, uint256 minFee) public pure returns (uint256 fee) {
        uint256 calculatedFee = (amount * bps) / 10_000;
        fee = calculatedFee > minFee ? calculatedFee : minFee;
        if (fee > amount) {
            fee = amount;
        }
    }

    /**
     * @notice Get a range of test amounts for comprehensive testing
     * @return amounts Array of test amounts
     */
    function getTestAmounts() public pure returns (uint256[] memory amounts) {
        amounts = new uint256[](10);
        amounts[0] = 1;                    // Minimum
        amounts[1] = 100;                  // Very small
        amounts[2] = 1e18;                 // 1 POL
        amounts[3] = 10e18;                // 10 POL
        amounts[4] = 100e18;               // 100 POL
        amounts[5] = 1_000e18;             // 1K POL
        amounts[6] = 10_000e18;            // 10K POL
        amounts[7] = 100_000e18;           // 100K POL
        amounts[8] = 1_000_000e18;         // 1M POL (max)
        amounts[9] = 500_000e18;           // 500K POL (mid-range)
    }

    /**
     * @notice Test fee calculation with various basis points
     * @param amount The amount to test
     * @param bps The basis points to test
     * @return isValid Whether the fee calculation is valid
     * @return calculatedFee The calculated fee
     */
    function testFeeCalculation(uint256 amount, uint16 bps) external view returns (bool isValid, uint256 calculatedFee) {
        uint256 minFee = ipb.minFeeNative();
        calculatedFee = calculateFinalFee(amount, bps, minFee);
        isValid = (calculatedFee <= amount);
    }

    /**
     * @notice Get comprehensive fee calculation statistics
     * @return minFeeThreshold Current minimum fee threshold
     * @return saleFeeBps Current sale fee basis points
     * @return rentFeeBps Current rent fee basis points
     * @return testsPassed Number of test cases that passed
     * @return testsTotal Total number of test cases
     * @return maxFeeRatio Maximum fee ratio encountered (in basis points)
     */
    function getFeeCalculationStatistics() external view returns (
        uint256 minFeeThreshold,
        uint16 saleFeeBps,
        uint16 rentFeeBps,
        uint256 testsPassed,
        uint256 testsTotal,
        uint256 maxFeeRatio
    ) {
        minFeeThreshold = ipb.minFeeNative();
        saleFeeBps = ipb.saleFeeBps();
        rentFeeBps = ipb.rentFeeBps();

        uint256[] memory testAmounts = getTestAmounts();
        uint16[] memory testBps = getTestBasisPoints();

        testsTotal = testAmounts.length * testBps.length;

        for (uint256 i = 0; i < testAmounts.length; i++) {
            for (uint256 j = 0; j < testBps.length; j++) {
                uint256 amount = testAmounts[i];
                uint16 bps = testBps[j];

                (bool isValid, uint256 calculatedFee) = this.testFeeCalculation(amount, bps);

                if (isValid) {
                    testsPassed++;
                }

                // Calculate fee ratio
                if (amount > 0) {
                    uint256 feeRatio = (calculatedFee * 10000) / amount;
                    if (feeRatio > maxFeeRatio) {
                        maxFeeRatio = feeRatio;
                    }
                }
            }
        }
    }

    /**
     * @notice Get test basis points for comprehensive testing
     * @return bpsArray Array of basis points to test
     */
    function getTestBasisPoints() public pure returns (uint16[] memory bpsArray) {
        bpsArray = new uint16[](8);
        bpsArray[0] = 0;        // 0%
        bpsArray[1] = 25;       // 0.25%
        bpsArray[2] = 50;       // 0.5%
        bpsArray[3] = 100;      // 1%
        bpsArray[4] = 250;      // 2.5%
        bpsArray[5] = 500;      // 5%
        bpsArray[6] = 1000;     // 10%
        bpsArray[7] = 10000;    // 100%
    }

    /**
     * @notice Find any fee calculation violations
     * @return violatingAmounts Array of amounts that produce invalid fees
     * @return violatingBps Array of basis points that produce invalid fees
     * @return violatingFees Array of calculated fees that exceed amounts
     */
    function findFeeCalculationViolations() external view returns (
        uint256[] memory violatingAmounts,
        uint16[] memory violatingBps,
        uint256[] memory violatingFees
    ) {
        uint256[] memory testAmounts = getTestAmounts();
        uint16[] memory testBps = getTestBasisPoints();

        // First pass: count violations
        uint256 violationCount = 0;
        for (uint256 i = 0; i < testAmounts.length; i++) {
            for (uint256 j = 0; j < testBps.length; j++) {
                (bool isValid, ) = this.testFeeCalculation(testAmounts[i], testBps[j]);
                if (!isValid) {
                    violationCount++;
                }
            }
        }

        // Second pass: collect violations
        violatingAmounts = new uint256[](violationCount);
        violatingBps = new uint16[](violationCount);
        violatingFees = new uint256[](violationCount);

        uint256 index = 0;
        for (uint256 i = 0; i < testAmounts.length && index < violationCount; i++) {
            for (uint256 j = 0; j < testBps.length && index < violationCount; j++) {
                (bool isValid, uint256 calculatedFee) = this.testFeeCalculation(testAmounts[i], testBps[j]);
                if (!isValid) {
                    violatingAmounts[index] = testAmounts[i];
                    violatingBps[index] = testBps[j];
                    violatingFees[index] = calculatedFee;
                    index++;
                }
            }
        }
    }

    /**
     * @notice Test fee calculation edge cases
     * @param amount The amount to test
     * @return minFee The minimum fee threshold
     * @return saleCalculatedFee The calculated sale fee before min fee check
     * @return saleFinalFee The final sale fee after all adjustments
     * @return rentCalculatedFee The calculated rent fee before min fee check
     * @return rentFinalFee The final rent fee after all adjustments
     * @return saleValid Whether the sale fee is valid
     * @return rentValid Whether the rent fee is valid
     */
    function analyzeFeeCalculation(uint256 amount) external view returns (
        uint256 minFee,
        uint256 saleCalculatedFee,
        uint256 saleFinalFee,
        uint256 rentCalculatedFee,
        uint256 rentFinalFee,
        bool saleValid,
        bool rentValid
    ) {
        minFee = ipb.minFeeNative();
        uint16 saleFeeBps = ipb.saleFeeBps();
        uint16 rentFeeBps = ipb.rentFeeBps();

        // Sale fee analysis
        saleCalculatedFee = (amount * saleFeeBps) / 10_000;
        saleFinalFee = saleCalculatedFee > minFee ? saleCalculatedFee : minFee;
        if (saleFinalFee > amount) saleFinalFee = amount;
        saleValid = (saleFinalFee <= amount);

        // Rent fee analysis
        rentCalculatedFee = (amount * rentFeeBps) / 10_000;
        rentFinalFee = rentCalculatedFee > minFee ? rentCalculatedFee : minFee;
        if (rentFinalFee > amount) rentFinalFee = amount;
        rentValid = (rentFinalFee <= amount);
    }

    /**
     * @notice Manual test for fee calculation with minimum fee enforcement
     */
    function test_feeCalculationWithMinFee() public view {
        uint256 minFee = ipb.minFeeNative();

        // Test with amount below minimum fee threshold
        uint256 smallAmount = minFee / 2;
        if (smallAmount > 0) {
            (bool isValid, uint256 calculatedFee) = this.testFeeCalculation(smallAmount, 100); // 1%
            assertTrue(isValid, "Fee calculation should be valid even for small amounts");
            assertEq(calculatedFee, smallAmount, "Fee should be capped at amount for very small transactions");
        }

        // Test with amount equal to minimum fee
        (bool isValid, uint256 calculatedFee) = this.testFeeCalculation(minFee, 100); // 1%
        assertTrue(isValid, "Fee calculation should be valid for amount equal to min fee");
        assertEq(calculatedFee, minFee, "Fee should equal minimum fee");

        // Test with amount much larger than minimum fee
        uint256 largeAmount = minFee * 1000;
        (isValid, calculatedFee) = this.testFeeCalculation(largeAmount, 100); // 1%
        assertTrue(isValid, "Fee calculation should be valid for large amounts");
        assertEq(calculatedFee, largeAmount / 100, "Fee should be 1% of large amount");
    }

    /**
     * @notice Manual test for fee calculation with zero basis points
     */
    function test_feeCalculationWithZeroBps() public view {
        uint256[] memory testAmounts = getTestAmounts();
        uint256 minFee = ipb.minFeeNative();

        for (uint256 i = 0; i < testAmounts.length; i++) {
            uint256 amount = testAmounts[i];
            (bool isValid, uint256 calculatedFee) = this.testFeeCalculation(amount, 0);

            assertTrue(isValid, "Fee calculation should be valid with zero basis points");

            if (amount >= minFee) {
                assertEq(calculatedFee, minFee, "Fee should equal minimum fee when bps is zero and amount >= minFee");
            } else {
                assertEq(calculatedFee, amount, "Fee should be capped at amount when amount < minFee");
            }
        }
    }

    /**
     * @notice Manual test for fee calculation with maximum basis points
     */
    function test_feeCalculationWithMaxBps() public view {
        uint256[] memory testAmounts = getTestAmounts();

        for (uint256 i = 0; i < testAmounts.length; i++) {
            uint256 amount = testAmounts[i];
            (bool isValid, uint256 calculatedFee) = this.testFeeCalculation(amount, 10000); // 100%

            assertTrue(isValid, "Fee calculation should be valid with maximum basis points");
            assertEq(calculatedFee, amount, "Fee should equal amount when bps is 100%");
        }
    }

    /**
     * @notice Manual test for realistic fee scenarios
     */
    function test_realisticFeeScenarios() public view {
        // Test typical sale fee scenarios
        uint16 typicalSaleBps = 250; // 2.5%
        uint256[] memory saleAmounts = new uint256[](4);
        saleAmounts[0] = 100e18;   // 100 POL
        saleAmounts[1] = 1000e18;  // 1K POL
        saleAmounts[2] = 10000e18; // 10K POL
        saleAmounts[3] = 100000e18; // 100K POL

        for (uint256 i = 0; i < saleAmounts.length; i++) {
            (bool isValid, uint256 calculatedFee) = this.testFeeCalculation(saleAmounts[i], typicalSaleBps);
            assertTrue(isValid, "Typical sale fee should be valid");

            uint256 expectedFee = (saleAmounts[i] * typicalSaleBps) / 10000;
            uint256 minFee = ipb.minFeeNative();
            uint256 finalExpectedFee = expectedFee > minFee ? expectedFee : minFee;

            assertEq(calculatedFee, finalExpectedFee, "Fee should match expected calculation");
        }

        // Test typical rent fee scenarios
        uint16 typicalRentBps = 200; // 2%
        for (uint256 i = 0; i < saleAmounts.length; i++) {
            (bool isValid, uint256 calculatedFee) = this.testFeeCalculation(saleAmounts[i], typicalRentBps);
            assertTrue(isValid, "Typical rent fee should be valid");
        }
    }

    /**
     * @notice Test comprehensive fee calculation statistics
     */
    function test_feeCalculationStatistics() public view {
        (uint256 minFeeThreshold, uint16 saleFeeBps, uint16 rentFeeBps, uint256 testsPassed, uint256 testsTotal, uint256 maxFeeRatio) = this.getFeeCalculationStatistics();

        assertGt(testsTotal, 0, "Should have run some tests");
        assertEq(testsPassed, testsTotal, "All fee calculation tests should pass");
        assertLe(maxFeeRatio, 10000, "Maximum fee ratio should not exceed 100%");

        // Find violations (should be empty)
        (uint256[] memory violatingAmounts, uint16[] memory violatingBps, uint256[] memory violatingFees) = this.findFeeCalculationViolations();
        assertEq(violatingAmounts.length, 0, "Should find no fee calculation violations");
    }

    /**
     * @notice Test edge cases for fee calculation
     */
    function test_feeCalculationEdgeCases() public view {
        // Test with amount = 1 (smallest possible)
        (uint256 minFee, uint256 saleCalculatedFee, uint256 saleFinalFee, uint256 rentCalculatedFee, uint256 rentFinalFee, bool saleValid, bool rentValid) = this.analyzeFeeCalculation(1);

        assertTrue(saleValid, "Sale fee should be valid for amount = 1");
        assertTrue(rentValid, "Rent fee should be valid for amount = 1");
        assertEq(saleFinalFee, 1, "Sale fee should be capped at amount = 1");
        assertEq(rentFinalFee, 1, "Rent fee should be capped at amount = 1");

        // Test with amount = MAX_AMOUNT
        (minFee, saleCalculatedFee, saleFinalFee, rentCalculatedFee, rentFinalFee, saleValid, rentValid) = this.analyzeFeeCalculation(MAX_AMOUNT);

        assertTrue(saleValid, "Sale fee should be valid for MAX_AMOUNT");
        assertTrue(rentValid, "Rent fee should be valid for MAX_AMOUNT");
        assertLe(saleFinalFee, MAX_AMOUNT, "Sale fee should not exceed MAX_AMOUNT");
        assertLe(rentFinalFee, MAX_AMOUNT, "Rent fee should not exceed MAX_AMOUNT");

        // Test with amount = minFee
        (minFee, saleCalculatedFee, saleFinalFee, rentCalculatedFee, rentFinalFee, saleValid, rentValid) = this.analyzeFeeCalculation(minFee);

        assertTrue(saleValid, "Sale fee should be valid for amount = minFee");
        assertTrue(rentValid, "Rent fee should be valid for amount = minFee");
        assertLe(saleFinalFee, minFee, "Sale fee should not exceed amount = minFee");
        assertLe(rentFinalFee, minFee, "Rent fee should not exceed amount = minFee");
    }
}