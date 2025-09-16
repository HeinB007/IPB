// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title N1_SupplyBalanceConsistency - Invariant N1: Supply/Balances Consistency
 * @notice Ensures that the sum of all balances equals the number of active tokens
 * @dev Validates: Sum_over_all_owners(balanceOf(owner)) == number_of_active_tokens
 *      This ensures perfect consistency between individual balances and total supply
 */
contract N1_SupplyBalanceConsistency is Test {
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
     * @notice Invariant N1: Supply/Balances Consistency
     * @dev Checks that sum of all balances equals active token count
     */
    function invariant_supplyBalanceConsistency() public view {
        uint256 totalActiveTokens = getTotalActiveTokens();
        uint256 sumOfBalances = getSumOfAllBalances();

        assertEq(
            sumOfBalances, totalActiveTokens,
            string(abi.encodePacked(
                "N1 violated: Sum of balances ", vm.toString(sumOfBalances),
                " != active token count ", vm.toString(totalActiveTokens)
            ))
        );
    }

    /**
     * @notice Get the total number of active tokens
     * @return activeCount Number of tokens with non-zero owners
     */
    function getTotalActiveTokens() public view returns (uint256 activeCount) {
        uint256[] memory activeTokenIds = handler.getActiveTokenIds();

        for (uint256 i = 0; i < activeTokenIds.length; i++) {
            uint256 tokenId = activeTokenIds[i];
            try ipb.ownerOf(tokenId) returns (address owner) {
                if (owner != address(0)) {
                    activeCount++;
                }
            } catch {
                // Token doesn't exist or is burned
                continue;
            }
        }
    }

    /**
     * @notice Get the sum of all user balances
     * @return totalBalance Sum of balanceOf for all known users
     */
    function getSumOfAllBalances() public view returns (uint256 totalBalance) {
        address[] memory allUsers = handler.getAllUsers();

        for (uint256 i = 0; i < allUsers.length; i++) {
            address user = allUsers[i];
            uint256 balance = ipb.balanceOf(user);
            totalBalance += balance;
        }
    }

    /**
     * @notice Get all token owners and their balances
     * @return owners Array of unique token owners
     * @return balances Array of corresponding balances
     * @return totalBalance Sum of all balances
     */
    function getAllOwnersAndBalances() external view returns (
        address[] memory owners,
        uint256[] memory balances,
        uint256 totalBalance
    ) {
        address[] memory allUsers = handler.getAllUsers();

        // First pass: count users with non-zero balances
        uint256 ownerCount = 0;
        for (uint256 i = 0; i < allUsers.length; i++) {
            if (ipb.balanceOf(allUsers[i]) > 0) {
                ownerCount++;
            }
        }

        // Second pass: collect owners and balances
        owners = new address[](ownerCount);
        balances = new uint256[](ownerCount);

        uint256 index = 0;
        for (uint256 i = 0; i < allUsers.length && index < ownerCount; i++) {
            address user = allUsers[i];
            uint256 balance = ipb.balanceOf(user);
            if (balance > 0) {
                owners[index] = user;
                balances[index] = balance;
                totalBalance += balance;
                index++;
            }
        }
    }

    /**
     * @notice Get detailed supply/balance statistics
     * @return activeTokenCount Number of active tokens
     * @return sumOfBalances Sum of all user balances
     * @return uniqueOwnerCount Number of unique token owners
     * @return totalUsersTracked Total users tracked by handler
     * @return isConsistent Whether supply and balances are consistent
     * @return discrepancy Absolute difference between active tokens and sum of balances
     */
    function getSupplyBalanceStatistics() external view returns (
        uint256 activeTokenCount,
        uint256 sumOfBalances,
        uint256 uniqueOwnerCount,
        uint256 totalUsersTracked,
        bool isConsistent,
        uint256 discrepancy
    ) {
        activeTokenCount = getTotalActiveTokens();
        sumOfBalances = getSumOfAllBalances();

        (address[] memory owners, , ) = this.getAllOwnersAndBalances();
        uniqueOwnerCount = owners.length;

        address[] memory allUsers = handler.getAllUsers();
        totalUsersTracked = allUsers.length;

        isConsistent = (activeTokenCount == sumOfBalances);
        discrepancy = activeTokenCount > sumOfBalances
            ? activeTokenCount - sumOfBalances
            : sumOfBalances - activeTokenCount;
    }

    /**
     * @notice Get breakdown of token ownership
     * @return tokenIds Array of active token IDs
     * @return tokenOwners Array of corresponding owners
     */
    function getTokenOwnershipBreakdown() external view returns (
        uint256[] memory tokenIds,
        address[] memory tokenOwners
    ) {
        uint256[] memory activeTokenIds = handler.getActiveTokenIds();

        // Count tokens with valid owners
        uint256 validCount = 0;
        for (uint256 i = 0; i < activeTokenIds.length; i++) {
            try ipb.ownerOf(activeTokenIds[i]) returns (address owner) {
                if (owner != address(0)) {
                    validCount++;
                }
            } catch {
                continue;
            }
        }

        // Collect valid token ownership data
        tokenIds = new uint256[](validCount);
        tokenOwners = new address[](validCount);

        uint256 index = 0;
        for (uint256 i = 0; i < activeTokenIds.length && index < validCount; i++) {
            uint256 tokenId = activeTokenIds[i];
            try ipb.ownerOf(tokenId) returns (address owner) {
                if (owner != address(0)) {
                    tokenIds[index] = tokenId;
                    tokenOwners[index] = owner;
                    index++;
                }
            } catch {
                continue;
            }
        }
    }

    /**
     * @notice Check if supply and balance are consistent
     * @return consistent Whether the invariant holds
     */
    function isSupplyBalanceConsistent() external view returns (bool consistent) {
        uint256 totalActiveTokens = getTotalActiveTokens();
        uint256 sumOfBalances = getSumOfAllBalances();
        return (totalActiveTokens == sumOfBalances);
    }

    /**
     * @notice Find any discrepancies in supply/balance accounting
     * @return hasDiscrepancy Whether there are discrepancies
     * @return expectedBalance Expected sum of balances based on active tokens
     * @return actualBalance Actual sum of balances
     * @return missingTokens Number of tokens not accounted for in balances
     * @return excessBalance Balance not accounted for by active tokens
     */
    function findSupplyBalanceDiscrepancies() external view returns (
        bool hasDiscrepancy,
        uint256 expectedBalance,
        uint256 actualBalance,
        uint256 missingTokens,
        uint256 excessBalance
    ) {
        expectedBalance = getTotalActiveTokens();
        actualBalance = getSumOfAllBalances();

        hasDiscrepancy = (expectedBalance != actualBalance);

        if (expectedBalance > actualBalance) {
            missingTokens = expectedBalance - actualBalance;
            excessBalance = 0;
        } else {
            missingTokens = 0;
            excessBalance = actualBalance - expectedBalance;
        }
    }

    /**
     * @notice Manual test for supply/balance consistency after minting
     */
    function test_supplyBalanceConsistencyAfterMinting() public {
        // Initially should be consistent
        assertTrue(this.isSupplyBalanceConsistent(), "Should be consistent initially");

        uint256 initialActive = getTotalActiveTokens();
        uint256 initialBalances = getSumOfAllBalances();

        assertEq(initialActive, 1, "Should have 1 active token initially (genesis)");
        assertEq(initialBalances, 1, "Sum of balances should be 1 initially");

        // Subdivide to create new tokens (minting)
        uint256 fee = ipb.subdivideFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1));

        // Should still be consistent after subdivision
        assertTrue(this.isSupplyBalanceConsistent(), "Should be consistent after subdivision");

        uint256 activeAfterSubdivision = getTotalActiveTokens();
        uint256 balancesAfterSubdivision = getSumOfAllBalances();

        assertEq(activeAfterSubdivision, 4, "Should have 4 active tokens after subdivision");
        assertEq(balancesAfterSubdivision, 4, "Sum of balances should be 4 after subdivision");

        // Get detailed statistics
        (uint256 activeTokenCount, uint256 sumOfBalances, uint256 uniqueOwnerCount, , bool isConsistent, uint256 discrepancy) = this.getSupplyBalanceStatistics();

        assertEq(activeTokenCount, 4, "Statistics should show 4 active tokens");
        assertEq(sumOfBalances, 4, "Statistics should show sum of 4 balances");
        assertEq(uniqueOwnerCount, 1, "Should have 1 unique owner (alice owns all)");
        assertTrue(isConsistent, "Statistics should show consistency");
        assertEq(discrepancy, 0, "Should have no discrepancy");
    }

    /**
     * @notice Manual test for supply/balance consistency after transfers
     */
    function test_supplyBalanceConsistencyAfterTransfers() public {
        // First subdivide to create multiple tokens
        uint256 fee = ipb.subdivideFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1));

        // Transfer tokens via sales to change ownership distribution
        uint120 price = 100e18;

        // List a token
        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(3, abi.encode(2, price, 30 days, block.timestamp + 1 hours));

        // Buy the token
        vm.prank(handler.bob());
        vm.deal(handler.bob(), price);
        ipb.exec{value: price}(5, abi.encode(2, price, block.timestamp + 1 hours));

        // Should still be consistent after transfer
        assertTrue(this.isSupplyBalanceConsistent(), "Should be consistent after transfer");

        // Check ownership distribution
        (address[] memory owners, uint256[] memory balances, uint256 totalBalance) = this.getAllOwnersAndBalances();

        assertEq(owners.length, 2, "Should have 2 owners after transfer");
        assertEq(totalBalance, 4, "Total balance should still be 4");

        // Verify individual balances
        uint256 aliceBalance = ipb.balanceOf(alice);
        uint256 bobBalance = ipb.balanceOf(handler.bob());

        assertEq(aliceBalance, 3, "Alice should have 3 tokens");
        assertEq(bobBalance, 1, "Bob should have 1 token");
        assertEq(aliceBalance + bobBalance, totalBalance, "Individual balances should sum to total");

        // Get token ownership breakdown
        (uint256[] memory tokenIds, address[] memory tokenOwners) = this.getTokenOwnershipBreakdown();

        assertEq(tokenIds.length, 4, "Should have 4 active tokens");
        assertEq(tokenOwners.length, 4, "Should have 4 token owners entries");

        // Count ownership
        uint256 aliceTokenCount = 0;
        uint256 bobTokenCount = 0;
        for (uint256 i = 0; i < tokenOwners.length; i++) {
            if (tokenOwners[i] == alice) aliceTokenCount++;
            if (tokenOwners[i] == handler.bob()) bobTokenCount++;
        }

        assertEq(aliceTokenCount, 3, "Alice should own 3 tokens in breakdown");
        assertEq(bobTokenCount, 1, "Bob should own 1 token in breakdown");
    }

    /**
     * @notice Manual test for supply/balance consistency after merging
     */
    function test_supplyBalanceConsistencyAfterMerging() public {
        // First subdivide to create multiple tokens
        uint256 fee = ipb.subdivideFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1));

        assertTrue(this.isSupplyBalanceConsistent(), "Should be consistent after subdivision");

        // Merge tokens back (burning 4, creating 1)
        uint256 mergeFee = ipb.mergeFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, mergeFee);
        ipb.exec{value: mergeFee}(21, abi.encode(2, 3, 4, 5));

        // Should still be consistent after merge
        assertTrue(this.isSupplyBalanceConsistent(), "Should be consistent after merge");

        uint256 activeAfterMerge = getTotalActiveTokens();
        uint256 balancesAfterMerge = getSumOfAllBalances();

        assertEq(activeAfterMerge, 1, "Should have 1 active token after merge");
        assertEq(balancesAfterMerge, 1, "Sum of balances should be 1 after merge");

        // Check that alice still owns the merged token
        uint256 aliceBalance = ipb.balanceOf(alice);
        assertEq(aliceBalance, 1, "Alice should have 1 token after merge");

        // Verify no discrepancies
        (bool hasDiscrepancy, uint256 expectedBalance, uint256 actualBalance, uint256 missingTokens, uint256 excessBalance) = this.findSupplyBalanceDiscrepancies();

        assertFalse(hasDiscrepancy, "Should have no discrepancies after merge");
        assertEq(expectedBalance, 1, "Expected balance should be 1");
        assertEq(actualBalance, 1, "Actual balance should be 1");
        assertEq(missingTokens, 0, "Should have no missing tokens");
        assertEq(excessBalance, 0, "Should have no excess balance");
    }

    /**
     * @notice Test edge cases for supply/balance consistency
     */
    function test_supplyBalanceConsistencyEdgeCases() public {
        // Test with multiple subdivisions
        uint256 fee = ipb.subdivideFeeNative();

        // First subdivision
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1));

        assertTrue(this.isSupplyBalanceConsistent(), "Should be consistent after first subdivision");

        // Second subdivision on one of the children
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(2));

        assertTrue(this.isSupplyBalanceConsistent(), "Should be consistent after second subdivision");

        // Final state should have 6 active tokens (3 from first subdivision + 4 from second - 1 burned)
        uint256 finalActive = getTotalActiveTokens();
        uint256 finalBalances = getSumOfAllBalances();

        assertEq(finalActive, 6, "Should have 6 active tokens after two subdivisions");
        assertEq(finalBalances, 6, "Sum of balances should be 6 after two subdivisions");

        // All should be owned by alice
        uint256 aliceBalance = ipb.balanceOf(alice);
        assertEq(aliceBalance, 6, "Alice should own all 6 tokens");

        // Verify statistics
        (uint256 activeTokenCount, uint256 sumOfBalances, uint256 uniqueOwnerCount, , bool isConsistent, uint256 discrepancy) = this.getSupplyBalanceStatistics();

        assertEq(activeTokenCount, 6, "Statistics should show 6 active tokens");
        assertEq(sumOfBalances, 6, "Statistics should show sum of 6 balances");
        assertEq(uniqueOwnerCount, 1, "Should have 1 unique owner");
        assertTrue(isConsistent, "Should be consistent");
        assertEq(discrepancy, 0, "Should have no discrepancy");
    }

    /**
     * @notice Test consistency across complex operations
     */
    function test_supplyBalanceConsistencyComplex() public {
        // Create a complex scenario with multiple operations
        uint256 fee = ipb.subdivideFeeNative();

        // Subdivide genesis
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1));

        // Transfer one token via sale
        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(3, abi.encode(2, 100e18, 30 days, block.timestamp + 1 hours));

        vm.prank(handler.bob());
        vm.deal(handler.bob(), 100e18);
        ipb.exec{value: 100e18}(5, abi.encode(2, 100e18, block.timestamp + 1 hours));

        // Subdivide a token owned by bob
        vm.prank(handler.bob());
        vm.deal(handler.bob(), fee);
        ipb.exec{value: fee}(1, abi.encode(2));

        // Should maintain consistency throughout
        assertTrue(this.isSupplyBalanceConsistent(), "Should be consistent after complex operations");

        // Verify final state
        uint256 aliceBalance = ipb.balanceOf(alice);
        uint256 bobBalance = ipb.balanceOf(handler.bob());
        uint256 totalActive = getTotalActiveTokens();

        assertEq(aliceBalance + bobBalance, totalActive, "Sum of individual balances should equal active tokens");
        assertEq(aliceBalance, 3, "Alice should have 3 tokens");
        assertEq(bobBalance, 4, "Bob should have 4 tokens (subdivided the one he bought)");
        assertEq(totalActive, 7, "Should have 7 total active tokens");
    }
}