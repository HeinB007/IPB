// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title S4_BurnClearsIntents - Invariant S4: Burn Clears Intents
 * @notice Ensures that burned tokens have no active offers or rent proposals
 * @dev Validates: If ownerOf(tokenId) == 0 then offers[tokenId].buyer == 0 and rentProposals[tokenId].proposer == 0
 *      This prevents orphaned market intents and ensures clean state after burns
 */
contract S4_BurnClearsIntents is Test {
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
     * @notice Invariant S4: Burn Clears Intents
     * @dev Checks that burned tokens have no active offers or rent proposals
     */
    function invariant_burnClearsIntents() public view {
        uint256 maxTokenId = ipb.nextTokenId();

        // Check all tokens that could potentially exist
        for (uint256 tokenId = 1; tokenId < maxTokenId; tokenId++) {
            _checkBurnedTokenIntents(tokenId);
        }
    }

    /**
     * @notice Check that a burned token has no market intents
     * @param tokenId The token ID to check
     */
    function _checkBurnedTokenIntents(uint256 tokenId) internal view {
        try ipb.ownerOf(tokenId) returns (address owner) {
            if (owner == address(0)) {
                // Token is burned - should have no market intents
                _validateNoIntentsForBurnedToken(tokenId);
            }
            // If owner != address(0), token is not burned, so this invariant doesn't apply
        } catch {
            // ownerOf reverted - token might be burned
            // Check if it has market intents (shouldn't have any)
            _validateNoIntentsForBurnedToken(tokenId);
        }
    }

    /**
     * @notice Validate that a burned token has no market intents
     * @param tokenId The token ID to validate
     */
    function _validateNoIntentsForBurnedToken(uint256 tokenId) internal view {
        // Check offers
        (address offerBuyer, uint128 offerAmount, uint64 offerExpiry) = ipb.offers(tokenId);
        assertEq(
            offerBuyer, address(0),
            string(abi.encodePacked(
                "S4 violated: Burned token ", vm.toString(tokenId),
                " has active offer from ", vm.toString(offerBuyer)
            ))
        );

        // Additional validation - if buyer is zero, other fields should also be zero
        assertEq(
            offerAmount, 0,
            string(abi.encodePacked(
                "S4 violated: Burned token ", vm.toString(tokenId),
                " has zero buyer but non-zero offer amount"
            ))
        );

        assertEq(
            offerExpiry, 0,
            string(abi.encodePacked(
                "S4 violated: Burned token ", vm.toString(tokenId),
                " has zero buyer but non-zero offer expiry"
            ))
        );

        // Check rent proposals
        (address proposer, uint128 totalAmount, uint128 dailyRate, uint64 daysCount, uint64 proposalExpiry) = ipb.rentProposals(tokenId);
        assertEq(
            proposer, address(0),
            string(abi.encodePacked(
                "S4 violated: Burned token ", vm.toString(tokenId),
                " has active rent proposal from ", vm.toString(proposer)
            ))
        );

        // Additional validation - if proposer is zero, other fields should also be zero
        assertEq(
            totalAmount, 0,
            string(abi.encodePacked(
                "S4 violated: Burned token ", vm.toString(tokenId),
                " has zero proposer but non-zero total amount"
            ))
        );

        assertEq(
            dailyRate, 0,
            string(abi.encodePacked(
                "S4 violated: Burned token ", vm.toString(tokenId),
                " has zero proposer but non-zero daily rate"
            ))
        );

        assertEq(
            daysCount, 0,
            string(abi.encodePacked(
                "S4 violated: Burned token ", vm.toString(tokenId),
                " has zero proposer but non-zero days count"
            ))
        );

        assertEq(
            proposalExpiry, 0,
            string(abi.encodePacked(
                "S4 violated: Burned token ", vm.toString(tokenId),
                " has zero proposer but non-zero proposal expiry"
            ))
        );
    }

    /**
     * @notice Check if a token is burned
     * @param tokenId The token ID to check
     * @return burned Whether the token is burned
     */
    function isTokenBurned(uint256 tokenId) public view returns (bool burned) {
        try ipb.ownerOf(tokenId) returns (address owner) {
            return (owner == address(0));
        } catch {
            // ownerOf reverted - likely burned or doesn't exist
            return true;
        }
    }

    /**
     * @notice Check if a burned token properly has no market intents
     * @param tokenId The token ID to check
     * @return compliant Whether the burned token is compliant
     */
    function isBurnedTokenCompliant(uint256 tokenId) external view returns (bool compliant) {
        if (!isTokenBurned(tokenId)) {
            // Not a burned token, so this invariant doesn't apply
            return true;
        }

        (address offerBuyer, , ) = ipb.offers(tokenId);
        (address proposer, , , , ) = ipb.rentProposals(tokenId);

        return (offerBuyer == address(0) && proposer == address(0));
    }

    /**
     * @notice Get statistics about market intents on burned tokens
     * @return burnedCount Number of burned tokens found
     * @return violatingCount Number of burned tokens with market intents
     * @return offersOnBurnedCount Number of burned tokens with offers
     * @return proposalsOnBurnedCount Number of burned tokens with rent proposals
     */
    function getBurnedIntentStatistics() external view returns (
        uint256 burnedCount,
        uint256 violatingCount,
        uint256 offersOnBurnedCount,
        uint256 proposalsOnBurnedCount
    ) {
        uint256 maxTokenId = ipb.nextTokenId();

        for (uint256 tokenId = 1; tokenId < maxTokenId; tokenId++) {
            if (!isTokenBurned(tokenId)) continue;

            burnedCount++;

            (address offerBuyer, , ) = ipb.offers(tokenId);
            (address proposer, , , , ) = ipb.rentProposals(tokenId);

            if (offerBuyer != address(0)) {
                offersOnBurnedCount++;
                violatingCount++;
            }

            if (proposer != address(0)) {
                proposalsOnBurnedCount++;
                if (offerBuyer == address(0)) {
                    // Don't double count if both violations exist
                    violatingCount++;
                }
            }
        }
    }

    /**
     * @notice Find all burned tokens with market intents
     * @return violatingTokens Array of burned token IDs with market intents
     */
    function findBurnedTokensWithIntents() external view returns (uint256[] memory violatingTokens) {
        uint256 maxTokenId = ipb.nextTokenId();

        // First pass: count violations
        uint256 violationCount = 0;
        for (uint256 tokenId = 1; tokenId < maxTokenId; tokenId++) {
            if (!this.isBurnedTokenCompliant(tokenId) && isTokenBurned(tokenId)) {
                violationCount++;
            }
        }

        // Second pass: collect violations
        violatingTokens = new uint256[](violationCount);
        uint256 index = 0;

        for (uint256 tokenId = 1; tokenId < maxTokenId && index < violationCount; tokenId++) {
            if (!this.isBurnedTokenCompliant(tokenId) && isTokenBurned(tokenId)) {
                violatingTokens[index] = tokenId;
                index++;
            }
        }
    }

    /**
     * @notice Get detailed market intent information for a potentially burned token
     * @param tokenId The token ID to examine
     * @return burned Whether the token is burned
     * @return hasOffer Whether the token has an active offer
     * @return hasProposal Whether the token has an active rent proposal
     * @return offerBuyer The offer buyer address
     * @return proposer The rent proposal proposer address
     */
    function examineBurnedTokenIntents(uint256 tokenId) external view returns (
        bool burned,
        bool hasOffer,
        bool hasProposal,
        address offerBuyer,
        address proposer
    ) {
        burned = isTokenBurned(tokenId);

        (offerBuyer, , ) = ipb.offers(tokenId);
        (proposer, , , , ) = ipb.rentProposals(tokenId);

        hasOffer = (offerBuyer != address(0));
        hasProposal = (proposer != address(0));
    }

    /**
     * @notice Manual test for intent clearing after subdivision
     */
    function test_intentsClearedAfterSubdivision() public {
        // Create an offer on genesis token
        uint128 offerAmount = 50e18;

        vm.prank(handler.bob());
        vm.deal(handler.bob(), offerAmount);
        ipb.exec{value: offerAmount}(6, abi.encode(1, offerAmount, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Create a rent proposal
        uint256 rentTotal = 30e18;
        vm.prank(handler.charlie());
        vm.deal(handler.charlie(), rentTotal);
        ipb.exec{value: rentTotal}(9, abi.encode(1, 1e18, 30, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Verify intents exist
        (address offerBuyer, , ) = ipb.offers(1);
        (address proposer, , , , ) = ipb.rentProposals(1);
        assertEq(offerBuyer, handler.bob(), "Offer should exist before subdivision");
        assertEq(proposer, handler.charlie(), "Proposal should exist before subdivision");

        // Subdivide the token (this burns it)
        uint256 fee = ipb.subdivideFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1));

        // Check that original token is burned and has no intents
        assertTrue(isTokenBurned(1), "Original token should be burned");
        assertTrue(this.isBurnedTokenCompliant(1), "Burned token should be compliant");

        // Verify intents were cleared
        (offerBuyer, , ) = ipb.offers(1);
        (proposer, , , , ) = ipb.rentProposals(1);
        assertEq(offerBuyer, address(0), "Offer should be cleared after subdivision");
        assertEq(proposer, address(0), "Proposal should be cleared after subdivision");
    }

    /**
     * @notice Manual test for intent clearing after merge
     */
    function test_intentsClearedAfterMerge() public {
        // First subdivide to create children
        uint256 fee = ipb.subdivideFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1));

        // Create intents on child tokens
        uint128 offerAmount = 25e18;

        vm.prank(handler.bob());
        vm.deal(handler.bob(), offerAmount);
        ipb.exec{value: offerAmount}(6, abi.encode(2, offerAmount, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        vm.prank(handler.charlie());
        vm.deal(handler.charlie(), offerAmount);
        ipb.exec{value: offerAmount}(6, abi.encode(3, offerAmount, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Verify intents exist on children
        (address offerBuyer2, , ) = ipb.offers(2);
        (address offerBuyer3, , ) = ipb.offers(3);
        assertEq(offerBuyer2, handler.bob(), "Offer should exist on child 2");
        assertEq(offerBuyer3, handler.charlie(), "Offer should exist on child 3");

        // Merge the children (this burns them)
        uint256 mergeFee = ipb.mergeFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, mergeFee);
        ipb.exec{value: mergeFee}(21, abi.encode(2, 3, 4, 5));

        // Check that children are burned and have no intents
        for (uint256 i = 2; i <= 5; i++) {
            assertTrue(isTokenBurned(i), "Child token should be burned");
            assertTrue(this.isBurnedTokenCompliant(i), "Burned child should be compliant");

            (address offerBuyer, , ) = ipb.offers(i);
            (address proposer, , , , ) = ipb.rentProposals(i);
            assertEq(offerBuyer, address(0), "Child should have no offer after merge");
            assertEq(proposer, address(0), "Child should have no proposal after merge");
        }
    }

    /**
     * @notice Test burned token compliance across multiple operations
     */
    function test_burnedTokenComplianceMultipleOps() public {
        uint256 fee = ipb.subdivideFeeNative();

        // Create intents on genesis
        uint128 offerAmount = 50e18;
        vm.prank(handler.bob());
        vm.deal(handler.bob(), offerAmount);
        ipb.exec{value: offerAmount}(6, abi.encode(1, offerAmount, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Multiple subdivisions
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1)); // Subdivide genesis

        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(2)); // Subdivide first child

        // Check statistics
        (uint256 burnedCount, uint256 violatingCount, uint256 offersOnBurnedCount, uint256 proposalsOnBurnedCount) = this.getBurnedIntentStatistics();

        assertGt(burnedCount, 0, "Should have some burned tokens");
        assertEq(violatingCount, 0, "Should have no violations");
        assertEq(offersOnBurnedCount, 0, "Should have no offers on burned tokens");
        assertEq(proposalsOnBurnedCount, 0, "Should have no proposals on burned tokens");

        // Verify no violations found
        uint256[] memory violations = this.findBurnedTokensWithIntents();
        assertEq(violations.length, 0, "Should find no violations");
    }

    /**
     * @notice Test examining burned token intents
     */
    function test_examineBurnedTokenIntents() public {
        // Before any operations
        (bool burned, bool hasOffer, bool hasProposal, address offerBuyer, address proposer) = this.examineBurnedTokenIntents(1);
        assertFalse(burned, "Genesis token should not be burned initially");

        // Create an offer
        uint128 offerAmount = 50e18;
        vm.prank(handler.bob());
        vm.deal(handler.bob(), offerAmount);
        ipb.exec{value: offerAmount}(6, abi.encode(1, offerAmount, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        (burned, hasOffer, hasProposal, offerBuyer, proposer) = this.examineBurnedTokenIntents(1);
        assertFalse(burned, "Genesis token should still not be burned");
        assertTrue(hasOffer, "Token should have offer");
        assertEq(offerBuyer, handler.bob(), "Should have correct offer buyer");

        // Subdivide (burns the token)
        uint256 fee = ipb.subdivideFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1));

        (burned, hasOffer, hasProposal, offerBuyer, proposer) = this.examineBurnedTokenIntents(1);
        assertTrue(burned, "Token should be burned after subdivision");
        assertFalse(hasOffer, "Burned token should have no offer");
        assertFalse(hasProposal, "Burned token should have no proposal");
        assertEq(offerBuyer, address(0), "Offer buyer should be cleared");
        assertEq(proposer, address(0), "Proposer should be cleared");
    }

    /**
     * @notice Test edge cases for burned token compliance
     */
    function test_burnedTokenComplianceEdgeCases() public {
        // Test with non-existent token
        assertTrue(this.isBurnedTokenCompliant(999999), "Non-existent token should be compliant");

        // Test with active token
        assertTrue(this.isBurnedTokenCompliant(1), "Active token should be compliant (invariant doesn't apply)");

        // Test burned token detection
        assertFalse(isTokenBurned(1), "Genesis token should not be burned");
        assertTrue(isTokenBurned(999999), "Non-existent token should be considered burned");

        // Test statistics with no burned tokens
        (uint256 burnedCount, uint256 violatingCount, , ) = this.getBurnedIntentStatistics();

        // Note: Non-existent tokens might be considered "burned" by isTokenBurned
        // but they won't have market intents, so violatingCount should be 0
        assertEq(violatingCount, 0, "Should have no violations initially");

        // Test finding violations (should be empty)
        uint256[] memory violations = this.findBurnedTokensWithIntents();
        assertEq(violations.length, 0, "Should find no violations initially");
    }
}