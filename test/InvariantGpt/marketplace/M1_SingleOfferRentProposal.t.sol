// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title M1_SingleOfferRentProposal - Invariant M1: Single Offer and Single Rent Proposal Per Token
 * @notice Ensures that mapping structures are correct and ownership restrictions are enforced
 * @dev Validates for each token with market intents:
 *      - If offers[tokenId].buyer != 0: amount > 0, expiry > 0, buyer != ownerOf(tokenId)
 *      - If rentProposals[tokenId].proposer != 0: totalAmount > 0, daysCount > 0, expiry > 0, proposer != ownerOf(tokenId)
 *      This ensures structural correctness and prevents self-transactions
 */
contract M1_SingleOfferRentProposal is Test {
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
     * @notice Invariant M1: Single Offer and Single Rent Proposal Per Token
     * @dev Checks structural correctness of offer and rent proposal mappings
     */
    function invariant_singleOfferRentProposal() public view {
        uint256[] memory activeTokens = handler.getActiveTokenIds();

        for (uint256 i = 0; i < activeTokens.length; i++) {
            uint256 tokenId = activeTokens[i];
            _validateOfferStructure(tokenId);
            _validateRentProposalStructure(tokenId);
        }

        // Also check tokens that might have had offers/proposals but are no longer active
        uint256[] memory offerTokens = handler.getOfferTokenIds();
        uint256[] memory rentTokens = handler.getRentProposalTokenIds();

        for (uint256 i = 0; i < offerTokens.length; i++) {
            _validateOfferStructure(offerTokens[i]);
        }

        for (uint256 i = 0; i < rentTokens.length; i++) {
            _validateRentProposalStructure(rentTokens[i]);
        }

        // Additional validation: Ensure mapping consistency (one slot per token)
        _validateMappingConsistency();
    }

    /**
     * @notice Validate offer structure for a token
     * @param tokenId The token ID to validate
     */
    function _validateOfferStructure(uint256 tokenId) internal view {
        (address buyer, uint128 amount, uint64 expiry) = ipb.offers(tokenId);

        if (buyer != address(0)) {
            // If there's an offer, validate its structure
            assertGt(
                amount, 0,
                string(abi.encodePacked(
                    "M1 violated: Token ", vm.toString(tokenId),
                    " has offer with buyer ", vm.toString(buyer), " but zero amount"
                ))
            );

            assertGt(
                expiry, 0,
                string(abi.encodePacked(
                    "M1 violated: Token ", vm.toString(tokenId),
                    " has offer with buyer ", vm.toString(buyer), " but zero expiry"
                ))
            );

            // Check that buyer is not the owner
            try ipb.ownerOf(tokenId) returns (address owner) {
                if (owner != address(0)) {
                    assertTrue(
                        buyer != owner,
                        string(abi.encodePacked(
                            "M1 violated: Token ", vm.toString(tokenId),
                            " has offer from owner ", vm.toString(buyer)
                        ))
                    );
                }
            } catch {
                // Token might be burned - offers should be cleared for burned tokens (covered by S4)
            }
        } else {
            // If no buyer, amount and expiry should be zero
            assertEq(
                amount, 0,
                string(abi.encodePacked(
                    "M1 violated: Token ", vm.toString(tokenId),
                    " has no offer buyer but non-zero amount"
                ))
            );

            assertEq(
                expiry, 0,
                string(abi.encodePacked(
                    "M1 violated: Token ", vm.toString(tokenId),
                    " has no offer buyer but non-zero expiry"
                ))
            );
        }
    }

    /**
     * @notice Validate rent proposal structure for a token
     * @param tokenId The token ID to validate
     */
    function _validateRentProposalStructure(uint256 tokenId) internal view {
        (address proposer, uint128 totalAmount, uint128 dailyRate, uint64 daysCount, uint64 expiry) = ipb.rentProposals(tokenId);

        if (proposer != address(0)) {
            // If there's a rent proposal, validate its structure
            assertGt(
                totalAmount, 0,
                string(abi.encodePacked(
                    "M1 violated: Token ", vm.toString(tokenId),
                    " has rent proposal from ", vm.toString(proposer), " but zero total amount"
                ))
            );

            assertGt(
                dailyRate, 0,
                string(abi.encodePacked(
                    "M1 violated: Token ", vm.toString(tokenId),
                    " has rent proposal from ", vm.toString(proposer), " but zero daily rate"
                ))
            );

            assertGt(
                daysCount, 0,
                string(abi.encodePacked(
                    "M1 violated: Token ", vm.toString(tokenId),
                    " has rent proposal from ", vm.toString(proposer), " but zero days count"
                ))
            );

            assertGt(
                expiry, 0,
                string(abi.encodePacked(
                    "M1 violated: Token ", vm.toString(tokenId),
                    " has rent proposal from ", vm.toString(proposer), " but zero expiry"
                ))
            );

            // Verify totalAmount == dailyRate * daysCount
            uint256 calculatedTotal = uint256(dailyRate) * uint256(daysCount);
            assertEq(
                uint256(totalAmount), calculatedTotal,
                string(abi.encodePacked(
                    "M1 violated: Token ", vm.toString(tokenId),
                    " rent proposal totalAmount doesn't match dailyRate * daysCount"
                ))
            );

            // Check that proposer is not the owner
            try ipb.ownerOf(tokenId) returns (address owner) {
                if (owner != address(0)) {
                    assertTrue(
                        proposer != owner,
                        string(abi.encodePacked(
                            "M1 violated: Token ", vm.toString(tokenId),
                            " has rent proposal from owner ", vm.toString(proposer)
                        ))
                    );
                }
            } catch {
                // Token might be burned - proposals should be cleared for burned tokens (covered by S4)
            }
        } else {
            // If no proposer, all fields should be zero
            assertEq(
                totalAmount, 0,
                string(abi.encodePacked(
                    "M1 violated: Token ", vm.toString(tokenId),
                    " has no proposer but non-zero total amount"
                ))
            );

            assertEq(
                dailyRate, 0,
                string(abi.encodePacked(
                    "M1 violated: Token ", vm.toString(tokenId),
                    " has no proposer but non-zero daily rate"
                ))
            );

            assertEq(
                daysCount, 0,
                string(abi.encodePacked(
                    "M1 violated: Token ", vm.toString(tokenId),
                    " has no proposer but non-zero days count"
                ))
            );

            assertEq(
                expiry, 0,
                string(abi.encodePacked(
                    "M1 violated: Token ", vm.toString(tokenId),
                    " has no proposer but non-zero expiry"
                ))
            );
        }
    }

    /**
     * @notice Validate mapping consistency - ensures only one offer/proposal per token
     * @dev This verifies the core "single" aspect of the invariant
     */
    function _validateMappingConsistency() internal view {
        uint256 maxTokenId = ipb.nextTokenId();

        // For each token, verify that offers and rent proposals are properly singular
        for (uint256 tokenId = 1; tokenId < maxTokenId; tokenId++) {
            (address buyer, uint128 offerAmount, ) = ipb.offers(tokenId);
            (address proposer, uint128 rentAmount, , , ) = ipb.rentProposals(tokenId);

            // The invariant is: mapping storage is atomic per token
            // Either buyer == 0 (no offer) or buyer != 0 (exactly one offer)
            // Either proposer == 0 (no proposal) or proposer != 0 (exactly one proposal)

            if (buyer != address(0)) {
                // If there's an offer, it should be complete and valid
                assertGt(offerAmount, 0, "Offer with buyer should have positive amount");
            } else {
                // If no buyer, amount should be zero
                assertEq(offerAmount, 0, "No offer should mean zero amount");
            }

            if (proposer != address(0)) {
                // If there's a proposal, it should be complete and valid
                assertGt(rentAmount, 0, "Proposal with proposer should have positive amount");
            } else {
                // If no proposer, amount should be zero
                assertEq(rentAmount, 0, "No proposal should mean zero amount");
            }
        }
    }

    /**
     * @notice Check if a token has valid offer structure
     * @param tokenId The token ID to check
     * @return valid Whether the token has valid offer structure
     */
    function hasValidOfferStructure(uint256 tokenId) external view returns (bool valid) {
        (address buyer, uint128 amount, uint64 expiry) = ipb.offers(tokenId);

        if (buyer != address(0)) {
            // Has offer - check structure
            if (amount == 0 || expiry == 0) return false;

            // Check ownership restriction
            try ipb.ownerOf(tokenId) returns (address owner) {
                if (owner != address(0) && buyer == owner) return false;
            } catch {
                // Token might be burned
            }
        } else {
            // No offer - check fields are zero
            if (amount != 0 || expiry != 0) return false;
        }

        return true;
    }

    /**
     * @notice Check if a token has valid rent proposal structure
     * @param tokenId The token ID to check
     * @return valid Whether the token has valid rent proposal structure
     */
    function hasValidRentProposalStructure(uint256 tokenId) external view returns (bool valid) {
        (address proposer, uint128 totalAmount, uint128 dailyRate, uint64 daysCount, uint64 expiry) = ipb.rentProposals(tokenId);

        if (proposer != address(0)) {
            // Has proposal - check structure
            if (totalAmount == 0 || dailyRate == 0 || daysCount == 0 || expiry == 0) return false;

            // Check amount calculation
            uint256 calculatedTotal = uint256(dailyRate) * uint256(daysCount);
            if (uint256(totalAmount) != calculatedTotal) return false;

            // Check ownership restriction
            try ipb.ownerOf(tokenId) returns (address owner) {
                if (owner != address(0) && proposer == owner) return false;
            } catch {
                // Token might be burned
            }
        } else {
            // No proposal - check fields are zero
            if (totalAmount != 0 || dailyRate != 0 || daysCount != 0 || expiry != 0) return false;
        }

        return true;
    }

    /**
     * @notice Get market intent structure statistics
     * @return tokensWithOffers Number of tokens with offers
     * @return tokensWithProposals Number of tokens with rent proposals
     * @return invalidOfferStructures Number of tokens with invalid offer structures
     * @return invalidProposalStructures Number of tokens with invalid proposal structures
     * @return selfOffers Number of tokens with offers from owners
     * @return selfProposals Number of tokens with proposals from owners
     */
    function getMarketIntentStatistics() external view returns (
        uint256 tokensWithOffers,
        uint256 tokensWithProposals,
        uint256 invalidOfferStructures,
        uint256 invalidProposalStructures,
        uint256 selfOffers,
        uint256 selfProposals
    ) {
        uint256 maxTokenId = ipb.nextTokenId();

        for (uint256 tokenId = 1; tokenId < maxTokenId; tokenId++) {
            (address buyer, , ) = ipb.offers(tokenId);
            (address proposer, , , , ) = ipb.rentProposals(tokenId);

            if (buyer != address(0)) {
                tokensWithOffers++;
                if (!this.hasValidOfferStructure(tokenId)) {
                    invalidOfferStructures++;
                }

                try ipb.ownerOf(tokenId) returns (address owner) {
                    if (owner != address(0) && buyer == owner) {
                        selfOffers++;
                    }
                } catch {
                    // Token might be burned
                }
            }

            if (proposer != address(0)) {
                tokensWithProposals++;
                if (!this.hasValidRentProposalStructure(tokenId)) {
                    invalidProposalStructures++;
                }

                try ipb.ownerOf(tokenId) returns (address owner) {
                    if (owner != address(0) && proposer == owner) {
                        selfProposals++;
                    }
                } catch {
                    // Token might be burned
                }
            }
        }
    }

    /**
     * @notice Find tokens with invalid market intent structures
     * @return invalidOfferTokens Tokens with invalid offer structures
     * @return invalidProposalTokens Tokens with invalid proposal structures
     */
    function findInvalidMarketIntentStructures() external view returns (
        uint256[] memory invalidOfferTokens,
        uint256[] memory invalidProposalTokens
    ) {
        uint256 maxTokenId = ipb.nextTokenId();

        // First pass: count invalid structures
        uint256 invalidOfferCount = 0;
        uint256 invalidProposalCount = 0;

        for (uint256 tokenId = 1; tokenId < maxTokenId; tokenId++) {
            if (!this.hasValidOfferStructure(tokenId)) {
                (address buyer, , ) = ipb.offers(tokenId);
                if (buyer != address(0)) invalidOfferCount++;
            }

            if (!this.hasValidRentProposalStructure(tokenId)) {
                (address proposer, , , , ) = ipb.rentProposals(tokenId);
                if (proposer != address(0)) invalidProposalCount++;
            }
        }

        // Second pass: collect invalid structures
        invalidOfferTokens = new uint256[](invalidOfferCount);
        invalidProposalTokens = new uint256[](invalidProposalCount);

        uint256 offerIndex = 0;
        uint256 proposalIndex = 0;

        for (uint256 tokenId = 1; tokenId < maxTokenId; tokenId++) {
            if (!this.hasValidOfferStructure(tokenId)) {
                (address buyer, , ) = ipb.offers(tokenId);
                if (buyer != address(0) && offerIndex < invalidOfferCount) {
                    invalidOfferTokens[offerIndex] = tokenId;
                    offerIndex++;
                }
            }

            if (!this.hasValidRentProposalStructure(tokenId)) {
                (address proposer, , , , ) = ipb.rentProposals(tokenId);
                if (proposer != address(0) && proposalIndex < invalidProposalCount) {
                    invalidProposalTokens[proposalIndex] = tokenId;
                    proposalIndex++;
                }
            }
        }
    }

    /**
     * @notice Manual test for offer structure validation
     */
    function test_offerStructureValidation() public {
        // Create a valid offer
        uint128 offerAmount = 50e18;

        vm.prank(handler.bob());
        vm.deal(handler.bob(), offerAmount);
        ipb.exec{value: offerAmount}(6, abi.encode(1, offerAmount, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Check structure is valid
        assertTrue(this.hasValidOfferStructure(1), "Valid offer should have valid structure");

        // Check offer details
        (address buyer, uint128 amount, uint64 expiry) = ipb.offers(1);
        assertEq(buyer, handler.bob(), "Should have correct buyer");
        assertGt(amount, 0, "Should have positive amount");
        assertGt(expiry, block.timestamp, "Should have future expiry");

        // Cancel offer
        vm.prank(handler.bob());
        ipb.exec(7, abi.encode(1));

        // Check structure is still valid (now with zero fields)
        assertTrue(this.hasValidOfferStructure(1), "Cancelled offer should have valid structure");

        (buyer, amount, expiry) = ipb.offers(1);
        assertEq(buyer, address(0), "Should have no buyer after cancel");
        assertEq(amount, 0, "Should have zero amount after cancel");
        assertEq(expiry, 0, "Should have zero expiry after cancel");
    }

    /**
     * @notice Manual test for rent proposal structure validation
     */
    function test_rentProposalStructureValidation() public {
        // Create a valid rent proposal
        uint128 dailyRate = 1e18;
        uint64 daysCount = 30;
        uint256 total = uint256(dailyRate) * uint256(daysCount);

        vm.prank(handler.bob());
        vm.deal(handler.bob(), total);
        ipb.exec{value: total}(9, abi.encode(1, dailyRate, daysCount, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Check structure is valid
        assertTrue(this.hasValidRentProposalStructure(1), "Valid proposal should have valid structure");

        // Check proposal details
        (address proposer, uint128 totalAmount, uint128 rate, uint64 daysCount_, uint64 expiry) = ipb.rentProposals(1);
        assertEq(proposer, handler.bob(), "Should have correct proposer");
        assertEq(totalAmount, uint128(total), "Should have correct total amount");
        assertEq(rate, dailyRate, "Should have correct daily rate");
        assertEq(daysCount_, daysCount, "Should have correct days count");
        assertGt(expiry, block.timestamp, "Should have future expiry");

        // Cancel proposal
        vm.prank(handler.bob());
        ipb.exec(10, abi.encode(1));

        // Check structure is still valid (now with zero fields)
        assertTrue(this.hasValidRentProposalStructure(1), "Cancelled proposal should have valid structure");

        (proposer, totalAmount, rate, daysCount_, expiry) = ipb.rentProposals(1);
        assertEq(proposer, address(0), "Should have no proposer after cancel");
        assertEq(totalAmount, 0, "Should have zero total amount after cancel");
        assertEq(rate, 0, "Should have zero daily rate after cancel");
        assertEq(daysCount_, 0, "Should have zero days count after cancel");
        assertEq(expiry, 0, "Should have zero expiry after cancel");
    }

    /**
     * @notice Test marketplace intent statistics
     */
    function test_marketplaceIntentStatistics() public {
        // Initially no intents
        (uint256 tokensWithOffers, uint256 tokensWithProposals, uint256 invalidOfferStructures, uint256 invalidProposalStructures, uint256 selfOffers, uint256 selfProposals) = this.getMarketIntentStatistics();

        assertEq(tokensWithOffers, 0, "Should have no offers initially");
        assertEq(tokensWithProposals, 0, "Should have no proposals initially");
        assertEq(invalidOfferStructures, 0, "Should have no invalid offer structures");
        assertEq(invalidProposalStructures, 0, "Should have no invalid proposal structures");
        assertEq(selfOffers, 0, "Should have no self offers");
        assertEq(selfProposals, 0, "Should have no self proposals");

        // Create an offer
        uint128 offerAmount = 50e18;
        vm.prank(handler.bob());
        vm.deal(handler.bob(), offerAmount);
        ipb.exec{value: offerAmount}(6, abi.encode(1, offerAmount, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Create a rent proposal
        uint256 rentTotal = 30e18;
        vm.prank(handler.charlie());
        vm.deal(handler.charlie(), rentTotal);
        ipb.exec{value: rentTotal}(9, abi.encode(1, 1e18, 30, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Check statistics after creating intents
        (tokensWithOffers, tokensWithProposals, invalidOfferStructures, invalidProposalStructures, selfOffers, selfProposals) = this.getMarketIntentStatistics();

        assertEq(tokensWithOffers, 1, "Should have 1 token with offer");
        assertEq(tokensWithProposals, 1, "Should have 1 token with proposal");
        assertEq(invalidOfferStructures, 0, "Should have no invalid offer structures");
        assertEq(invalidProposalStructures, 0, "Should have no invalid proposal structures");
        assertEq(selfOffers, 0, "Should have no self offers");
        assertEq(selfProposals, 0, "Should have no self proposals");

        // Find invalid structures (should be empty)
        (uint256[] memory invalidOffers, uint256[] memory invalidProposals) = this.findInvalidMarketIntentStructures();
        assertEq(invalidOffers.length, 0, "Should find no invalid offers");
        assertEq(invalidProposals.length, 0, "Should find no invalid proposals");
    }

    /**
     * @notice Test edge cases for marketplace intent structures
     */
    function test_marketplaceIntentEdgeCases() public {
        // Test with non-existent token
        assertTrue(this.hasValidOfferStructure(999999), "Non-existent token should have valid structure");
        assertTrue(this.hasValidRentProposalStructure(999999), "Non-existent token should have valid structure");

        // Test with token that has no intents
        assertTrue(this.hasValidOfferStructure(1), "Token with no intents should have valid structure");
        assertTrue(this.hasValidRentProposalStructure(1), "Token with no intents should have valid structure");
    }
}