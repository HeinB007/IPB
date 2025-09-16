// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title S2_InactiveStatesBurned - Invariant S2: Inactive States Imply Burned
 * @notice Ensures bidirectional relationship between inactive states and burned tokens
 * @dev Validates:
 *      - If state is INACTIVE_SUBDIVIDED or INACTIVE_MERGED then ownerOf(tokenId) == 0
 *      - If ownerOf(tokenId) != 0 then state is one of ACTIVE_*
 *      This is a bidirectional invariant ensuring perfect consistency
 */
contract S2_InactiveStatesBurned is Test {
    Handler public handler;
    IPB public ipb;

    // State constants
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
     * @notice Invariant S2: Inactive States Imply Burned (Bidirectional)
     * @dev Checks both directions of the inactive ⟺ burned relationship
     */
    function invariant_inactiveStatesBurned() public view {
        uint256 maxTokenId = ipb.nextTokenId();

        // Check all tokens that could potentially exist
        for (uint256 tokenId = 1; tokenId < maxTokenId; tokenId++) {
            _checkBidirectionalBurnState(tokenId);
        }
    }

    /**
     * @notice Check bidirectional relationship for a single token
     * @param tokenId The token ID to check
     */
    function _checkBidirectionalBurnState(uint256 tokenId) internal view {
        try ipb.ownerOf(tokenId) returns (address owner) {
            // Token exists (not burned)
            if (owner == address(0)) {
                // Owner is zero - token should have inactive state or be truly non-existent
                try ipb.getParcel(tokenId) returns (
                    address, uint32, uint32, uint32, uint32,
                    uint8 state, address, uint64, uint64, uint120, uint64,
                    string memory, string memory, string memory, string memory
                ) {
                    // If we can get parcel data, state should be inactive
                    assertTrue(
                        state == INACTIVE_SUBDIVIDED || state == INACTIVE_MERGED,
                        string(abi.encodePacked(
                            "S2 violated: Token ", vm.toString(tokenId),
                            " has ownerOf=0 but active state=", vm.toString(state)
                        ))
                    );
                } catch {
                    // Token data doesn't exist - this is acceptable for burned tokens
                }
            } else {
                // Owner is not zero - state should be active
                try ipb.getParcel(tokenId) returns (
                    address, uint32, uint32, uint32, uint32,
                    uint8 state, address, uint64, uint64, uint120, uint64,
                    string memory, string memory, string memory, string memory
                ) {
                    assertTrue(
                        state == ACTIVE_AVAILABLE || state == ACTIVE_LISTED || state == ACTIVE_RENTED,
                        string(abi.encodePacked(
                            "S2 violated: Token ", vm.toString(tokenId),
                            " has ownerOf!=0 but inactive state=", vm.toString(state)
                        ))
                    );
                } catch {
                    // If token has owner but no parcel data, this is a violation
                    assertTrue(
                        false,
                        string(abi.encodePacked(
                            "S2 violated: Token ", vm.toString(tokenId),
                            " has owner but no parcel data"
                        ))
                    );
                }
            }
        } catch {
            // ownerOf reverted - check if we can still get parcel data
            try ipb.getParcel(tokenId) returns (
                address, uint32, uint32, uint32, uint32,
                uint8 state, address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                // If we can get parcel data but ownerOf reverts, state should be inactive
                assertTrue(
                    state == INACTIVE_SUBDIVIDED || state == INACTIVE_MERGED,
                    string(abi.encodePacked(
                        "S2 violated: Token ", vm.toString(tokenId),
                        " has ownerOf revert but active state=", vm.toString(state)
                    ))
                );
            } catch {
                // Both ownerOf and getParcel revert - token doesn't exist, which is fine
            }
        }
    }

    /**
     * @notice Check if a token has correct burn-state relationship
     * @param tokenId The token ID to check
     * @return correct Whether the token has correct burn-state relationship
     */
    function hasCorrectBurnState(uint256 tokenId) external view returns (bool correct) {
        try ipb.ownerOf(tokenId) returns (address owner) {
            try ipb.getParcel(tokenId) returns (
                address, uint32, uint32, uint32, uint32,
                uint8 state, address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                if (owner == address(0)) {
                    // Burned token should have inactive state
                    return (state == INACTIVE_SUBDIVIDED || state == INACTIVE_MERGED);
                } else {
                    // Active token should have active state
                    return (state == ACTIVE_AVAILABLE || state == ACTIVE_LISTED || state == ACTIVE_RENTED);
                }
            } catch {
                // If owner exists but no parcel data, this is incorrect
                return (owner == address(0));
            }
        } catch {
            // ownerOf reverted
            try ipb.getParcel(tokenId) returns (
                address, uint32, uint32, uint32, uint32,
                uint8 state, address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                // If parcel exists but ownerOf reverts, should be inactive
                return (state == INACTIVE_SUBDIVIDED || state == INACTIVE_MERGED);
            } catch {
                // Both revert - token doesn't exist
                return true;
            }
        }
    }

    /**
     * @notice Get burn-state relationship statistics
     * @return totalChecked Total tokens checked
     * @return activeTokens Tokens with owners and active states
     * @return burnedSubdivided Burned tokens with SUBDIVIDED state
     * @return burnedMerged Burned tokens with MERGED state
     * @return violationCount Tokens violating the invariant
     */
    function getBurnStateStatistics() external view returns (
        uint256 totalChecked,
        uint256 activeTokens,
        uint256 burnedSubdivided,
        uint256 burnedMerged,
        uint256 violationCount
    ) {
        uint256 maxTokenId = ipb.nextTokenId();

        for (uint256 tokenId = 1; tokenId < maxTokenId; tokenId++) {
            totalChecked++;

            if (!this.hasCorrectBurnState(tokenId)) {
                violationCount++;
                continue;
            }

            try ipb.ownerOf(tokenId) returns (address owner) {
                if (owner != address(0)) {
                    activeTokens++;
                } else {
                    try ipb.getParcel(tokenId) returns (
                        address, uint32, uint32, uint32, uint32,
                        uint8 state, address, uint64, uint64, uint120, uint64,
                        string memory, string memory, string memory, string memory
                    ) {
                        if (state == INACTIVE_SUBDIVIDED) {
                            burnedSubdivided++;
                        } else if (state == INACTIVE_MERGED) {
                            burnedMerged++;
                        }
                    } catch {
                        // Token fully doesn't exist
                    }
                }
            } catch {
                // ownerOf reverted
                try ipb.getParcel(tokenId) returns (
                    address, uint32, uint32, uint32, uint32,
                    uint8 state, address, uint64, uint64, uint120, uint64,
                    string memory, string memory, string memory, string memory
                ) {
                    if (state == INACTIVE_SUBDIVIDED) {
                        burnedSubdivided++;
                    } else if (state == INACTIVE_MERGED) {
                        burnedMerged++;
                    }
                } catch {
                    // Both revert
                }
            }
        }
    }

    /**
     * @notice Find all tokens violating the burn-state relationship
     * @return violatingTokens Array of token IDs violating the invariant
     */
    function findBurnStateViolations() external view returns (uint256[] memory violatingTokens) {
        uint256 maxTokenId = ipb.nextTokenId();

        // First pass: count violations
        uint256 violationCount = 0;
        for (uint256 tokenId = 1; tokenId < maxTokenId; tokenId++) {
            if (!this.hasCorrectBurnState(tokenId)) {
                violationCount++;
            }
        }

        // Second pass: collect violations
        violatingTokens = new uint256[](violationCount);
        uint256 index = 0;

        for (uint256 tokenId = 1; tokenId < maxTokenId && index < violationCount; tokenId++) {
            if (!this.hasCorrectBurnState(tokenId)) {
                violatingTokens[index] = tokenId;
                index++;
            }
        }
    }

    /**
     * @notice Get detailed information about a token's burn-state relationship
     * @param tokenId The token ID to examine
     * @return exists Whether the token exists
     * @return hasOwner Whether the token has a non-zero owner
     * @return hasParcelData Whether the token has parcel data
     * @return state The token's state (if parcel data exists)
     * @return isCorrect Whether the burn-state relationship is correct
     */
    function examineTokenBurnState(uint256 tokenId) external view returns (
        bool exists,
        bool hasOwner,
        bool hasParcelData,
        uint8 state,
        bool isCorrect
    ) {
        try ipb.ownerOf(tokenId) returns (address owner) {
            exists = true;
            hasOwner = (owner != address(0));

            try ipb.getParcel(tokenId) returns (
                address, uint32, uint32, uint32, uint32,
                uint8 parcelState, address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                hasParcelData = true;
                state = parcelState;

                if (hasOwner) {
                    isCorrect = (state == ACTIVE_AVAILABLE || state == ACTIVE_LISTED || state == ACTIVE_RENTED);
                } else {
                    isCorrect = (state == INACTIVE_SUBDIVIDED || state == INACTIVE_MERGED);
                }
            } catch {
                hasParcelData = false;
                isCorrect = !hasOwner; // If no parcel data, owner should be zero
            }
        } catch {
            // ownerOf reverted
            exists = false;
            hasOwner = false;

            try ipb.getParcel(tokenId) returns (
                address, uint32, uint32, uint32, uint32,
                uint8 parcelState, address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                hasParcelData = true;
                state = parcelState;
                isCorrect = (state == INACTIVE_SUBDIVIDED || state == INACTIVE_MERGED);
            } catch {
                hasParcelData = false;
                isCorrect = true; // Token doesn't exist at all
            }
        }
    }

    /**
     * @notice Manual test for burn-state relationship after subdivision
     */
    function test_burnStateAfterSubdivision() public {
        // Subdivide genesis token
        uint256 fee = ipb.subdivideFeeNative();

        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1));

        // Check that token 1 is burned with SUBDIVIDED state
        (bool exists, bool hasOwner, bool hasParcelData, uint8 state, bool isCorrect) = this.examineTokenBurnState(1);

        assertTrue(hasParcelData, "Original token should still have parcel data");
        assertFalse(hasOwner, "Original token should have no owner");
        assertEq(state, INACTIVE_SUBDIVIDED, "Original token should be SUBDIVIDED");
        assertTrue(isCorrect, "Original token should have correct burn-state relationship");

        // Check that children are active
        for (uint256 i = 2; i <= 5; i++) {
            (exists, hasOwner, hasParcelData, state, isCorrect) = this.examineTokenBurnState(i);

            assertTrue(hasOwner, "Child token should have owner");
            assertTrue(hasParcelData, "Child token should have parcel data");
            assertEq(state, ACTIVE_AVAILABLE, "Child token should be AVAILABLE");
            assertTrue(isCorrect, "Child token should have correct burn-state relationship");
        }
    }

    /**
     * @notice Manual test for burn-state relationship after merge
     */
    function test_burnStateAfterMerge() public {
        // First subdivide to create children
        uint256 fee = ipb.subdivideFeeNative();

        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1));

        // Then merge them back
        uint256 mergeFee = ipb.mergeFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, mergeFee);
        ipb.exec{value: mergeFee}(21, abi.encode(2, 3, 4, 5));

        // Check that children are burned with MERGED state
        for (uint256 i = 2; i <= 5; i++) {
            (bool exists, bool hasOwner, bool hasParcelData, uint8 state, bool isCorrect) = this.examineTokenBurnState(i);

            assertTrue(hasParcelData, "Child token should still have parcel data");
            assertFalse(hasOwner, "Child token should have no owner");
            assertEq(state, INACTIVE_MERGED, "Child token should be MERGED");
            assertTrue(isCorrect, "Child token should have correct burn-state relationship");
        }

        // Check that new parent is active
        uint256 newTokenId = ipb.nextTokenId() - 1;
        (bool exists, bool hasOwner, bool hasParcelData, uint8 state, bool isCorrect) = this.examineTokenBurnState(newTokenId);

        assertTrue(hasOwner, "New parent should have owner");
        assertTrue(hasParcelData, "New parent should have parcel data");
        assertEq(state, ACTIVE_AVAILABLE, "New parent should be AVAILABLE");
        assertTrue(isCorrect, "New parent should have correct burn-state relationship");
    }

    /**
     * @notice Test burn-state consistency across multiple operations
     */
    function test_burnStateConsistencyMultipleOps() public {
        uint256 fee = ipb.subdivideFeeNative();

        // Multiple subdivisions
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1)); // Subdivide genesis

        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(2)); // Subdivide first child

        // Check statistics
        (uint256 totalChecked, uint256 activeTokens, uint256 burnedSubdivided, uint256 burnedMerged, uint256 violationCount) = this.getBurnStateStatistics();

        assertGt(totalChecked, 0, "Should have checked some tokens");
        assertGt(activeTokens, 0, "Should have some active tokens");
        assertGt(burnedSubdivided, 0, "Should have some subdivided tokens");
        assertEq(violationCount, 0, "Should have no violations");

        // Verify no violations found
        uint256[] memory violations = this.findBurnStateViolations();
        assertEq(violations.length, 0, "Should find no violations");
    }

    /**
     * @notice Test edge cases for burn-state relationship
     */
    function test_burnStateEdgeCases() public {
        // Test with non-existent token
        (bool exists, bool hasOwner, bool hasParcelData, uint8 state, bool isCorrect) = this.examineTokenBurnState(999999);

        assertFalse(exists, "Non-existent token should not exist");
        assertFalse(hasOwner, "Non-existent token should have no owner");
        assertFalse(hasParcelData, "Non-existent token should have no parcel data");
        assertTrue(isCorrect, "Non-existent token should be considered correct");

        // Test correct burn state check
        assertTrue(this.hasCorrectBurnState(999999), "Non-existent token should have correct burn state");
        assertTrue(this.hasCorrectBurnState(1), "Genesis token should have correct burn state");
    }
}