// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title M4_OffersProposalsStateConstraint - Invariant M4: Offers/Proposals Allowed State Constraint at Rest
 * @notice Ensures offers and rent proposals only exist on ACTIVE_AVAILABLE parcels
 * @dev Validates: If offers[tokenId].buyer != 0, then parcel.state == ACTIVE_AVAILABLE
 *                If rentProposals[tokenId].proposer != 0, then parcel.state == ACTIVE_AVAILABLE
 *      This pins the "only on AVAILABLE" rule and catches stale intents on LISTED or RENTED parcels.
 */
contract M4_OffersProposalsStateConstraint is Test {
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
     * @notice Invariant M4: Offers/Proposals State Constraint
     * @dev Checks that offers and rent proposals only exist on ACTIVE_AVAILABLE parcels
     */
    function invariant_offersProposalsStateConstraint() public view {
        uint256 maxTokenId = handler.getMaxTokenId();

        // Check all tokens that could have offers or rent proposals
        for (uint256 tokenId = 1; tokenId <= maxTokenId; tokenId++) {
            // Check offers
            try ipb.offers(tokenId) returns (address buyer, uint128, uint64) {
                if (buyer != address(0)) {
                    // Offer exists - parcel must be ACTIVE_AVAILABLE
                    try ipb.getParcel(tokenId) returns (
                        address, uint32, uint32, uint32, uint32, uint8 state,
                        address, uint64, uint64, uint120, uint64,
                        string memory, string memory, string memory, string memory
                    ) {
                        assertEq(
                            state, uint8(IPB.State.ACTIVE_AVAILABLE),
                            string(abi.encodePacked(
                                "M4 violated: Token ", vm.toString(tokenId),
                                " has offer but state is ", vm.toString(state),
                                " (expected ACTIVE_AVAILABLE=", vm.toString(uint8(IPB.State.ACTIVE_AVAILABLE)), ")"
                            ))
                        );
                    } catch {
                        assertTrue(false,
                            string(abi.encodePacked(
                                "M4 violated: Token ", vm.toString(tokenId),
                                " has offer but parcel does not exist"
                            ))
                        );
                    }
                }
            } catch {
                // No offer data accessible - this is fine
            }

            // Check rent proposals
            try ipb.rentProposals(tokenId) returns (address proposer, uint128, uint128, uint64, uint64) {
                if (proposer != address(0)) {
                    // Rent proposal exists - parcel must be ACTIVE_AVAILABLE
                    try ipb.getParcel(tokenId) returns (
                        address, uint32, uint32, uint32, uint32, uint8 state,
                        address, uint64, uint64, uint120, uint64,
                        string memory, string memory, string memory, string memory
                    ) {
                        assertEq(
                            state, uint8(IPB.State.ACTIVE_AVAILABLE),
                            string(abi.encodePacked(
                                "M4 violated: Token ", vm.toString(tokenId),
                                " has rent proposal but state is ", vm.toString(state),
                                " (expected ACTIVE_AVAILABLE=", vm.toString(uint8(IPB.State.ACTIVE_AVAILABLE)), ")"
                            ))
                        );
                    } catch {
                        assertTrue(false,
                            string(abi.encodePacked(
                                "M4 violated: Token ", vm.toString(tokenId),
                                " has rent proposal but parcel does not exist"
                            ))
                        );
                    }
                }
            } catch {
                // No rent proposal data accessible - this is fine
            }
        }
    }

    /**
     * @notice Get marketplace constraint validation details
     * @return tokensWithOffers Number of tokens with active offers
     * @return tokensWithRentProposals Number of tokens with active rent proposals
     * @return offerStateViolations Number of offers on non-AVAILABLE parcels
     * @return rentProposalStateViolations Number of rent proposals on non-AVAILABLE parcels
     */
    function getMarketplaceConstraintDetails() external view returns (
        uint256 tokensWithOffers,
        uint256 tokensWithRentProposals,
        uint256 offerStateViolations,
        uint256 rentProposalStateViolations
    ) {
        uint256 maxTokenId = handler.getMaxTokenId();

        for (uint256 tokenId = 1; tokenId <= maxTokenId; tokenId++) {
            // Check offers
            try ipb.offers(tokenId) returns (address buyer, uint128, uint64) {
                if (buyer != address(0)) {
                    tokensWithOffers++;

                    try ipb.getParcel(tokenId) returns (
                        address, uint32, uint32, uint32, uint32, uint8 state,
                        address, uint64, uint64, uint120, uint64,
                        string memory, string memory, string memory, string memory
                    ) {
                        if (state != uint8(IPB.State.ACTIVE_AVAILABLE)) {
                            offerStateViolations++;
                        }
                    } catch {
                        offerStateViolations++; // Offer on non-existent parcel
                    }
                }
            } catch {
                // No offer data
            }

            // Check rent proposals
            try ipb.rentProposals(tokenId) returns (address proposer, uint128, uint128, uint64, uint64) {
                if (proposer != address(0)) {
                    tokensWithRentProposals++;

                    try ipb.getParcel(tokenId) returns (
                        address, uint32, uint32, uint32, uint32, uint8 state,
                        address, uint64, uint64, uint120, uint64,
                        string memory, string memory, string memory, string memory
                    ) {
                        if (state != uint8(IPB.State.ACTIVE_AVAILABLE)) {
                            rentProposalStateViolations++;
                        }
                    } catch {
                        rentProposalStateViolations++; // Rent proposal on non-existent parcel
                    }
                }
            } catch {
                // No rent proposal data
            }
        }
    }

    /**
     * @notice Get detailed breakdown of marketplace intents by state
     * @return availableWithOffers Number of AVAILABLE parcels with offers
     * @return listedWithOffers Number of LISTED parcels with offers (violations)
     * @return rentedWithOffers Number of RENTED parcels with offers (violations)
     * @return availableWithRentProposals Number of AVAILABLE parcels with rent proposals
     * @return listedWithRentProposals Number of LISTED parcels with rent proposals (violations)
     * @return rentedWithRentProposals Number of RENTED parcels with rent proposals (violations)
     */
    function getMarketplaceIntentsByState() external view returns (
        uint256 availableWithOffers,
        uint256 listedWithOffers,
        uint256 rentedWithOffers,
        uint256 availableWithRentProposals,
        uint256 listedWithRentProposals,
        uint256 rentedWithRentProposals
    ) {
        uint256 maxTokenId = handler.getMaxTokenId();

        for (uint256 tokenId = 1; tokenId <= maxTokenId; tokenId++) {
            try ipb.getParcel(tokenId) returns (
                address, uint32, uint32, uint32, uint32, uint8 state,
                address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                // Check if token has offer
                try ipb.offers(tokenId) returns (address buyer, uint128, uint64) {
                    if (buyer != address(0)) {
                        if (state == uint8(IPB.State.ACTIVE_AVAILABLE)) {
                            availableWithOffers++;
                        } else if (state == uint8(IPB.State.ACTIVE_LISTED)) {
                            listedWithOffers++;
                        } else if (state == uint8(IPB.State.ACTIVE_RENTED)) {
                            rentedWithOffers++;
                        }
                    }
                } catch {
                    // No offer
                }

                // Check if token has rent proposal
                try ipb.rentProposals(tokenId) returns (address proposer, uint128, uint128, uint64, uint64) {
                    if (proposer != address(0)) {
                        if (state == uint8(IPB.State.ACTIVE_AVAILABLE)) {
                            availableWithRentProposals++;
                        } else if (state == uint8(IPB.State.ACTIVE_LISTED)) {
                            listedWithRentProposals++;
                        } else if (state == uint8(IPB.State.ACTIVE_RENTED)) {
                            rentedWithRentProposals++;
                        }
                    }
                } catch {
                    // No rent proposal
                }

            } catch {
                // Token doesn't exist - skip
            }
        }
    }

    /**
     * @notice Check if marketplace constraint is currently satisfied
     * @return isValid Whether all marketplace intents are on valid parcels
     * @return totalViolations Total number of constraint violations
     * @return reason Description of violations found
     */
    function checkMarketplaceConstraint() external view returns (
        bool isValid,
        uint256 totalViolations,
        string memory reason
    ) {
        (,, uint256 offerViolations, uint256 rentViolations) = this.getMarketplaceConstraintDetails();

        totalViolations = offerViolations + rentViolations;
        isValid = (totalViolations == 0);

        if (!isValid) {
            if (offerViolations > 0 && rentViolations > 0) {
                reason = string(abi.encodePacked(
                    vm.toString(offerViolations), " offer violations, ",
                    vm.toString(rentViolations), " rent proposal violations"
                ));
            } else if (offerViolations > 0) {
                reason = string(abi.encodePacked(vm.toString(offerViolations), " offer violations"));
            } else {
                reason = string(abi.encodePacked(vm.toString(rentViolations), " rent proposal violations"));
            }
        } else {
            reason = "All marketplace intents are on ACTIVE_AVAILABLE parcels";
        }
    }
}