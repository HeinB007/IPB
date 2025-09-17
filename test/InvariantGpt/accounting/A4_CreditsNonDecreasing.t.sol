// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title A4_CreditsNonDecreasing - Invariant A4: Credits Non-Decreasing Except by Withdrawals
 * @notice Ensures credits only change through known mechanisms
 * @dev Validates: For each address a: credits[a] can only increase due to specific state changes
 *      (sale accept, buy listed, offer cancel, rent accept/cancel, fee migrations) and can only
 *      decrease via withdraw. This detects any silent mint/burn of credits not paired to a known mechanism.
 */
contract A4_CreditsNonDecreasing is Test {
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
     * @notice Invariant A4: Credits Non-Decreasing Except by Withdrawals
     * @dev Checks that credits only change through known mechanisms
     */
    function invariant_creditsNonDecreasing() public view {
        uint256 userCount = handler.getAllUsersCount();

        // Check all tracked users
        for (uint256 i = 0; i < userCount; i++) {
            address user = handler.getAllUsers(i);

            uint256 actualCredits = ipb.credits(user);
            uint256 shadowCredits = handler.getShadowCredits(user);

            // Shadow credits should match actual credits
            assertEq(
                actualCredits, shadowCredits,
                string(abi.encodePacked(
                    "A4 violated: User ", vm.toString(user),
                    " actual credits ", vm.toString(actualCredits),
                    " != shadow credits ", vm.toString(shadowCredits)
                ))
            );
        }
    }

    /**
     * @notice Get credits validation details
     * @return usersChecked Number of users checked
     * @return totalActualCredits Sum of all actual credits
     * @return totalShadowCredits Sum of all shadow credits
     * @return discrepancies Number of users with credit discrepancies
     */
    function getCreditsValidationDetails() external view returns (
        uint256 usersChecked,
        uint256 totalActualCredits,
        uint256 totalShadowCredits,
        uint256 discrepancies
    ) {
        uint256 userCount = handler.getAllUsersCount();

        for (uint256 i = 0; i < userCount; i++) {
            address user = handler.getAllUsers(i);
            usersChecked++;

            uint256 actualCredits = ipb.credits(user);
            uint256 shadowCredits = handler.getShadowCredits(user);

            totalActualCredits += actualCredits;
            totalShadowCredits += shadowCredits;

            if (actualCredits != shadowCredits) {
                discrepancies++;
            }
        }
    }

    /**
     * @notice Get per-user credit analysis
     * @return users Array of user addresses
     * @return actualCredits Array of actual credit balances
     * @return shadowCredits Array of shadow credit balances
     * @return differences Array of differences (actual - shadow)
     */
    function getPerUserCreditAnalysis() external view returns (
        address[] memory users,
        uint256[] memory actualCredits,
        uint256[] memory shadowCredits,
        int256[] memory differences
    ) {
        uint256 userCount = handler.getAllUsersCount();

        users = new address[](userCount);
        actualCredits = new uint256[](userCount);
        shadowCredits = new uint256[](userCount);
        differences = new int256[](userCount);

        for (uint256 i = 0; i < userCount; i++) {
            address user = handler.getAllUsers(i);
            users[i] = user;

            uint256 actual = ipb.credits(user);
            uint256 shadow = handler.getShadowCredits(user);

            actualCredits[i] = actual;
            shadowCredits[i] = shadow;
            differences[i] = int256(actual) - int256(shadow);
        }
    }

    /**
     * @notice Get users with non-zero credits
     * @return activeUsers Array of users with actual credits > 0
     * @return activeCreditAmounts Array of their credit amounts
     * @return activeShadowAmounts Array of their shadow credit amounts
     */
    function getActiveCreditsHolders() external view returns (
        address[] memory activeUsers,
        uint256[] memory activeCreditAmounts,
        uint256[] memory activeShadowAmounts
    ) {
        uint256 userCount = handler.getAllUsersCount();

        // First pass: count active users
        uint256 activeCount = 0;
        for (uint256 i = 0; i < userCount; i++) {
            address user = handler.getAllUsers(i);
            if (ipb.credits(user) > 0) {
                activeCount++;
            }
        }

        // Second pass: collect active users
        activeUsers = new address[](activeCount);
        activeCreditAmounts = new uint256[](activeCount);
        activeShadowAmounts = new uint256[](activeCount);

        uint256 index = 0;
        for (uint256 i = 0; i < userCount; i++) {
            address user = handler.getAllUsers(i);
            uint256 credits = ipb.credits(user);

            if (credits > 0) {
                activeUsers[index] = user;
                activeCreditAmounts[index] = credits;
                activeShadowAmounts[index] = handler.getShadowCredits(user);
                index++;
            }
        }
    }

    /**
     * @notice Check if credits are properly tracked
     * @return isValid Whether all credits match shadow tracking
     * @return totalDiscrepancy Total absolute discrepancy across all users
     * @return maxDiscrepancy Maximum discrepancy for a single user
     * @return discrepancyCount Number of users with discrepancies
     */
    function checkCreditsTracking() external view returns (
        bool isValid,
        uint256 totalDiscrepancy,
        uint256 maxDiscrepancy,
        uint256 discrepancyCount
    ) {
        uint256 userCount = handler.getAllUsersCount();
        isValid = true;

        for (uint256 i = 0; i < userCount; i++) {
            address user = handler.getAllUsers(i);

            uint256 actual = ipb.credits(user);
            uint256 shadow = handler.getShadowCredits(user);

            if (actual != shadow) {
                isValid = false;
                discrepancyCount++;

                uint256 discrepancy = actual > shadow ? actual - shadow : shadow - actual;
                totalDiscrepancy += discrepancy;

                if (discrepancy > maxDiscrepancy) {
                    maxDiscrepancy = discrepancy;
                }
            }
        }
    }

    /**
     * @notice Get credit system health metrics
     * @return totalCreditsInSystem Total credits across all users
     * @return averageCreditsPerUser Average credits per tracked user
     * @return usersWithCredits Number of users with non-zero credits
     * @return largestCreditHolder Address with most credits
     * @return largestCreditAmount Largest credit amount held
     */
    function getCreditSystemMetrics() external view returns (
        uint256 totalCreditsInSystem,
        uint256 averageCreditsPerUser,
        uint256 usersWithCredits,
        address largestCreditHolder,
        uint256 largestCreditAmount
    ) {
        uint256 userCount = handler.getAllUsersCount();

        for (uint256 i = 0; i < userCount; i++) {
            address user = handler.getAllUsers(i);
            uint256 credits = ipb.credits(user);

            totalCreditsInSystem += credits;

            if (credits > 0) {
                usersWithCredits++;
            }

            if (credits > largestCreditAmount) {
                largestCreditAmount = credits;
                largestCreditHolder = user;
            }
        }

        if (userCount > 0) {
            averageCreditsPerUser = totalCreditsInSystem / userCount;
        }
    }
}