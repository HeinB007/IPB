// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title L1_LocksClearedAtRest - Invariant L1: Locks Cleared At Rest
 * @notice Ensures that when no operations are in progress, all locks are cleared
 * @dev Validates: assetLocks[tokenId].holder == address(0) for all tokenId when system is at rest
 *      This ensures concurrency control doesn't leave permanent locks and prevents deadlocks
 */
contract L1_LocksClearedAtRest is Test {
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
     * @notice Invariant L1: Locks Cleared At Rest
     * @dev Checks that no tokens are locked when system is at rest
     */
    function invariant_locksClearedAtRest() public view {
        uint256[] memory activeTokens = handler.getActiveTokenIds();

        for (uint256 i = 0; i < activeTokens.length; i++) {
            uint256 tokenId = activeTokens[i];

            (address holder, , ) = ipb.assetLocks(tokenId);
            assertEq(holder, address(0),
                string(abi.encodePacked(
                    "L1 violated: Token ", vm.toString(tokenId), " is locked at rest"
                ))
            );
        }

        // Also check some common token IDs that might exist
        uint256 maxTokenId = ipb.nextTokenId();
        for (uint256 tokenId = 1; tokenId < maxTokenId && tokenId <= 100; tokenId++) {
            (address holder, , ) = ipb.assetLocks(tokenId);
            assertEq(holder, address(0),
                string(abi.encodePacked(
                    "L1 violated: Token ", vm.toString(tokenId), " is locked at rest (from ID range check)"
                ))
            );
        }
    }

    /**
     * @notice Check if any tokens are currently locked
     * @return hasLockedTokens Whether any tokens are locked
     * @return lockedCount Number of locked tokens found
     * @return firstLockedToken First locked token ID found (0 if none)
     */
    function checkForLockedTokens() external view returns (
        bool hasLockedTokens,
        uint256 lockedCount,
        uint256 firstLockedToken
    ) {
        uint256 maxTokenId = ipb.nextTokenId();

        for (uint256 tokenId = 1; tokenId < maxTokenId; tokenId++) {
            (address holder, , ) = ipb.assetLocks(tokenId);
            if (holder != address(0)) {
                lockedCount++;
                if (firstLockedToken == 0) {
                    firstLockedToken = tokenId;
                }
            }
        }

        hasLockedTokens = (lockedCount > 0);
    }

    /**
     * @notice Manual test for lock clearing after subdivision
     */
    function test_locksClearedAfterSubdivision() public {
        // Check initial state (should be at rest)
        (bool hasLockedTokens, uint256 lockedCount, ) = this.checkForLockedTokens();
        assertFalse(hasLockedTokens, "System should be at rest initially");
        assertEq(lockedCount, 0, "Should have no locks initially");

        // Perform subdivision (this is a complete operation)
        uint256 fee = ipb.subdivideFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1));

        // After subdivision completes, system should be at rest again
        (bool afterSubdivisionLocked, uint256 afterLockedCount, ) = this.checkForLockedTokens();
        assertFalse(afterSubdivisionLocked, "System should be at rest after subdivision");
        assertEq(afterLockedCount, 0, "Should have no locks after subdivision");
    }

    /**
     * @notice Manual test for lock clearing after marketplace operations
     */
    function test_locksClearedAfterMarketplaceOperations() public {
        // Create multiple tokens first
        uint256 subdivisionFee = ipb.subdivideFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, subdivisionFee);
        ipb.exec{value: subdivisionFee}(1, abi.encode(1));

        // List a token for sale
        uint256 tokenId = 2;
        uint120 price = 100e18;
        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(3, abi.encode(tokenId, price, 30 days, block.timestamp + 1 hours));

        // System should be at rest after listing
        (bool afterListingLocked, uint256 afterListingCount, ) = this.checkForLockedTokens();
        assertFalse(afterListingLocked, "System should be at rest after listing");
        assertEq(afterListingCount, 0, "Should have no locks after listing");

        // Buy the token
        vm.prank(handler.bob());
        vm.deal(handler.bob(), price);
        ipb.exec{value: price}(5, abi.encode(tokenId, price, block.timestamp + 1 hours));

        // System should be at rest after purchase
        (bool afterPurchaseLocked, uint256 afterPurchaseCount, ) = this.checkForLockedTokens();
        assertFalse(afterPurchaseLocked, "System should be at rest after purchase");
        assertEq(afterPurchaseCount, 0, "Should have no locks after purchase");
    }

    /**
     * @notice Test edge cases for lock checking
     */
    function test_lockCheckingEdgeCases() public {
        // Test with no tokens except genesis
        (bool hasLockedTokens, uint256 lockedCount, uint256 firstLocked) = this.checkForLockedTokens();
        assertFalse(hasLockedTokens, "Should have no locked tokens with only genesis");
        assertEq(lockedCount, 0, "Locked count should be 0 with only genesis");
        assertEq(firstLocked, 0, "First locked should be 0 with only genesis");

        // Test after creating and destroying tokens through merge
        uint256 subdivisionFee = ipb.subdivideFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, subdivisionFee);
        ipb.exec{value: subdivisionFee}(1, abi.encode(1));

        uint256 mergeFee = ipb.mergeFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, mergeFee);
        ipb.exec{value: mergeFee}(21, abi.encode(2, 3, 4, 5));

        // Should still be at rest
        (bool finalLocked, uint256 finalCount, ) = this.checkForLockedTokens();
        assertFalse(finalLocked, "System should be at rest after create/destroy cycle");
        assertEq(finalCount, 0, "Should have no locks after create/destroy cycle");
    }
}