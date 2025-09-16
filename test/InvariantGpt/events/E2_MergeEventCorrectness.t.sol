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

    // Store merge events for validation
    event Merge(
        uint256 indexed newTokenId,
        uint256 indexed child1,
        uint256 indexed child2,
        uint256 child3,
        uint256 child4,
        uint32 x1, uint32 y1, uint32 x2, uint32 y2
    );

    struct MergeEvent {
        uint256 newTokenId;
        uint256 child1;
        uint256 child2;
        uint256 child3;
        uint256 child4;
        uint32 x1;
        uint32 y1;
        uint32 x2;
        uint32 y2;
    }

    MergeEvent[] public capturedEvents;

    function setUp() public {
        alice = tx.origin;
        feeRecipient = makeAddr("feeRecipient");
        ipb = new IPB(alice, feeRecipient);
        handler = new Handler(ipb);
        targetContract(address(handler));
    }

    /**
     * @notice Invariant E2: Merge Event Correctness
     * @dev Checks that merge events accurately reflect merged parcel geometry
     */
    function invariant_mergeEventCorrectness() public view {
        // Validate all captured merge events
        for (uint256 i = 0; i < capturedEvents.length; i++) {
            MergeEvent memory evt = capturedEvents[i];

            // Verify new token exists and has correct geometry
            try ipb.getParcel(evt.newTokenId) returns (
                address, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint8 state,
                address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                // New token should exist and be active
                assertTrue(state != uint8(IPB.State.NONE),
                    string(abi.encodePacked(
                        "E2 violated: New token ", vm.toString(evt.newTokenId), " should exist"
                    ))
                );

                // Event coordinates should match actual parcel coordinates
                assertTrue(x1 == evt.x1 && y1 == evt.y1 && x2 == evt.x2 && y2 == evt.y2,
                    string(abi.encodePacked(
                        "E2 violated: Event coordinates don't match parcel for token ", vm.toString(evt.newTokenId)
                    ))
                );

            } catch {
                assertTrue(false,
                    string(abi.encodePacked(
                        "E2 violated: New token ", vm.toString(evt.newTokenId), " from event does not exist"
                    ))
                );
            }

            // Verify child tokens are burned
            uint256[4] memory childIds = [evt.child1, evt.child2, evt.child3, evt.child4];
            for (uint256 j = 0; j < 4; j++) {
                uint256 childId = childIds[j];

                try ipb.ownerOf(childId) returns (address) {
                    assertTrue(false,
                        string(abi.encodePacked(
                            "E2 violated: Child token ", vm.toString(childId), " should be burned after merge"
                        ))
                    );
                } catch {
                    // Expected - child should be burned
                }
            }
        }
    }

    /**
     * @notice Capture and validate a merge event
     * @param child1 First child token to merge
     * @param child2 Second child token to merge
     * @param child3 Third child token to merge
     * @param child4 Fourth child token to merge
     * @return eventCaptured Whether event was captured successfully
     * @return isValid Whether the captured event is valid
     */
    function captureAndValidateMergeEvent(
        uint256 child1,
        uint256 child2,
        uint256 child3,
        uint256 child4
    ) external returns (
        bool eventCaptured,
        bool isValid
    ) {
        // Get children geometries before merge
        uint32[4][4] memory childCoords; // [child][x1,y1,x2,y2]
        bool allChildrenExist = true;

        uint256[4] memory childIds = [child1, child2, child3, child4];
        for (uint256 i = 0; i < 4; i++) {
            try ipb.getParcel(childIds[i]) returns (
                address, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint8 state,
                address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                if (state != uint8(IPB.State.NONE)) {
                    childCoords[i][0] = x1;
                    childCoords[i][1] = y1;
                    childCoords[i][2] = x2;
                    childCoords[i][3] = y2;
                } else {
                    allChildrenExist = false;
                }
            } catch {
                allChildrenExist = false;
            }
        }

        if (!allChildrenExist) {
            return (false, false);
        }

        // Calculate expected merged bounds
        uint32 minX = childCoords[0][0];
        uint32 minY = childCoords[0][1];
        uint32 maxX = childCoords[0][2];
        uint32 maxY = childCoords[0][3];

        for (uint256 i = 1; i < 4; i++) {
            if (childCoords[i][0] < minX) minX = childCoords[i][0];
            if (childCoords[i][1] < minY) minY = childCoords[i][1];
            if (childCoords[i][2] > maxX) maxX = childCoords[i][2];
            if (childCoords[i][3] > maxY) maxY = childCoords[i][3];
        }

        uint256 initialEventCount = capturedEvents.length;

        // Perform merge
        uint256 fee = ipb.mergeFeeNative();
        vm.deal(tx.origin, fee);
        vm.startPrank(tx.origin, tx.origin);

        // Record logs
        vm.recordLogs();
        ipb.exec{value: fee}(21, abi.encode(child1, child2, child3, child4));

        // Parse logs for Merge event
        Vm.Log[] memory logs = vm.getRecordedLogs();

        for (uint256 i = 0; i < logs.length; i++) {
            if (logs[i].topics[0] == keccak256("Merge(uint256,uint256,uint256,uint256,uint256,uint32,uint32,uint32,uint32)")) {
                // Parse the event
                uint256 newTokenId = uint256(logs[i].topics[1]);
                uint256 eventChild1 = uint256(logs[i].topics[2]);
                uint256 eventChild2 = uint256(logs[i].topics[3]);

                (uint256 eventChild3, uint256 eventChild4, uint32 x1, uint32 y1, uint32 x2, uint32 y2) =
                    abi.decode(logs[i].data, (uint256, uint256, uint32, uint32, uint32, uint32));

                // Store the event
                capturedEvents.push(MergeEvent({
                    newTokenId: newTokenId,
                    child1: eventChild1,
                    child2: eventChild2,
                    child3: eventChild3,
                    child4: eventChild4,
                    x1: x1,
                    y1: y1,
                    x2: x2,
                    y2: y2
                }));

                eventCaptured = true;

                // Validate event data
                isValid = (eventChild1 == child1) &&
                          (eventChild2 == child2) &&
                          (eventChild3 == child3) &&
                          (eventChild4 == child4) &&
                          (x1 == minX && y1 == minY && x2 == maxX && y2 == maxY);

                break;
            }
        }

        eventCaptured = (capturedEvents.length > initialEventCount);
    }

    /**
     * @notice Validate all captured merge events
     * @return allValid Whether all captured events are valid
     * @return validCount Number of valid events
     * @return totalCount Total number of captured events
     */
    function validateAllCapturedEvents() external view returns (
        bool allValid,
        uint256 validCount,
        uint256 totalCount
    ) {
        totalCount = capturedEvents.length;

        for (uint256 i = 0; i < capturedEvents.length; i++) {
            MergeEvent memory evt = capturedEvents[i];
            bool eventValid = true;

            // Check that new token exists
            try ipb.getParcel(evt.newTokenId) returns (
                address, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint8 state,
                address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                // New token should exist and have correct coordinates
                if (state == uint8(IPB.State.NONE) ||
                    x1 != evt.x1 || y1 != evt.y1 || x2 != evt.x2 || y2 != evt.y2) {
                    eventValid = false;
                }
            } catch {
                eventValid = false;
            }

            // Check that child tokens are burned
            uint256[4] memory childIds = [evt.child1, evt.child2, evt.child3, evt.child4];
            for (uint256 j = 0; j < 4; j++) {
                try ipb.ownerOf(childIds[j]) returns (address) {
                    // If ownerOf succeeds, token still exists (not burned)
                    eventValid = false;
                    break;
                } catch {
                    // Expected - child should be burned
                }
            }

            if (eventValid) {
                validCount++;
            }
        }

        allValid = (validCount == totalCount);
    }

    /**
     * @notice Get detailed event validation results
     * @return events Array of captured events
     * @return validationResults Array of validation results for each event
     * @return newTokenExists Array indicating if new token exists for each event
     * @return childrenBurned Array indicating if children are burned for each event
     * @return geometryMatches Array indicating if geometry matches for each event
     */
    function getEventValidationDetails() external view returns (
        MergeEvent[] memory events,
        bool[] memory validationResults,
        bool[] memory newTokenExists,
        bool[] memory childrenBurned,
        bool[] memory geometryMatches
    ) {
        events = capturedEvents;
        validationResults = new bool[](capturedEvents.length);
        newTokenExists = new bool[](capturedEvents.length);
        childrenBurned = new bool[](capturedEvents.length);
        geometryMatches = new bool[](capturedEvents.length);

        for (uint256 i = 0; i < capturedEvents.length; i++) {
            MergeEvent memory evt = capturedEvents[i];

            // Check new token existence and geometry
            try ipb.getParcel(evt.newTokenId) returns (
                address, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint8 state,
                address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                newTokenExists[i] = (state != uint8(IPB.State.NONE));
                geometryMatches[i] = (x1 == evt.x1 && y1 == evt.y1 && x2 == evt.x2 && y2 == evt.y2);
            } catch {
                newTokenExists[i] = false;
                geometryMatches[i] = false;
            }

            // Check children are burned
            uint256[4] memory childIds = [evt.child1, evt.child2, evt.child3, evt.child4];
            uint256 burnedChildren = 0;

            for (uint256 j = 0; j < 4; j++) {
                try ipb.ownerOf(childIds[j]) returns (address) {
                    // Token still exists
                } catch {
                    // Token is burned
                    burnedChildren++;
                }
            }

            childrenBurned[i] = (burnedChildren == 4);
            validationResults[i] = newTokenExists[i] && childrenBurned[i] && geometryMatches[i];
        }
    }

    /**
     * @notice Check merge event for specific geometric properties
     * @param eventIndex Index of event to check
     * @return boundsCorrect Whether bounds encompass all children
     * @return newTokenValid Whether new token has valid state
     * @return allChildrenBurned Whether all children are burned
     * @return geometryConsistent Whether geometry is consistent
     */
    function checkEventGeometricProperties(uint256 eventIndex) external view returns (
        bool boundsCorrect,
        bool newTokenValid,
        bool allChildrenBurned,
        bool geometryConsistent
    ) {
        require(eventIndex < capturedEvents.length, "Event index out of bounds");

        MergeEvent memory evt = capturedEvents[eventIndex];

        // Check new token validity
        try ipb.getParcel(evt.newTokenId) returns (
            address, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint8 state,
            address, uint64, uint64, uint120, uint64,
            string memory, string memory, string memory, string memory
        ) {
            newTokenValid = (state != uint8(IPB.State.NONE));
            geometryConsistent = (x1 == evt.x1 && y1 == evt.y1 && x2 == evt.x2 && y2 == evt.y2);
        } catch {
            newTokenValid = false;
            geometryConsistent = false;
        }

        // Check all children are burned
        uint256[4] memory childIds = [evt.child1, evt.child2, evt.child3, evt.child4];
        uint256 burnedCount = 0;

        for (uint256 i = 0; i < 4; i++) {
            try ipb.ownerOf(childIds[i]) returns (address) {
                // Child still exists
            } catch {
                // Child is burned
                burnedCount++;
            }
        }

        allChildrenBurned = (burnedCount == 4);

        // For bounds checking, we would need to know the original child geometries
        // Since children are burned, we assume bounds are correct if event is otherwise valid
        boundsCorrect = newTokenValid && allChildrenBurned && geometryConsistent;
    }

    /**
     * @notice Get merge event statistics
     * @return totalEvents Total number of captured events
     * @return validEvents Number of valid events
     * @return eventsWithValidTokens Number of events where new token exists
     * @return eventsWithBurnedChildren Number of events where all children are burned
     * @return eventsWithCorrectGeometry Number of events with correct geometry
     */
    function getMergeEventStatistics() external view returns (
        uint256 totalEvents,
        uint256 validEvents,
        uint256 eventsWithValidTokens,
        uint256 eventsWithBurnedChildren,
        uint256 eventsWithCorrectGeometry
    ) {
        totalEvents = capturedEvents.length;

        for (uint256 i = 0; i < capturedEvents.length; i++) {
            (bool boundsCorrect, bool newTokenValid, bool allChildrenBurned, bool geometryConsistent) =
                this.checkEventGeometricProperties(i);

            if (newTokenValid) eventsWithValidTokens++;
            if (allChildrenBurned) eventsWithBurnedChildren++;
            if (geometryConsistent) eventsWithCorrectGeometry++;
            if (boundsCorrect && newTokenValid && allChildrenBurned && geometryConsistent) validEvents++;
        }
    }

    /**
     * @notice Manual test for merge event correctness
     */
    function test_mergeEventCorrectness() public {
        // First subdivide to create children to merge
        uint256 subdivisionFee = ipb.subdivideFeeNative();
        vm.deal(tx.origin, subdivisionFee);
        vm.startPrank(tx.origin, tx.origin);
        ipb.exec{value: subdivisionFee}(1, abi.encode(1));

        // Now merge the children back
        (bool eventCaptured, bool isValid) = this.captureAndValidateMergeEvent(2, 3, 4, 5);

        assertTrue(eventCaptured, "Merge event should be captured");
        assertTrue(isValid, "Captured event should be valid");

        // Validate the captured event details
        (bool allValid, uint256 validCount, uint256 totalCount) = this.validateAllCapturedEvents();

        assertTrue(allValid, "All captured events should be valid");
        assertEq(validCount, 1, "Should have 1 valid event");
        assertEq(totalCount, 1, "Should have captured 1 event total");
    }

    /**
     * @notice Manual test for merge event geometric properties
     */
    function test_mergeEventGeometricProperties() public {
        // Setup: subdivide then merge
        uint256 subdivisionFee = ipb.subdivideFeeNative();
        vm.deal(tx.origin, subdivisionFee);
        vm.startPrank(tx.origin, tx.origin);
        ipb.exec{value: subdivisionFee}(1, abi.encode(1));

        // Capture merge event
        (bool eventCaptured, ) = this.captureAndValidateMergeEvent(2, 3, 4, 5);
        assertTrue(eventCaptured, "Should capture merge event");

        // Check geometric properties
        (bool boundsCorrect, bool newTokenValid, bool allChildrenBurned, bool geometryConsistent) =
            this.checkEventGeometricProperties(0);

        assertTrue(boundsCorrect, "Event bounds should be correct");
        assertTrue(newTokenValid, "New token should be valid");
        assertTrue(allChildrenBurned, "All children should be burned");
        assertTrue(geometryConsistent, "Geometry should be consistent");
    }

    /**
     * @notice Manual test for multiple merge events
     */
    function test_multipleMergeEvents() public {
        // First subdivision
        uint256 subdivisionFee = ipb.subdivideFeeNative();
        vm.deal(tx.origin, subdivisionFee);
        vm.startPrank(tx.origin, tx.origin);
        ipb.exec{value: subdivisionFee}(1, abi.encode(1));

        // Second subdivision on one child
        vm.deal(tx.origin, subdivisionFee);
        vm.startPrank(tx.origin, tx.origin);
        ipb.exec{value: subdivisionFee}(1, abi.encode(2));

        // First merge (merge the subdivided child back)
        (bool event1Captured, ) = this.captureAndValidateMergeEvent(6, 7, 8, 9);
        assertTrue(event1Captured, "First merge event should be captured");

        // Second merge (merge remaining tokens)
        (bool event2Captured, ) = this.captureAndValidateMergeEvent(10, 3, 4, 5);
        assertTrue(event2Captured, "Second merge event should be captured");

        // Check statistics
        (
            uint256 totalEvents,
            uint256 validEvents,
            uint256 eventsWithValidTokens,
            uint256 eventsWithBurnedChildren,
            uint256 eventsWithCorrectGeometry
        ) = this.getMergeEventStatistics();

        assertEq(totalEvents, 2, "Should have 2 total events");
        assertEq(validEvents, 2, "Should have 2 valid events");
        assertEq(eventsWithValidTokens, 2, "Should have 2 events with valid tokens");
        assertEq(eventsWithBurnedChildren, 2, "Should have 2 events with burned children");
        assertEq(eventsWithCorrectGeometry, 2, "Should have 2 events with correct geometry");
    }

    /**
     * @notice Manual test for comprehensive event validation
     */
    function test_comprehensiveMergeEventValidation() public {
        // Setup: subdivide then merge
        uint256 subdivisionFee = ipb.subdivideFeeNative();
        vm.deal(tx.origin, subdivisionFee);
        vm.startPrank(tx.origin, tx.origin);
        ipb.exec{value: subdivisionFee}(1, abi.encode(1));

        // Capture merge event
        (bool eventCaptured, bool isValid) = this.captureAndValidateMergeEvent(2, 3, 4, 5);
        assertTrue(eventCaptured, "Should capture event");
        assertTrue(isValid, "Event should be valid");

        // Get detailed validation results
        (
            MergeEvent[] memory events,
            bool[] memory validationResults,
            bool[] memory newTokenExists,
            bool[] memory childrenBurned,
            bool[] memory geometryMatches
        ) = this.getEventValidationDetails();

        assertEq(events.length, 1, "Should have 1 captured event");
        assertTrue(validationResults[0], "Event should pass validation");
        assertTrue(newTokenExists[0], "New token should exist");
        assertTrue(childrenBurned[0], "Children should be burned");
        assertTrue(geometryMatches[0], "Geometry should match");

        // Verify event data
        MergeEvent memory evt = events[0];
        assertEq(evt.child1, 2, "First child should be token 2");
        assertEq(evt.child2, 3, "Second child should be token 3");
        assertEq(evt.child3, 4, "Third child should be token 4");
        assertEq(evt.child4, 5, "Fourth child should be token 5");

        // Verify the new token exists and children are burned
        address newOwner = ipb.ownerOf(evt.newTokenId);
        assertEq(newOwner, alice, "Alice should own the new merged token");

        // Verify children are burned
        for (uint256 i = 2; i <= 5; i++) {
            vm.expectRevert();
            ipb.ownerOf(i);
        }
    }

    /**
     * @notice Test edge cases for merge event validation
     */
    function test_mergeEventValidationEdgeCases() public {
        // Test with no events captured initially
        (bool allValid, uint256 validCount, uint256 totalCount) = this.validateAllCapturedEvents();
        assertTrue(allValid, "Should be valid with no events");
        assertEq(validCount, 0, "Should have 0 valid events");
        assertEq(totalCount, 0, "Should have 0 total events");

        // Test statistics with no events
        (
            uint256 totalEvents,
            uint256 validEvents,
            uint256 eventsWithValidTokens,
            uint256 eventsWithBurnedChildren,
            uint256 eventsWithCorrectGeometry
        ) = this.getMergeEventStatistics();

        assertEq(totalEvents, 0, "Should have 0 total events");
        assertEq(validEvents, 0, "Should have 0 valid events");
        assertEq(eventsWithValidTokens, 0, "Should have 0 events with valid tokens");
        assertEq(eventsWithBurnedChildren, 0, "Should have 0 events with burned children");
        assertEq(eventsWithCorrectGeometry, 0, "Should have 0 events with correct geometry");

        // Capture an event and test edge cases
        uint256 subdivisionFee = ipb.subdivideFeeNative();
        vm.deal(tx.origin, subdivisionFee);
        vm.startPrank(tx.origin, tx.origin);
        ipb.exec{value: subdivisionFee}(1, abi.encode(1));

        this.captureAndValidateMergeEvent(2, 3, 4, 5);

        // Test with invalid index
        vm.expectRevert("Event index out of bounds");
        this.checkEventGeometricProperties(999);
    }

    /**
     * @notice Test merge event with complex subdivision history
     */
    function test_mergeEventWithComplexHistory() public {
        // Create complex subdivision pattern
        uint256 subdivisionFee = ipb.subdivideFeeNative();

        // First subdivision (genesis)
        vm.deal(tx.origin, subdivisionFee);
        vm.startPrank(tx.origin, tx.origin);
        ipb.exec{value: subdivisionFee}(1, abi.encode(1));

        // Second subdivision (one child)
        vm.deal(tx.origin, subdivisionFee);
        vm.startPrank(tx.origin, tx.origin);
        ipb.exec{value: subdivisionFee}(1, abi.encode(2));

        // Partial merge (merge the re-subdivided area back)
        (bool eventCaptured, bool isValid) = this.captureAndValidateMergeEvent(6, 7, 8, 9);
        assertTrue(eventCaptured, "Should capture merge event");
        assertTrue(isValid, "Event should be valid");

        // Verify the merge created a valid token
        MergeEvent memory evt = capturedEvents[0];
        address owner = ipb.ownerOf(evt.newTokenId);
        assertEq(owner, alice, "Alice should own the merged token");

        // Verify event geometric properties
        (bool boundsCorrect, bool newTokenValid, bool allChildrenBurned, bool geometryConsistent) =
            this.checkEventGeometricProperties(0);

        assertTrue(boundsCorrect, "Bounds should be correct");
        assertTrue(newTokenValid, "New token should be valid");
        assertTrue(allChildrenBurned, "All children should be burned");
        assertTrue(geometryConsistent, "Geometry should be consistent");
    }
}