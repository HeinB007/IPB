// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title E2_MergeEventCorrectness - Invariant E2: Merge Event Correctness
 * @notice Ensures that Merge events accurately reflect the merged parcel geometry
 * @dev Validates: Event data matches actual merged parcel geometry and burned children
 *      This ensures event integrity for off-chain indexing and monitoring
 */
contract E2_MergeEventCorrectness is Test {
    Handler public handler;
    IPB public ipb;

    address public alice;
    address public feeRecipient;

    // Event validation now uses Handler.mergeEvents instead of local capture

    function setUp() public {
        alice = tx.origin;
        feeRecipient = makeAddr("feeRecipient");
        ipb = new IPB(alice, feeRecipient);
        handler = new Handler(ipb);
        targetContract(address(handler));
    }

    /**
     * @notice Invariant E2: Merge Event Correctness
     * @dev Checks that merge events tracked by Handler accurately reflect merged parcel geometry
     */
    function invariant_mergeEventCorrectness() public view {
        // Now properly validate events tracked by the Handler during fuzzing
        uint256 eventCount = handler.getMergeEventCount();

        for (uint256 i = 0; i < eventCount; i++) {
            Handler.MergeData memory evt = handler.getMergeEvent(i);

            // Verify new merged token exists and has correct properties
            try ipb.getParcel(evt.parentId) returns (
                address, uint32 nx1, uint32 ny1, uint32 nx2, uint32 ny2, uint8 newState,
                address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                // New token should be active
                assertTrue(
                    newState == uint8(IPB.State.ACTIVE_AVAILABLE) ||
                    newState == uint8(IPB.State.ACTIVE_LISTED) ||
                    newState == uint8(IPB.State.ACTIVE_RENTED),
                    string(abi.encodePacked(
                        "E2 violated: Merged token ", vm.toString(evt.parentId),
                        " should be active, got state ", vm.toString(newState)
                    ))
                );

                // Calculate expected bounds from child tokens
                uint32 minX = type(uint32).max;
                uint32 minY = type(uint32).max;
                uint32 maxX = 0;
                uint32 maxY = 0;
                uint256 totalChildArea = 0;
                uint256 validChildCount = 0;

                // Analyze child tokens to determine expected merged bounds
                for (uint256 j = 0; j < 4; j++) {
                    uint256 childId = evt.childIds[j];

                    try ipb.getParcel(childId) returns (
                        address, uint32 cx1, uint32 cy1, uint32 cx2, uint32 cy2, uint8 childState,
                        address, uint64, uint64, uint120, uint64,
                        string memory, string memory, string memory, string memory
                    ) {
                        // Child should be INACTIVE_MERGED after successful merge
                        assertTrue(
                            childState == uint8(IPB.State.INACTIVE_MERGED),
                            string(abi.encodePacked(
                                "E2 violated: Child token ", vm.toString(childId),
                                " should be INACTIVE_MERGED, got state ", vm.toString(childState)
                            ))
                        );

                        // Track bounds and area
                        if (cx1 < minX) minX = cx1;
                        if (cy1 < minY) minY = cy1;
                        if (cx2 > maxX) maxX = cx2;
                        if (cy2 > maxY) maxY = cy2;

                        totalChildArea += uint256(cx2 - cx1) * uint256(cy2 - cy1);
                        validChildCount++;

                    } catch {
                        // Child token data not accessible - this could happen if it was burned
                        // But we should still be able to validate the merge result
                    }
                }

                // If we have valid child data, verify merged geometry makes sense
                if (validChildCount > 0) {
                    // Merged token should encompass the bounding box of all children
                    assertTrue(
                        nx1 <= minX && ny1 <= minY && nx2 >= maxX && ny2 >= maxY,
                        string(abi.encodePacked(
                            "E2 violated: Merged token ", vm.toString(evt.parentId),
                            " bounds (", vm.toString(nx1), ",", vm.toString(ny1),
                            ")-(", vm.toString(nx2), ",", vm.toString(ny2),
                            ") don't encompass child bounds (", vm.toString(minX), ",", vm.toString(minY),
                            ")-(", vm.toString(maxX), ",", vm.toString(maxY), ")"
                        ))
                    );

                    // Area conservation: merged area should equal sum of child areas
                    uint256 mergedArea = uint256(nx2 - nx1) * uint256(ny2 - ny1);
                    assertEq(
                        mergedArea, totalChildArea,
                        string(abi.encodePacked(
                            "E2 violated: Merged token ", vm.toString(evt.parentId),
                            " area ", vm.toString(mergedArea), " != sum of child areas ", vm.toString(totalChildArea)
                        ))
                    );
                }

            } catch {
                assertTrue(false,
                    string(abi.encodePacked(
                        "E2 violated: Merged token ", vm.toString(evt.parentId),
                        " from merge event does not exist"
                    ))
                );
            }

            // Verify child tokens have proper state (should be burned or marked as merged)
            for (uint256 j = 0; j < 4; j++) {
                uint256 childId = evt.childIds[j];

                try ipb.ownerOf(childId) returns (address owner) {
                    // If token still has an owner, it should be marked as INACTIVE_MERGED
                    if (owner != address(0)) {
                        try ipb.getParcel(childId) returns (
                            address, uint32, uint32, uint32, uint32, uint8 childState,
                            address, uint64, uint64, uint120, uint64,
                            string memory, string memory, string memory, string memory
                        ) {
                            assertTrue(
                                childState == uint8(IPB.State.INACTIVE_MERGED),
                                string(abi.encodePacked(
                                    "E2 violated: Child token ", vm.toString(childId),
                                    " should be INACTIVE_MERGED after merge, got state ", vm.toString(childState)
                                ))
                            );
                        } catch {
                            // Child data not accessible but owner exists - this is suspicious
                            assertTrue(false,
                                string(abi.encodePacked(
                                    "E2 violated: Child token ", vm.toString(childId),
                                    " has owner but no parcel data after merge"
                                ))
                            );
                        }
                    }
                } catch {
                    // Child token burned - this is acceptable for merged tokens
                }
            }
        }
    }

    /**
     * @notice Get merge event validation summary using Handler events
     * @return eventCount Number of merge events tracked
     * @return validEvents Number of events with valid merged tokens
     * @return totalChildrenChecked Total child tokens analyzed
     */
    function getMergeEventSummary() external view returns (
        uint256 eventCount,
        uint256 validEvents,
        uint256 totalChildrenChecked
    ) {
        eventCount = handler.getMergeEventCount();

        for (uint256 i = 0; i < eventCount; i++) {
            Handler.MergeData memory evt = handler.getMergeEvent(i);
            bool isValid = true;

            // Check if merged token exists
            try ipb.getParcel(evt.parentId) returns (
                address, uint32, uint32, uint32, uint32, uint8 state,
                address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                if (state == uint8(IPB.State.ACTIVE_AVAILABLE) ||
                    state == uint8(IPB.State.ACTIVE_LISTED) ||
                    state == uint8(IPB.State.ACTIVE_RENTED)) {
                    // Merged token is properly active
                } else {
                    isValid = false;
                }
            } catch {
                isValid = false;
            }

            // Check child tokens
            for (uint256 j = 0; j < 4; j++) {
                totalChildrenChecked++;
            }

            if (isValid) {
                validEvents++;
            }
        }
    }
}