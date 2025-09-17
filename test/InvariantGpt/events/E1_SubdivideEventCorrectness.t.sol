// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title E1_SubdivideEventCorrectness - Invariant E1: Subdivide Event Correctness
 * @notice Ensures that Subdivide events contain correct geometric data matching resulting parcels
 * @dev Validates: Event data matches actual parcel geometry after subdivision
 *      This ensures event integrity for off-chain indexing and monitoring
 */
contract E1_SubdivideEventCorrectness is Test {
    Handler public handler;
    IPB public ipb;

    address public alice;
    address public feeRecipient;

    // Event validation now uses Handler.subdivideEvents instead of local capture

    function setUp() public {
        alice = tx.origin;
        feeRecipient = makeAddr("feeRecipient");
        ipb = new IPB(alice, feeRecipient);
        handler = new Handler(ipb);
        targetContract(address(handler));
    }

    /**
     * @notice Invariant E1: Subdivide Event Correctness
     * @dev Checks that subdivision events tracked by Handler match actual parcel geometry
     */
    function invariant_subdivideEventCorrectness() public view {
        // Now properly validate events tracked by the Handler during fuzzing
        uint256 eventCount = handler.getSubdivideEventCount();

        for (uint256 i = 0; i < eventCount; i++) {
            Handler.SubdivideData memory evt = handler.getSubdivideEvent(i);

            // Get parent parcel data to establish bounds
            try ipb.getParcel(evt.parentId) returns (
                address, uint32 px1, uint32 py1, uint32 px2, uint32 py2, uint8 parentState,
                address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                // Parent should be inactive after subdivision
                assertTrue(
                    parentState == uint8(IPB.State.INACTIVE_SUBDIVIDED),
                    string(abi.encodePacked(
                        "E1 violated: Parent token ", vm.toString(evt.parentId),
                        " should be INACTIVE_SUBDIVIDED, got state ", vm.toString(parentState)
                    ))
                );

                // Verify all 4 child tokens exist and have correct geometry
                for (uint256 j = 0; j < 4; j++) {
                    uint256 childId = evt.childIds[j];

                    try ipb.getParcel(childId) returns (
                        address, uint32 cx1, uint32 cy1, uint32 cx2, uint32 cy2, uint8 childState,
                        address, uint64, uint64, uint120, uint64,
                        string memory, string memory, string memory, string memory
                    ) {
                        // Child should be active
                        assertTrue(
                            childState == uint8(IPB.State.ACTIVE_AVAILABLE) ||
                            childState == uint8(IPB.State.ACTIVE_LISTED) ||
                            childState == uint8(IPB.State.ACTIVE_RENTED),
                            string(abi.encodePacked(
                                "E1 violated: Child token ", vm.toString(childId),
                                " should be active, got state ", vm.toString(childState)
                            ))
                        );

                        // Child coordinates should be within parent bounds
                        assertTrue(
                            cx1 >= px1 && cx2 <= px2 && cy1 >= py1 && cy2 <= py2,
                            string(abi.encodePacked(
                                "E1 violated: Child token ", vm.toString(childId),
                                " coordinates (", vm.toString(cx1), ",", vm.toString(cy1),
                                ")-(", vm.toString(cx2), ",", vm.toString(cy2),
                                ") outside parent bounds (", vm.toString(px1), ",", vm.toString(py1),
                                ")-(", vm.toString(px2), ",", vm.toString(py2), ")"
                            ))
                        );

                        // Each child should be exactly 1/4 the area of the parent
                        uint256 parentArea = uint256(px2 - px1) * uint256(py2 - py1);
                        uint256 childArea = uint256(cx2 - cx1) * uint256(cy2 - cy1);
                        assertEq(
                            childArea * 4, parentArea,
                            string(abi.encodePacked(
                                "E1 violated: Child token ", vm.toString(childId),
                                " area ", vm.toString(childArea), " * 4 != parent area ", vm.toString(parentArea)
                            ))
                        );

                    } catch {
                        assertTrue(false,
                            string(abi.encodePacked(
                                "E1 violated: Child token ", vm.toString(childId),
                                " from subdivision event does not exist"
                            ))
                        );
                    }
                }

            } catch {
                // Parent doesn't exist - this could be valid if it was burned,
                // but we should still verify children are properly tracked
                for (uint256 j = 0; j < 4; j++) {
                    uint256 childId = evt.childIds[j];
                    try ipb.ownerOf(childId) returns (address) {
                        // Child exists, which means subdivision succeeded
                        // This is acceptable even if parent data is not accessible
                    } catch {
                        assertTrue(false,
                            string(abi.encodePacked(
                                "E1 violated: Neither parent ", vm.toString(evt.parentId),
                                " nor child ", vm.toString(childId), " exist"
                            ))
                        );
                    }
                }
            }
        }
    }

    /**
     * @notice Get detailed event validation results using Handler events
     * @return eventCount Number of subdivision events tracked
     * @return validCount Number of valid events
     * @return totalChildrenChecked Total number of children validated
     */
    function getEventValidationDetails() external view returns (
        uint256 eventCount,
        uint256 validCount,
        uint256 totalChildrenChecked
    ) {
        eventCount = handler.getSubdivideEventCount();

        for (uint256 i = 0; i < eventCount; i++) {
            Handler.SubdivideData memory evt = handler.getSubdivideEvent(i);
            bool isValidEvent = true;

            // Check all children exist and are valid
            for (uint256 j = 0; j < 4; j++) {
                uint256 childId = evt.childIds[j];
                totalChildrenChecked++;

                try ipb.getParcel(childId) returns (
                    address, uint32, uint32, uint32, uint32, uint8 state,
                    address, uint64, uint64, uint120, uint64,
                    string memory, string memory, string memory, string memory
                ) {
                    if (state == uint8(IPB.State.ACTIVE_AVAILABLE) ||
                        state == uint8(IPB.State.ACTIVE_LISTED) ||
                        state == uint8(IPB.State.ACTIVE_RENTED)) {
                        // Child is properly active
                    } else {
                        isValidEvent = false;
                    }
                } catch {
                    // Child doesn't exist
                    isValidEvent = false;
                }
            }

            if (isValidEvent) {
                validCount++;
            }
        }
    }
}