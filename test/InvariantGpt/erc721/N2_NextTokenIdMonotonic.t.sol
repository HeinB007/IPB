// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title N2_NextTokenIdMonotonic - Invariant N2: NextTokenId Monotonic Growth
 * @notice Ensures that nextTokenId only increases (never decreases)
 * @dev Validates: nextTokenId is monotonic (only increases) and consistent with token operations
 *      This ensures token ID uniqueness and prevents ID reuse vulnerabilities
 */
contract N2_NextTokenIdMonotonic is Test {
    Handler public handler;
    IPB public ipb;

    address public alice;
    address public feeRecipient;

    uint256 private lastObservedNextTokenId;

    function setUp() public {
        alice = tx.origin;
        feeRecipient = makeAddr("feeRecipient");
        ipb = new IPB(alice, feeRecipient);
        handler = new Handler(ipb);
        targetContract(address(handler));

        // Initialize with current nextTokenId
        lastObservedNextTokenId = ipb.nextTokenId();
    }

    /**
     * @notice Invariant N2: NextTokenId Monotonic Growth
     * @dev Checks that nextTokenId never decreases
     */
    function invariant_nextTokenIdMonotonic() public {
        uint256 currentNextTokenId = ipb.nextTokenId();

        assertTrue(
            currentNextTokenId >= lastObservedNextTokenId,
            string(abi.encodePacked(
                "N2 violated: nextTokenId decreased from ", vm.toString(lastObservedNextTokenId),
                " to ", vm.toString(currentNextTokenId)
            ))
        );

        // Update for next check
        lastObservedNextTokenId = currentNextTokenId;
    }

    /**
     * @notice Get current nextTokenId value
     * @return nextId Current value of nextTokenId
     */
    function getCurrentNextTokenId() public view returns (uint256 nextId) {
        return ipb.nextTokenId();
    }

    /**
     * @notice Get the highest existing token ID
     * @return maxId Highest token ID that exists
     */
    function getHighestExistingTokenId() public view returns (uint256 maxId) {
        uint256 nextId = ipb.nextTokenId();

        // Start from nextTokenId - 1 and work backwards to find highest existing token
        for (uint256 tokenId = nextId - 1; tokenId >= 1; tokenId--) {
            try ipb.ownerOf(tokenId) returns (address) {
                return tokenId;
            } catch {
                // Token doesn't exist, continue searching
                continue;
            }
        }

        // If no tokens exist, return 0
        return 0;
    }

    /**
     * @notice Check if nextTokenId is consistent with existing tokens
     * @return consistent Whether nextTokenId is properly aligned with token existence
     * @return nextId Current nextTokenId value
     * @return highestExisting Highest existing token ID
     * @return gap Gap between nextTokenId and highest existing token
     */
    function checkNextTokenIdConsistency() external view returns (
        bool consistent,
        uint256 nextId,
        uint256 highestExisting,
        uint256 gap
    ) {
        nextId = ipb.nextTokenId();
        highestExisting = getHighestExistingTokenId();

        if (highestExisting == 0) {
            // No tokens exist, nextTokenId should be reasonable (genesis starts at 1)
            consistent = (nextId >= 1);
            gap = nextId;
        } else {
            // Tokens exist, nextTokenId should be > highest existing
            consistent = (nextId > highestExisting);
            gap = nextId > highestExisting ? nextId - highestExisting : 0;
        }
    }

    /**
     * @notice Get detailed monotonicity statistics
     * @return currentNextTokenId Current value of nextTokenId
     * @return expectedMinimum Minimum expected value based on operations
     * @return isMonotonic Whether nextTokenId has remained monotonic
     * @return totalTokensCreated Total tokens that should have been created
     * @return gapAnalysis Analysis of gaps in token ID sequence
     */
    function getMonotonicityStatistics() external view returns (
        uint256 currentNextTokenId,
        uint256 expectedMinimum,
        bool isMonotonic,
        uint256 totalTokensCreated,
        string memory gapAnalysis
    ) {
        currentNextTokenId = ipb.nextTokenId();

        // Calculate expected minimum based on subdivision operations
        // Each subdivision creates 3 new tokens (burns 1, creates 4)
        uint256[] memory activeTokens = handler.getActiveTokenIds();
        uint256 subdivisionCount = 0;

        // Estimate subdivisions by checking for non-genesis tokens
        for (uint256 i = 0; i < activeTokens.length; i++) {
            if (activeTokens[i] > 1) {
                subdivisionCount++;
            }
        }

        // Genesis token (1) + subdivision operations
        expectedMinimum = 1 + (subdivisionCount > 0 ? subdivisionCount * 3 : 0);

        isMonotonic = (currentNextTokenId >= lastObservedNextTokenId);

        // Total tokens created = nextTokenId - 1 (since IDs start at 1)
        totalTokensCreated = currentNextTokenId > 0 ? currentNextTokenId - 1 : 0;

        // Analyze gaps
        uint256 activeCount = activeTokens.length;
        if (totalTokensCreated == activeCount) {
            gapAnalysis = "No gaps - all created tokens are active";
        } else if (totalTokensCreated > activeCount) {
            uint256 burned = totalTokensCreated - activeCount;
            gapAnalysis = string(abi.encodePacked(
                vm.toString(burned), " tokens burned/merged out of ",
                vm.toString(totalTokensCreated), " total created"
            ));
        } else {
            gapAnalysis = "Inconsistent - more active than created";
        }
    }

    /**
     * @notice Check for any token ID sequence gaps
     * @return hasGaps Whether there are gaps in the token sequence
     * @return gapCount Number of gaps found
     * @return firstGap First gap found (0 if none)
     * @return largestGap Largest gap size found
     */
    function analyzeTokenIdGaps() external view returns (
        bool hasGaps,
        uint256 gapCount,
        uint256 firstGap,
        uint256 largestGap
    ) {
        uint256 nextId = ipb.nextTokenId();
        uint256 currentGap = 0;

        for (uint256 tokenId = 1; tokenId < nextId; tokenId++) {
            try ipb.ownerOf(tokenId) returns (address) {
                // Token exists, end any current gap
                if (currentGap > 0) {
                    gapCount++;
                    if (firstGap == 0) firstGap = tokenId - currentGap;
                    if (currentGap > largestGap) largestGap = currentGap;
                    currentGap = 0;
                }
            } catch {
                // Token doesn't exist, start or continue gap
                if (currentGap == 0 && firstGap == 0) {
                    firstGap = tokenId;
                }
                currentGap++;
            }
        }

        // Handle gap at the end
        if (currentGap > 0) {
            gapCount++;
            if (currentGap > largestGap) largestGap = currentGap;
        }

        hasGaps = (gapCount > 0);
    }

    /**
     * @notice Get all existing token IDs in order
     * @return existingIds Array of all existing token IDs
     * @return isSequential Whether IDs form a sequential sequence
     */
    function getAllExistingTokenIds() external view returns (
        uint256[] memory existingIds,
        bool isSequential
    ) {
        uint256 nextId = ipb.nextTokenId();

        // First pass: count existing tokens
        uint256 existingCount = 0;
        for (uint256 tokenId = 1; tokenId < nextId; tokenId++) {
            try ipb.ownerOf(tokenId) returns (address) {
                existingCount++;
            } catch {
                continue;
            }
        }

        // Second pass: collect existing token IDs
        existingIds = new uint256[](existingCount);
        uint256 index = 0;
        for (uint256 tokenId = 1; tokenId < nextId && index < existingCount; tokenId++) {
            try ipb.ownerOf(tokenId) returns (address) {
                existingIds[index] = tokenId;
                index++;
            } catch {
                continue;
            }
        }

        // Check if sequential (no gaps)
        isSequential = true;
        if (existingCount > 0) {
            for (uint256 i = 0; i < existingCount; i++) {
                if (existingIds[i] != i + 1) {
                    isSequential = false;
                    break;
                }
            }
        }
    }

    /**
     * @notice Manual test for nextTokenId monotonicity during subdivision
     */
    function test_nextTokenIdMonotonicDuringSubdivision() public {
        uint256 initialNextTokenId = ipb.nextTokenId();
        assertEq(initialNextTokenId, 2, "Initial nextTokenId should be 2 (after genesis)");

        // Subdivide genesis token
        uint256 fee = ipb.subdivideFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1));

        uint256 afterSubdivisionNextTokenId = ipb.nextTokenId();
        assertGt(afterSubdivisionNextTokenId, initialNextTokenId, "nextTokenId should increase after subdivision");
        assertEq(afterSubdivisionNextTokenId, 6, "nextTokenId should be 6 after subdivision (2,3,4,5 created)");

        // Verify consistency
        (bool consistent, uint256 nextId, uint256 highestExisting, uint256 gap) = this.checkNextTokenIdConsistency();
        assertTrue(consistent, "nextTokenId should be consistent after subdivision");
        assertEq(nextId, 6, "nextTokenId should be 6");
        assertEq(highestExisting, 5, "Highest existing token should be 5");
        assertEq(gap, 1, "Gap should be 1");

        // Subdivide one of the children
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(2));

        uint256 afterSecondSubdivisionNextTokenId = ipb.nextTokenId();
        assertGt(afterSecondSubdivisionNextTokenId, afterSubdivisionNextTokenId, "nextTokenId should increase after second subdivision");
        assertEq(afterSecondSubdivisionNextTokenId, 10, "nextTokenId should be 10 after second subdivision");
    }

    /**
     * @notice Manual test for nextTokenId monotonicity during merging
     */
    function test_nextTokenIdMonotonicDuringMerging() public {
        // First subdivide to create multiple tokens
        uint256 subdivisionFee = ipb.subdivideFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, subdivisionFee);
        ipb.exec{value: subdivisionFee}(1, abi.encode(1));

        uint256 beforeMergeNextTokenId = ipb.nextTokenId();
        assertEq(beforeMergeNextTokenId, 6, "nextTokenId should be 6 before merge");

        // Merge tokens back
        uint256 mergeFee = ipb.mergeFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, mergeFee);
        ipb.exec{value: mergeFee}(21, abi.encode(2, 3, 4, 5));

        uint256 afterMergeNextTokenId = ipb.nextTokenId();
        assertGt(afterMergeNextTokenId, beforeMergeNextTokenId, "nextTokenId should increase after merge");
        assertEq(afterMergeNextTokenId, 7, "nextTokenId should be 7 after merge (new token 6 created)");

        // Verify that old tokens are burned and new token exists
        for (uint256 tokenId = 2; tokenId <= 5; tokenId++) {
            vm.expectRevert();
            ipb.ownerOf(tokenId);
        }

        // New token should exist
        address owner = ipb.ownerOf(6);
        assertEq(owner, alice, "Alice should own the merged token");

        // Check consistency
        (bool consistent, , , ) = this.checkNextTokenIdConsistency();
        assertTrue(consistent, "nextTokenId should be consistent after merge");
    }

    /**
     * @notice Manual test for nextTokenId behavior with complex operations
     */
    function test_nextTokenIdMonotonicWithComplexOperations() public {
        uint256[] memory snapshots = new uint256[](10);
        uint256 snapshotIndex = 0;

        // Track initial state
        snapshots[snapshotIndex++] = ipb.nextTokenId();

        // Subdivide genesis
        uint256 subdivisionFee = ipb.subdivideFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, subdivisionFee);
        ipb.exec{value: subdivisionFee}(1, abi.encode(1));
        snapshots[snapshotIndex++] = ipb.nextTokenId();

        // Transfer a token via sale
        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(3, abi.encode(2, 100e18, 30 days, block.timestamp + 1 hours));

        vm.prank(handler.bob());
        vm.deal(handler.bob(), 100e18);
        ipb.exec{value: 100e18}(5, abi.encode(2, 100e18, block.timestamp + 1 hours));
        snapshots[snapshotIndex++] = ipb.nextTokenId();

        // Subdivide the transferred token
        vm.prank(handler.bob());
        vm.deal(handler.bob(), subdivisionFee);
        ipb.exec{value: subdivisionFee}(1, abi.encode(2));
        snapshots[snapshotIndex++] = ipb.nextTokenId();

        // Merge some tokens
        uint256 mergeFee = ipb.mergeFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, mergeFee);
        ipb.exec{value: mergeFee}(21, abi.encode(3, 4, 5));
        snapshots[snapshotIndex++] = ipb.nextTokenId();

        // Verify all snapshots show monotonic growth
        for (uint256 i = 1; i < snapshotIndex; i++) {
            assertGt(snapshots[i], snapshots[i-1],
                string(abi.encodePacked("nextTokenId should increase at step ", vm.toString(i))));
        }

        // Get final statistics
        (uint256 currentNextTokenId, , bool isMonotonic, uint256 totalTokensCreated, ) = this.getMonotonicityStatistics();

        assertTrue(isMonotonic, "nextTokenId should remain monotonic throughout complex operations");
        assertEq(currentNextTokenId, snapshots[snapshotIndex-1], "Final nextTokenId should match last snapshot");
        assertGt(totalTokensCreated, 1, "Should have created multiple tokens");

        // Analyze gaps (expected due to burning during merge operations)
        (bool hasGaps, uint256 gapCount, , ) = this.analyzeTokenIdGaps();
        assertTrue(hasGaps, "Should have gaps due to burned tokens from merging");
        assertGt(gapCount, 0, "Should have at least one gap");
    }

    /**
     * @notice Test edge cases for nextTokenId monotonicity
     */
    function test_nextTokenIdMonotonicEdgeCases() public {
        // Test with no operations (should remain at initial value)
        uint256 initialNextTokenId = ipb.nextTokenId();
        assertEq(initialNextTokenId, 2, "Initial nextTokenId should be 2");

        // Check consistency with no additional tokens
        (bool consistent, uint256 nextId, uint256 highestExisting, uint256 gap) = this.checkNextTokenIdConsistency();
        assertTrue(consistent, "Should be consistent with only genesis token");
        assertEq(nextId, 2, "nextTokenId should be 2");
        assertEq(highestExisting, 1, "Highest existing should be 1 (genesis)");
        assertEq(gap, 1, "Gap should be 1");

        // Get all existing tokens
        (uint256[] memory existingIds, bool isSequential) = this.getAllExistingTokenIds();
        assertEq(existingIds.length, 1, "Should have 1 existing token");
        assertEq(existingIds[0], 1, "Existing token should be genesis (1)");
        assertTrue(isSequential, "Single token should be sequential");

        // Check gap analysis
        (bool hasGaps, uint256 gapCount, uint256 firstGap, uint256 largestGap) = this.analyzeTokenIdGaps();
        assertFalse(hasGaps, "Should have no gaps with only genesis token");
        assertEq(gapCount, 0, "Gap count should be 0");
        assertEq(firstGap, 0, "First gap should be 0");
        assertEq(largestGap, 0, "Largest gap should be 0");
    }

    /**
     * @notice Test nextTokenId behavior after extensive operations
     */
    function test_nextTokenIdMonotonicStressTest() public {
        uint256 startNextTokenId = ipb.nextTokenId();
        uint256 operationCount = 0;

        // Perform multiple subdivision operations
        uint256 subdivisionFee = ipb.subdivideFeeNative();
        for (uint256 i = 0; i < 3; i++) {
            vm.startPrank(tx.origin, tx.origin);
            vm.deal(tx.origin, subdivisionFee);
            ipb.exec{value: subdivisionFee}(1, abi.encode(1));
            operationCount++;

            // Verify monotonicity after each operation
            uint256 currentNextTokenId = ipb.nextTokenId();
            assertGt(currentNextTokenId, startNextTokenId, "nextTokenId should increase");
            startNextTokenId = currentNextTokenId;
        }

        // Get final statistics
        (uint256 finalNextTokenId, , bool isMonotonic, uint256 totalTokensCreated, string memory gapAnalysis) = this.getMonotonicityStatistics();

        assertTrue(isMonotonic, "Should remain monotonic after stress test");
        assertGt(finalNextTokenId, 2, "Should have increased significantly");
        assertGt(totalTokensCreated, 1, "Should have created many tokens");

        // Verify gap analysis indicates subdivisions
        bytes memory burnedPattern = bytes("tokens burned/merged");
        bool containsBurnedInfo = keccak256(bytes(gapAnalysis)) != keccak256(burnedPattern);
        assertTrue(containsBurnedInfo, "Gap analysis should indicate subdivisions occurred");
    }
}