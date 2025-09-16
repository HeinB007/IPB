// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title S3_RentedNoMarketIntents - Invariant S3: Rented Tokens Have No Open Market Intents
 * @notice Ensures that rented parcels cannot have active offers or rent proposals
 * @dev Validates: If state == ACTIVE_RENTED then offers[tokenId].buyer == 0 and rentProposals[tokenId].proposer == 0
 *      This prevents market confusion and ensures rental exclusivity
 */
contract S3_RentedNoMarketIntents is Test {
    Handler public handler;
    IPB public ipb;

    // State constants
    uint8 public constant ACTIVE_RENTED = 3;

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
     * @notice Invariant S3: Rented Tokens Have No Open Market Intents
     * @dev Checks that rented tokens have no active offers or rent proposals
     */
    function invariant_rentedNoMarketIntents() public view {
        uint256[] memory activeTokens = handler.getActiveTokenIds();

        for (uint256 i = 0; i < activeTokens.length; i++) {
            uint256 tokenId = activeTokens[i];

            try ipb.getParcel(tokenId) returns (
                address owner,
                uint32, uint32, uint32, uint32,
                uint8 state, address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                if (owner == address(0)) continue;

                if (state == ACTIVE_RENTED) {
                    _validateNoMarketIntents(tokenId);
                }
            } catch {
                // Token might be burned during iteration
                continue;
            }
        }
    }

    /**
     * @notice Validate that a rented token has no market intents
     * @param tokenId The token ID to validate
     */
    function _validateNoMarketIntents(uint256 tokenId) internal view {
        // Check offers
        (address offerBuyer, uint128 offerAmount, uint64 offerExpiry) = ipb.offers(tokenId);
        assertEq(
            offerBuyer, address(0),
            string(abi.encodePacked(
                "S3 violated: RENTED token ", vm.toString(tokenId),
                " has active offer from ", vm.toString(offerBuyer)
            ))
        );

        // Additional validation - if buyer is zero, amount and expiry should also be zero
        if (offerBuyer == address(0)) {
            assertEq(
                offerAmount, 0,
                string(abi.encodePacked(
                    "S3 violated: RENTED token ", vm.toString(tokenId),
                    " has zero buyer but non-zero offer amount"
                ))
            );

            assertEq(
                offerExpiry, 0,
                string(abi.encodePacked(
                    "S3 violated: RENTED token ", vm.toString(tokenId),
                    " has zero buyer but non-zero offer expiry"
                ))
            );
        }

        // Check rent proposals
        (address proposer, uint128 totalAmount, uint128 dailyRate, uint64 daysCount, uint64 proposalExpiry) = ipb.rentProposals(tokenId);
        assertEq(
            proposer, address(0),
            string(abi.encodePacked(
                "S3 violated: RENTED token ", vm.toString(tokenId),
                " has active rent proposal from ", vm.toString(proposer)
            ))
        );

        // Additional validation - if proposer is zero, other fields should also be zero
        if (proposer == address(0)) {
            assertEq(
                totalAmount, 0,
                string(abi.encodePacked(
                    "S3 violated: RENTED token ", vm.toString(tokenId),
                    " has zero proposer but non-zero total amount"
                ))
            );

            assertEq(
                dailyRate, 0,
                string(abi.encodePacked(
                    "S3 violated: RENTED token ", vm.toString(tokenId),
                    " has zero proposer but non-zero daily rate"
                ))
            );

            assertEq(
                daysCount, 0,
                string(abi.encodePacked(
                    "S3 violated: RENTED token ", vm.toString(tokenId),
                    " has zero proposer but non-zero days count"
                ))
            );

            assertEq(
                proposalExpiry, 0,
                string(abi.encodePacked(
                    "S3 violated: RENTED token ", vm.toString(tokenId),
                    " has zero proposer but non-zero proposal expiry"
                ))
            );
        }
    }

    /**
     * @notice Check if a token has no market intents
     * @param tokenId The token ID to check
     * @return clean Whether the token has no market intents
     */
    function hasNoMarketIntents(uint256 tokenId) external view returns (bool clean) {
        (address offerBuyer, , ) = ipb.offers(tokenId);
        (address proposer, , , , ) = ipb.rentProposals(tokenId);

        return (offerBuyer == address(0) && proposer == address(0));
    }

    /**
     * @notice Check if a rented token properly has no market intents
     * @param tokenId The token ID to check
     * @return compliant Whether the rented token is compliant
     */
    function isRentedTokenCompliant(uint256 tokenId) external view returns (bool compliant) {
        try ipb.getParcel(tokenId) returns (
            address owner,
            uint32, uint32, uint32, uint32,
            uint8 state, address, uint64, uint64, uint120, uint64,
            string memory, string memory, string memory, string memory
        ) {
            if (owner == address(0) || state != ACTIVE_RENTED) {
                // Not a rented token, so this invariant doesn't apply
                return true;
            }

            return this.hasNoMarketIntents(tokenId);
        } catch {
            // Token doesn't exist
            return true;
        }
    }

    /**
     * @notice Get statistics about market intents on rented tokens
     * @return rentedCount Number of rented tokens
     * @return violatingCount Number of rented tokens with market intents
     * @return offersOnRentedCount Number of rented tokens with offers
     * @return proposalsOnRentedCount Number of rented tokens with rent proposals
     */
    function getRentedMarketIntentStatistics() external view returns (
        uint256 rentedCount,
        uint256 violatingCount,
        uint256 offersOnRentedCount,
        uint256 proposalsOnRentedCount
    ) {
        uint256[] memory activeTokens = handler.getActiveTokenIds();

        for (uint256 i = 0; i < activeTokens.length; i++) {
            uint256 tokenId = activeTokens[i];

            try ipb.getParcel(tokenId) returns (
                address owner,
                uint32, uint32, uint32, uint32,
                uint8 state, address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                if (owner == address(0) || state != ACTIVE_RENTED) continue;

                rentedCount++;

                (address offerBuyer, , ) = ipb.offers(tokenId);
                (address proposer, , , , ) = ipb.rentProposals(tokenId);

                if (offerBuyer != address(0)) {
                    offersOnRentedCount++;
                    violatingCount++;
                }

                if (proposer != address(0)) {
                    proposalsOnRentedCount++;
                    if (offerBuyer == address(0)) {
                        // Don't double count if both violations exist
                        violatingCount++;
                    }
                }
            } catch {
                continue;
            }
        }
    }

    /**
     * @notice Find all rented tokens with market intents
     * @return violatingTokens Array of rented token IDs with market intents
     */
    function findRentedTokensWithMarketIntents() external view returns (uint256[] memory violatingTokens) {
        uint256[] memory activeTokens = handler.getActiveTokenIds();

        // First pass: count violations
        uint256 violationCount = 0;
        for (uint256 i = 0; i < activeTokens.length; i++) {
            if (!this.isRentedTokenCompliant(activeTokens[i])) {
                violationCount++;
            }
        }

        // Second pass: collect violations
        violatingTokens = new uint256[](violationCount);
        uint256 index = 0;

        for (uint256 i = 0; i < activeTokens.length && index < violationCount; i++) {
            uint256 tokenId = activeTokens[i];
            if (!this.isRentedTokenCompliant(tokenId)) {
                violatingTokens[index] = tokenId;
                index++;
            }
        }
    }

    /**
     * @notice Get detailed market intent information for a token
     * @param tokenId The token ID to examine
     * @return isRented Whether the token is rented
     * @return hasOffer Whether the token has an active offer
     * @return hasProposal Whether the token has an active rent proposal
     * @return offerBuyer The offer buyer address
     * @return proposer The rent proposal proposer address
     */
    function examineTokenMarketIntents(uint256 tokenId) external view returns (
        bool isRented,
        bool hasOffer,
        bool hasProposal,
        address offerBuyer,
        address proposer
    ) {
        try ipb.getParcel(tokenId) returns (
            address owner,
            uint32, uint32, uint32, uint32,
            uint8 state, address, uint64, uint64, uint120, uint64,
            string memory, string memory, string memory, string memory
        ) {
            isRented = (owner != address(0) && state == ACTIVE_RENTED);
        } catch {
            // Token doesn't exist
            return (false, false, false, address(0), address(0));
        }

        (offerBuyer, , ) = ipb.offers(tokenId);
        (proposer, , , , ) = ipb.rentProposals(tokenId);

        hasOffer = (offerBuyer != address(0));
        hasProposal = (proposer != address(0));
    }

    /**
     * @notice Manual test for market intent clearing when token becomes rented
     */
    function test_marketIntentsClearedOnRental() public {
        // First, create an offer on the genesis token
        uint128 offerAmount = 50e18;

        vm.prank(handler.bob());
        vm.deal(handler.bob(), offerAmount);
        ipb.exec{value: offerAmount}(6, abi.encode(1, offerAmount, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Verify offer exists
        (address offerBuyer, , ) = ipb.offers(1);
        assertEq(offerBuyer, handler.bob(), "Offer should exist");

        // Create and accept a rent proposal
        uint256 rentTotal = 30e18;
        vm.prank(handler.charlie());
        vm.deal(handler.charlie(), rentTotal);
        ipb.exec{value: rentTotal}(9, abi.encode(1, 1e18, 30, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(11, abi.encode(1, block.timestamp + 30 minutes));

        // Check that token is now rented and has no market intents
        assertTrue(this.isRentedTokenCompliant(1), "Rented token should be compliant");

        (bool isRented, bool hasOffer, bool hasProposal, , ) = this.examineTokenMarketIntents(1);
        assertTrue(isRented, "Token should be rented");
        assertFalse(hasOffer, "Token should have no offer");
        assertFalse(hasProposal, "Token should have no proposal");

        // Verify offer was cleared
        (offerBuyer, , ) = ipb.offers(1);
        assertEq(offerBuyer, address(0), "Offer should be cleared");
    }

    /**
     * @notice Manual test for attempt to create market intents on rented token
     */
    function test_cannotCreateMarketIntentsOnRentedToken() public {
        // First, create and accept a rental
        uint256 rentTotal = 30e18;
        vm.prank(handler.bob());
        vm.deal(handler.bob(), rentTotal);
        ipb.exec{value: rentTotal}(9, abi.encode(1, 1e18, 30, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(11, abi.encode(1, block.timestamp + 30 minutes));

        // Verify token is rented
        (, , , , , uint8 state, , , , , , , , , ) = ipb.getParcel(1);
        assertEq(state, ACTIVE_RENTED, "Token should be rented");

        // Try to create an offer (should fail)
        uint128 offerAmount = 50e18;
        vm.prank(handler.charlie());
        vm.deal(handler.charlie(), offerAmount);
        vm.expectRevert();
        ipb.exec{value: offerAmount}(6, abi.encode(1, offerAmount, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Try to create a rent proposal (should fail)
        vm.prank(handler.dave());
        vm.deal(handler.dave(), rentTotal);
        vm.expectRevert();
        ipb.exec{value: rentTotal}(9, abi.encode(1, 1e18, 30, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Verify token still has no market intents
        assertTrue(this.isRentedTokenCompliant(1), "Rented token should remain compliant");
    }

    /**
     * @notice Test market intent restoration after rental ends
     */
    function test_marketIntentsRestoredAfterRentalEnd() public {
        // Create and accept a rental
        uint256 rentTotal = 30e18;
        vm.prank(handler.bob());
        vm.deal(handler.bob(), rentTotal);
        ipb.exec{value: rentTotal}(9, abi.encode(1, 1e18, 30, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(11, abi.encode(1, block.timestamp + 30 minutes));

        // End the rental
        vm.prank(handler.bob()); // Tenant can end early
        ipb.exec(12, abi.encode(1));

        // Verify token is available again
        (, , , , , uint8 state, , , , , , , , , ) = ipb.getParcel(1);
        assertEq(state, 1, "Token should be available"); // ACTIVE_AVAILABLE = 1

        // Now should be able to create market intents again
        uint128 offerAmount = 50e18;
        vm.prank(handler.charlie());
        vm.deal(handler.charlie(), offerAmount);
        ipb.exec{value: offerAmount}(6, abi.encode(1, offerAmount, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Verify offer was created
        (address offerBuyer, , ) = ipb.offers(1);
        assertEq(offerBuyer, handler.charlie(), "Offer should be created");

        // Token is no longer rented, so this invariant doesn't apply
        assertTrue(this.isRentedTokenCompliant(1), "Available token should be compliant");
    }

    /**
     * @notice Test statistics collection
     */
    function test_marketIntentStatistics() public {
        // Initially no rented tokens
        (uint256 rentedCount, uint256 violatingCount, uint256 offersOnRentedCount, uint256 proposalsOnRentedCount) = this.getRentedMarketIntentStatistics();

        assertEq(rentedCount, 0, "Should have no rented tokens initially");
        assertEq(violatingCount, 0, "Should have no violations initially");

        // Create a rental
        uint256 rentTotal = 30e18;
        vm.prank(handler.bob());
        vm.deal(handler.bob(), rentTotal);
        ipb.exec{value: rentTotal}(9, abi.encode(1, 1e18, 30, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(11, abi.encode(1, block.timestamp + 30 minutes));

        // Check statistics after rental
        (rentedCount, violatingCount, offersOnRentedCount, proposalsOnRentedCount) = this.getRentedMarketIntentStatistics();

        assertEq(rentedCount, 1, "Should have 1 rented token");
        assertEq(violatingCount, 0, "Should have no violations");
        assertEq(offersOnRentedCount, 0, "Should have no offers on rented tokens");
        assertEq(proposalsOnRentedCount, 0, "Should have no proposals on rented tokens");

        // Find violations (should be empty)
        uint256[] memory violations = this.findRentedTokensWithMarketIntents();
        assertEq(violations.length, 0, "Should find no violations");
    }
}