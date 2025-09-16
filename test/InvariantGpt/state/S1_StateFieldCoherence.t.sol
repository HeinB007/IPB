// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title S1_StateFieldCoherence - Invariant S1: State/Fields Coherence
 * @notice Ensures that parcel fields are consistent with their state
 * @dev Validates state-specific field constraints:
 *      - ACTIVE_AVAILABLE: tenant == 0, rentalExpiry == 0, listPrice == 0, listExpiry == 0
 *      - ACTIVE_LISTED: tenant == 0, rentalExpiry == 0, listPrice > 0, listExpiry > 0
 *      - ACTIVE_RENTED: tenant != 0, rentalExpiry > 0, listPrice == 0, listExpiry == 0
 */
contract S1_StateFieldCoherence is Test {
    Handler public handler;
    IPB public ipb;

    // State constants from IPB contract
    uint8 public constant STATE_NONE = 0;
    uint8 public constant ACTIVE_AVAILABLE = 1;
    uint8 public constant ACTIVE_LISTED = 2;
    uint8 public constant ACTIVE_RENTED = 3;
    uint8 public constant INACTIVE_SUBDIVIDED = 4;
    uint8 public constant INACTIVE_MERGED = 5;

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
     * @notice Invariant S1: State/Fields Coherence
     * @dev Checks that all active tokens have fields consistent with their state
     */
    function invariant_stateFieldCoherence() public view {
        uint256[] memory activeTokens = handler.getActiveTokenIds();

        for (uint256 i = 0; i < activeTokens.length; i++) {
            uint256 tokenId = activeTokens[i];

            try ipb.getParcel(tokenId) returns (
                address owner,
                uint32, uint32, uint32, uint32,
                uint8 state,
                address tenant,
                uint64 rentalExpiry,
                uint64,
                uint120 listPrice,
                uint64 listExpiry,
                string memory, string memory, string memory, string memory
            ) {
                // Skip if token is not actually active
                if (owner == address(0)) continue;

                if (state == ACTIVE_AVAILABLE) {
                    _validateAvailableState(tokenId, tenant, rentalExpiry, listPrice, listExpiry);
                } else if (state == ACTIVE_LISTED) {
                    _validateListedState(tokenId, tenant, rentalExpiry, listPrice, listExpiry);
                } else if (state == ACTIVE_RENTED) {
                    _validateRentedState(tokenId, tenant, rentalExpiry, listPrice, listExpiry);
                } else {
                    // Inactive states should not be in active token list
                    assertTrue(
                        false,
                        string(abi.encodePacked(
                            "S1 violated: Token ", vm.toString(tokenId),
                            " has inactive state ", vm.toString(state), " but is in active list"
                        ))
                    );
                }
            } catch {
                // Token might be burned during iteration
                continue;
            }
        }
    }

    /**
     * @notice Validate ACTIVE_AVAILABLE state requirements
     */
    function _validateAvailableState(
        uint256 tokenId,
        address tenant,
        uint64 rentalExpiry,
        uint120 listPrice,
        uint64 listExpiry
    ) internal pure {
        assertEq(
            tenant, address(0),
            string(abi.encodePacked(
                "S1 violated: AVAILABLE token ", vm.toString(tokenId),
                " has non-zero tenant"
            ))
        );

        assertEq(
            rentalExpiry, 0,
            string(abi.encodePacked(
                "S1 violated: AVAILABLE token ", vm.toString(tokenId),
                " has non-zero rentalExpiry"
            ))
        );

        assertEq(
            listPrice, 0,
            string(abi.encodePacked(
                "S1 violated: AVAILABLE token ", vm.toString(tokenId),
                " has non-zero listPrice"
            ))
        );

        assertEq(
            listExpiry, 0,
            string(abi.encodePacked(
                "S1 violated: AVAILABLE token ", vm.toString(tokenId),
                " has non-zero listExpiry"
            ))
        );
    }

    /**
     * @notice Validate ACTIVE_LISTED state requirements
     */
    function _validateListedState(
        uint256 tokenId,
        address tenant,
        uint64 rentalExpiry,
        uint120 listPrice,
        uint64 listExpiry
    ) internal pure {
        assertEq(
            tenant, address(0),
            string(abi.encodePacked(
                "S1 violated: LISTED token ", vm.toString(tokenId),
                " has non-zero tenant"
            ))
        );

        assertEq(
            rentalExpiry, 0,
            string(abi.encodePacked(
                "S1 violated: LISTED token ", vm.toString(tokenId),
                " has non-zero rentalExpiry"
            ))
        );

        assertGt(
            listPrice, 0,
            string(abi.encodePacked(
                "S1 violated: LISTED token ", vm.toString(tokenId),
                " has zero listPrice"
            ))
        );

        assertGt(
            listExpiry, 0,
            string(abi.encodePacked(
                "S1 violated: LISTED token ", vm.toString(tokenId),
                " has zero listExpiry"
            ))
        );
    }

    /**
     * @notice Validate ACTIVE_RENTED state requirements
     */
    function _validateRentedState(
        uint256 tokenId,
        address tenant,
        uint64 rentalExpiry,
        uint120 listPrice,
        uint64 listExpiry
    ) internal pure {
        assertTrue(
            tenant != address(0),
            string(abi.encodePacked(
                "S1 violated: RENTED token ", vm.toString(tokenId),
                " has zero tenant"
            ))
        );

        assertGt(
            rentalExpiry, 0,
            string(abi.encodePacked(
                "S1 violated: RENTED token ", vm.toString(tokenId),
                " has zero rentalExpiry"
            ))
        );

        assertEq(
            listPrice, 0,
            string(abi.encodePacked(
                "S1 violated: RENTED token ", vm.toString(tokenId),
                " has non-zero listPrice"
            ))
        );

        assertEq(
            listExpiry, 0,
            string(abi.encodePacked(
                "S1 violated: RENTED token ", vm.toString(tokenId),
                " has non-zero listExpiry"
            ))
        );
    }

    /**
     * @notice Check if a specific token has coherent state/fields
     * @param tokenId The token ID to check
     * @return coherent Whether the token has coherent state/fields
     */
    function hasCoherentStateFields(uint256 tokenId) external view returns (bool coherent) {
        try ipb.getParcel(tokenId) returns (
            address owner,
            uint32, uint32, uint32, uint32,
            uint8 state,
            address tenant,
            uint64 rentalExpiry,
            uint64,
            uint120 listPrice,
            uint64 listExpiry,
            string memory, string memory, string memory, string memory
        ) {
            if (owner == address(0)) return false;

            if (state == ACTIVE_AVAILABLE) {
                return (tenant == address(0) && rentalExpiry == 0 && listPrice == 0 && listExpiry == 0);
            } else if (state == ACTIVE_LISTED) {
                return (tenant == address(0) && rentalExpiry == 0 && listPrice > 0 && listExpiry > 0);
            } else if (state == ACTIVE_RENTED) {
                return (tenant != address(0) && rentalExpiry > 0 && listPrice == 0 && listExpiry == 0);
            } else {
                // Inactive states - not expected in active token list
                return false;
            }
        } catch {
            return false;
        }
    }

    /**
     * @notice Get state coherence statistics
     * @return totalCount Total active tokens checked
     * @return availableCount Tokens in AVAILABLE state
     * @return listedCount Tokens in LISTED state
     * @return rentedCount Tokens in RENTED state
     * @return incoherentCount Tokens with incoherent state/fields
     */
    function getStateCoherenceStatistics() external view returns (
        uint256 totalCount,
        uint256 availableCount,
        uint256 listedCount,
        uint256 rentedCount,
        uint256 incoherentCount
    ) {
        uint256[] memory activeTokens = handler.getActiveTokenIds();
        totalCount = activeTokens.length;

        for (uint256 i = 0; i < activeTokens.length; i++) {
            uint256 tokenId = activeTokens[i];

            try ipb.getParcel(tokenId) returns (
                address owner,
                uint32, uint32, uint32, uint32,
                uint8 state,
                address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                if (owner == address(0)) continue;

                if (state == ACTIVE_AVAILABLE) {
                    availableCount++;
                } else if (state == ACTIVE_LISTED) {
                    listedCount++;
                } else if (state == ACTIVE_RENTED) {
                    rentedCount++;
                }

                if (!this.hasCoherentStateFields(tokenId)) {
                    incoherentCount++;
                }
            } catch {
                continue;
            }
        }
    }

    /**
     * @notice Find all tokens with incoherent state/fields
     * @return incoherentTokens Array of token IDs with incoherent state/fields
     */
    function findIncoherentTokens() external view returns (uint256[] memory incoherentTokens) {
        uint256[] memory activeTokens = handler.getActiveTokenIds();

        // First pass: count incoherent tokens
        uint256 incoherentCount = 0;
        for (uint256 i = 0; i < activeTokens.length; i++) {
            if (!this.hasCoherentStateFields(activeTokens[i])) {
                incoherentCount++;
            }
        }

        // Second pass: collect incoherent tokens
        incoherentTokens = new uint256[](incoherentCount);
        uint256 index = 0;

        for (uint256 i = 0; i < activeTokens.length && index < incoherentCount; i++) {
            uint256 tokenId = activeTokens[i];
            if (!this.hasCoherentStateFields(tokenId)) {
                incoherentTokens[index] = tokenId;
                index++;
            }
        }
    }

    /**
     * @notice Manual test for state coherence after listing
     */
    function test_stateCoherenceAfterListing() public {
        // List genesis token
        uint120 price = 100e18;
        uint64 duration = 30 days;

        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(3, abi.encode(1, price, duration, block.timestamp + 1 hours));

        // Check coherence
        assertTrue(this.hasCoherentStateFields(1), "Token should have coherent state after listing");

        // Check specific fields
        (, , , , , uint8 state, address tenant, uint64 rentalExpiry, , uint120 listPrice, uint64 listExpiry, , , , ) = ipb.getParcel(1);

        assertEq(state, ACTIVE_LISTED, "Should be in LISTED state");
        assertEq(tenant, address(0), "Should have no tenant");
        assertEq(rentalExpiry, 0, "Should have no rental expiry");
        assertEq(listPrice, price, "Should have correct list price");
        assertGt(listExpiry, block.timestamp, "Should have future list expiry");
    }

    /**
     * @notice Manual test for state coherence after rental
     */
    function test_stateCoherenceAfterRental() public {
        // Create a rent proposal and accept it
        uint128 dailyRate = 1e18;
        uint64 daysCount = 30;
        uint256 total = uint256(dailyRate) * uint256(daysCount);

        vm.prank(handler.bob());
        vm.deal(handler.bob(), total);
        ipb.exec{value: total}(9, abi.encode(1, dailyRate, daysCount, block.timestamp + 1 hours, block.timestamp + 1 hours));

        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(11, abi.encode(1, block.timestamp + 1 hours));

        // Check coherence
        assertTrue(this.hasCoherentStateFields(1), "Token should have coherent state after rental");

        // Check specific fields
        (, , , , , uint8 state, address tenant, uint64 rentalExpiry, , uint120 listPrice, uint64 listExpiry, , , , ) = ipb.getParcel(1);

        assertEq(state, ACTIVE_RENTED, "Should be in RENTED state");
        assertEq(tenant, handler.bob(), "Should have correct tenant");
        assertGt(rentalExpiry, block.timestamp, "Should have future rental expiry");
        assertEq(listPrice, 0, "Should have no list price");
        assertEq(listExpiry, 0, "Should have no list expiry");
    }

    /**
     * @notice Manual test for state coherence transitions
     */
    function test_stateCoherenceTransitions() public {
        // Start with AVAILABLE state
        assertTrue(this.hasCoherentStateFields(1), "Genesis token should start coherent");

        // List it
        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(3, abi.encode(1, 100e18, 30 days, block.timestamp + 1 hours));
        assertTrue(this.hasCoherentStateFields(1), "Should be coherent after listing");

        // Cancel listing
        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(4, abi.encode(1));
        assertTrue(this.hasCoherentStateFields(1), "Should be coherent after canceling listing");

        // Create and accept rental
        uint256 total = 30e18;
        vm.prank(handler.bob());
        vm.deal(handler.bob(), total);
        ipb.exec{value: total}(9, abi.encode(1, 1e18, 30, block.timestamp + 1 hours, block.timestamp + 1 hours));

        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(11, abi.encode(1, block.timestamp + 1 hours));
        assertTrue(this.hasCoherentStateFields(1), "Should be coherent after accepting rental");

        // End rental (as tenant)
        vm.prank(handler.bob());
        ipb.exec(12, abi.encode(1));
        assertTrue(this.hasCoherentStateFields(1), "Should be coherent after ending rental");

        // Final check - should be back to AVAILABLE
        (, , , , , uint8 finalState, , , , , , , , , ) = ipb.getParcel(1);
        assertEq(finalState, ACTIVE_AVAILABLE, "Should be back to AVAILABLE state");
    }

    /**
     * @notice Test edge cases for state coherence
     */
    function test_stateCoherenceEdgeCases() public {
        // Test with non-existent token
        assertFalse(this.hasCoherentStateFields(999999), "Non-existent token should not be coherent");

        // Test coherence statistics
        (uint256 totalCount, uint256 availableCount, uint256 listedCount, uint256 rentedCount, uint256 incoherentCount) = this.getStateCoherenceStatistics();

        assertEq(totalCount, 1, "Should have 1 total token initially");
        assertEq(availableCount, 1, "Should have 1 available token initially");
        assertEq(listedCount, 0, "Should have 0 listed tokens initially");
        assertEq(rentedCount, 0, "Should have 0 rented tokens initially");
        assertEq(incoherentCount, 0, "Should have 0 incoherent tokens initially");

        // Test finding incoherent tokens
        uint256[] memory incoherent = this.findIncoherentTokens();
        assertEq(incoherent.length, 0, "Should find no incoherent tokens initially");
    }
}