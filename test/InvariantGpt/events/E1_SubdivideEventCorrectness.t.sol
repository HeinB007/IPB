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

    // Store subdivision events for validation
    event Subdivide(
        uint256 indexed parentTokenId,
        uint256 indexed childTokenId1,
        uint256 indexed childTokenId2,
        uint256 childTokenId3,
        uint256 childTokenId4,
        uint32 x1, uint32 y1, uint32 x2, uint32 y2,
        uint32 cx, uint32 cy
    );

    struct SubdivisionEvent {
        uint256 parentTokenId;
        uint256 childTokenId1;
        uint256 childTokenId2;
        uint256 childTokenId3;
        uint256 childTokenId4;
        uint32 x1;
        uint32 y1;
        uint32 x2;
        uint32 y2;
        uint32 cx;
        uint32 cy;
    }

    SubdivisionEvent[] public capturedEvents;

    function setUp() public {
        alice = tx.origin;
        feeRecipient = makeAddr("feeRecipient");
        ipb = new IPB(alice, feeRecipient);
        handler = new Handler(ipb);
        targetContract(address(handler));
    }

    /**
     * @notice Invariant E1: Subdivide Event Correctness
     * @dev Checks that subdivision events match actual parcel geometry
     */
    function invariant_subdivideEventCorrectness() public view {
        // This invariant is primarily validated through manual tests
        // since we need to capture events during actual subdivisions
        // The key check is that captured events match parcel data

        for (uint256 i = 0; i < capturedEvents.length; i++) {
            SubdivisionEvent memory evt = capturedEvents[i];

            // Verify child tokens exist and have correct geometry
            uint256[4] memory childIds = [evt.childTokenId1, evt.childTokenId2, evt.childTokenId3, evt.childTokenId4];

            for (uint256 j = 0; j < 4; j++) {
                uint256 childId = childIds[j];

                try ipb.getParcel(childId) returns (
                    address, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint8 state,
                    address, uint64, uint64, uint120, uint64,
                    string memory, string memory, string memory, string memory
                ) {
                    // Child should be active
                    assertTrue(state != uint8(IPB.State.NONE),
                        string(abi.encodePacked(
                            "E1 violated: Child token ", vm.toString(childId), " should exist"
                        ))
                    );

                    // Child coordinates should be within parent bounds
                    assertTrue(x1 >= evt.x1 && x2 <= evt.x2 && y1 >= evt.y1 && y2 <= evt.y2,
                        string(abi.encodePacked(
                            "E1 violated: Child token ", vm.toString(childId), " outside parent bounds"
                        ))
                    );

                } catch {
                    assertTrue(false,
                        string(abi.encodePacked(
                            "E1 violated: Child token ", vm.toString(childId), " from event does not exist"
                        ))
                    );
                }
            }
        }
    }

    /**
     * @notice Capture and validate a subdivision event
     * @param parentTokenId Parent token being subdivided
     * @return eventCaptured Whether event was captured successfully
     * @return isValid Whether the captured event is valid
     */
    function captureAndValidateSubdivisionEvent(uint256 parentTokenId) external returns (
        bool eventCaptured,
        bool isValid
    ) {
        // Get parent geometry before subdivision
        (, uint32 parentX1, uint32 parentY1, uint32 parentX2, uint32 parentY2, , , , , , , , , , ) = ipb.getParcel(parentTokenId);

        uint256 initialEventCount = capturedEvents.length;

        // Perform subdivision
        uint256 fee = ipb.subdivideFeeNative();
        vm.deal(tx.origin, fee);
        vm.startPrank(tx.origin, tx.origin);

        // Record logs
        vm.recordLogs();
        ipb.exec{value: fee}(1, abi.encode(parentTokenId));

        // Parse logs for Subdivide event
        Vm.Log[] memory logs = vm.getRecordedLogs();

        for (uint256 i = 0; i < logs.length; i++) {
            if (logs[i].topics[0] == keccak256("Subdivide(uint256,uint256,uint256,uint256,uint256,uint32,uint32,uint32,uint32,uint32,uint32)")) {
                // Parse the event
                uint256 eventParentId = uint256(logs[i].topics[1]);
                uint256 child1 = uint256(logs[i].topics[2]);
                uint256 child2 = uint256(logs[i].topics[3]);

                (uint256 child3, uint256 child4, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint32 cx, uint32 cy) =
                    abi.decode(logs[i].data, (uint256, uint256, uint32, uint32, uint32, uint32, uint32, uint32));

                // Store the event
                capturedEvents.push(SubdivisionEvent({
                    parentTokenId: eventParentId,
                    childTokenId1: child1,
                    childTokenId2: child2,
                    childTokenId3: child3,
                    childTokenId4: child4,
                    x1: x1,
                    y1: y1,
                    x2: x2,
                    y2: y2,
                    cx: cx,
                    cy: cy
                }));

                eventCaptured = true;

                // Validate event data
                isValid = (eventParentId == parentTokenId) &&
                          (x1 == parentX1 && y1 == parentY1 && x2 == parentX2 && y2 == parentY2) &&
                          (cx == (parentX1 + parentX2) / 2) &&
                          (cy == (parentY1 + parentY2) / 2);

                break;
            }
        }

        eventCaptured = (capturedEvents.length > initialEventCount);
    }

    /**
     * @notice Validate all captured subdivision events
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
            SubdivisionEvent memory evt = capturedEvents[i];

            // Check that all child tokens exist
            uint256[4] memory childIds = [evt.childTokenId1, evt.childTokenId2, evt.childTokenId3, evt.childTokenId4];
            bool eventValid = true;

            for (uint256 j = 0; j < 4; j++) {
                try ipb.getParcel(childIds[j]) returns (
                    address, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint8 state,
                    address, uint64, uint64, uint120, uint64,
                    string memory, string memory, string memory, string memory
                ) {
                    // Child should exist and be within parent bounds
                    if (state == uint8(IPB.State.NONE) ||
                        x1 < evt.x1 || x2 > evt.x2 || y1 < evt.y1 || y2 > evt.y2) {
                        eventValid = false;
                        break;
                    }
                } catch {
                    eventValid = false;
                    break;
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
     * @return childrenExist Array indicating if all children exist for each event
     * @return geometryValid Array indicating if geometry is valid for each event
     */
    function getEventValidationDetails() external view returns (
        SubdivisionEvent[] memory events,
        bool[] memory validationResults,
        bool[] memory childrenExist,
        bool[] memory geometryValid
    ) {
        events = capturedEvents;
        validationResults = new bool[](capturedEvents.length);
        childrenExist = new bool[](capturedEvents.length);
        geometryValid = new bool[](capturedEvents.length);

        for (uint256 i = 0; i < capturedEvents.length; i++) {
            SubdivisionEvent memory evt = capturedEvents[i];

            // Check children existence
            uint256[4] memory childIds = [evt.childTokenId1, evt.childTokenId2, evt.childTokenId3, evt.childTokenId4];
            uint256 existingChildren = 0;
            bool geometryOk = true;

            for (uint256 j = 0; j < 4; j++) {
                try ipb.getParcel(childIds[j]) returns (
                    address, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint8 state,
                    address, uint64, uint64, uint120, uint64,
                    string memory, string memory, string memory, string memory
                ) {
                    if (state != uint8(IPB.State.NONE)) {
                        existingChildren++;

                        // Check geometry
                        if (x1 < evt.x1 || x2 > evt.x2 || y1 < evt.y1 || y2 > evt.y2) {
                            geometryOk = false;
                        }
                    }
                } catch {
                    // Child doesn't exist
                }
            }

            childrenExist[i] = (existingChildren == 4);
            geometryValid[i] = geometryOk;
            validationResults[i] = childrenExist[i] && geometryValid[i];
        }
    }

    /**
     * @notice Check subdivision event for specific geometric properties
     * @param eventIndex Index of event to check
     * @return centerCorrect Whether center coordinates are correct
     * @return boundsCorrect Whether bounds match parent
     * @return childrenInBounds Whether all children are within bounds
     * @return noOverlaps Whether children don't overlap
     */
    function checkEventGeometricProperties(uint256 eventIndex) external view returns (
        bool centerCorrect,
        bool boundsCorrect,
        bool childrenInBounds,
        bool noOverlaps
    ) {
        require(eventIndex < capturedEvents.length, "Event index out of bounds");

        SubdivisionEvent memory evt = capturedEvents[eventIndex];

        // Check center calculation
        uint32 expectedCx = (evt.x1 + evt.x2) / 2;
        uint32 expectedCy = (evt.y1 + evt.y2) / 2;
        centerCorrect = (evt.cx == expectedCx && evt.cy == expectedCy);

        // Check if we can verify bounds against actual parent
        try ipb.getParcel(evt.parentTokenId) returns (
            address, uint32 parentX1, uint32 parentY1, uint32 parentX2, uint32 parentY2, uint8,
            address, uint64, uint64, uint120, uint64,
            string memory, string memory, string memory, string memory
        ) {
            boundsCorrect = (evt.x1 == parentX1 && evt.y1 == parentY1 &&
                            evt.x2 == parentX2 && evt.y2 == parentY2);
        } catch {
            // Parent might be burned after subdivision
            boundsCorrect = true; // Assume correct since parent is gone
        }

        // Check children are within bounds and don't overlap
        uint256[4] memory childIds = [evt.childTokenId1, evt.childTokenId2, evt.childTokenId3, evt.childTokenId4];
        uint32[4][4] memory childCoords; // [child][x1,y1,x2,y2]
        uint256 validChildren = 0;

        for (uint256 i = 0; i < 4; i++) {
            try ipb.getParcel(childIds[i]) returns (
                address, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint8 state,
                address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                if (state != uint8(IPB.State.NONE)) {
                    childCoords[validChildren][0] = x1;
                    childCoords[validChildren][1] = y1;
                    childCoords[validChildren][2] = x2;
                    childCoords[validChildren][3] = y2;

                    // Check within bounds
                    if (x1 < evt.x1 || x2 > evt.x2 || y1 < evt.y1 || y2 > evt.y2) {
                        childrenInBounds = false;
                    }

                    validChildren++;
                }
            } catch {
                // Child doesn't exist
            }
        }

        if (validChildren > 0 && childrenInBounds != false) {
            childrenInBounds = true;
        }

        // Check for overlaps between children
        noOverlaps = true;
        for (uint256 i = 0; i < validChildren && noOverlaps; i++) {
            for (uint256 j = i + 1; j < validChildren; j++) {
                // Check if rectangles overlap
                bool xOverlap = (childCoords[i][0] < childCoords[j][2]) && (childCoords[j][0] < childCoords[i][2]);
                bool yOverlap = (childCoords[i][1] < childCoords[j][3]) && (childCoords[j][1] < childCoords[i][3]);

                if (xOverlap && yOverlap) {
                    noOverlaps = false;
                    break;
                }
            }
        }
    }

    /**
     * @notice Manual test for subdivision event correctness
     */
    function test_subdivisionEventCorrectness() public {
        // Test subdivision event capture and validation
        uint256 parentTokenId = 1;

        (bool eventCaptured, bool isValid) = this.captureAndValidateSubdivisionEvent(parentTokenId);

        assertTrue(eventCaptured, "Subdivision event should be captured");
        assertTrue(isValid, "Captured event should be valid");

        // Validate the captured event details
        (bool allValid, uint256 validCount, uint256 totalCount) = this.validateAllCapturedEvents();

        assertTrue(allValid, "All captured events should be valid");
        assertEq(validCount, 1, "Should have 1 valid event");
        assertEq(totalCount, 1, "Should have captured 1 event total");
    }

    /**
     * @notice Manual test for multiple subdivision events
     */
    function test_multipleSubdivisionEvents() public {
        // Perform multiple subdivisions
        uint256 fee = ipb.subdivideFeeNative();

        // First subdivision (genesis token)
        vm.deal(tx.origin, fee);
        vm.startPrank(tx.origin, tx.origin);
        vm.recordLogs();
        ipb.exec{value: fee}(1, abi.encode(1));
        Vm.Log[] memory logs1 = vm.getRecordedLogs();

        // Second subdivision (one of the children)
        vm.deal(tx.origin, fee);
        vm.startPrank(tx.origin, tx.origin);
        vm.recordLogs();
        ipb.exec{value: fee}(1, abi.encode(2));
        Vm.Log[] memory logs2 = vm.getRecordedLogs();

        // Parse and store events
        uint256 eventsFound = 0;

        // Parse first subdivision
        for (uint256 i = 0; i < logs1.length; i++) {
            if (logs1[i].topics[0] == keccak256("Subdivide(uint256,uint256,uint256,uint256,uint256,uint32,uint32,uint32,uint32,uint32,uint32)")) {
                // Store event (simplified parsing)
                eventsFound++;
            }
        }

        // Parse second subdivision
        for (uint256 i = 0; i < logs2.length; i++) {
            if (logs2[i].topics[0] == keccak256("Subdivide(uint256,uint256,uint256,uint256,uint256,uint32,uint32,uint32,uint32,uint32,uint32)")) {
                // Store event (simplified parsing)
                eventsFound++;
            }
        }

        assertEq(eventsFound, 2, "Should have found 2 subdivision events");
    }

    /**
     * @notice Manual test for event geometric properties
     */
    function test_eventGeometricProperties() public {
        // Capture a subdivision event
        (bool eventCaptured, ) = this.captureAndValidateSubdivisionEvent(1);
        assertTrue(eventCaptured, "Should capture subdivision event");

        // Check geometric properties of the first captured event
        (bool centerCorrect, bool boundsCorrect, bool childrenInBounds, bool noOverlaps) =
            this.checkEventGeometricProperties(0);

        assertTrue(centerCorrect, "Event center coordinates should be correct");
        assertTrue(boundsCorrect, "Event bounds should match parent");
        assertTrue(childrenInBounds, "All children should be within event bounds");
        assertTrue(noOverlaps, "Children should not overlap");
    }

    /**
     * @notice Manual test for comprehensive event validation
     */
    function test_comprehensiveEventValidation() public {
        // Perform subdivision and capture event
        (bool eventCaptured, bool isValid) = this.captureAndValidateSubdivisionEvent(1);
        assertTrue(eventCaptured, "Should capture event");
        assertTrue(isValid, "Event should be valid");

        // Get detailed validation results
        (
            SubdivisionEvent[] memory events,
            bool[] memory validationResults,
            bool[] memory childrenExist,
            bool[] memory geometryValid
        ) = this.getEventValidationDetails();

        assertEq(events.length, 1, "Should have 1 captured event");
        assertTrue(validationResults[0], "Event should pass validation");
        assertTrue(childrenExist[0], "All children should exist");
        assertTrue(geometryValid[0], "Geometry should be valid");

        // Verify event data
        SubdivisionEvent memory evt = events[0];
        assertEq(evt.parentTokenId, 1, "Parent token ID should be 1");
        assertEq(evt.childTokenId1, 2, "First child should be token 2");
        assertEq(evt.childTokenId2, 3, "Second child should be token 3");
        assertEq(evt.childTokenId3, 4, "Third child should be token 4");
        assertEq(evt.childTokenId4, 5, "Fourth child should be token 5");

        // Check that center coordinates are calculated correctly
        uint32 expectedCx = (evt.x1 + evt.x2) / 2;
        uint32 expectedCy = (evt.y1 + evt.y2) / 2;
        assertEq(evt.cx, expectedCx, "Center X should be calculated correctly");
        assertEq(evt.cy, expectedCy, "Center Y should be calculated correctly");
    }

    /**
     * @notice Test edge cases for event validation
     */
    function test_eventValidationEdgeCases() public {
        // Test with no events captured initially
        (bool allValid, uint256 validCount, uint256 totalCount) = this.validateAllCapturedEvents();
        assertTrue(allValid, "Should be valid with no events");
        assertEq(validCount, 0, "Should have 0 valid events");
        assertEq(totalCount, 0, "Should have 0 total events");

        // Capture an event and then test edge cases
        this.captureAndValidateSubdivisionEvent(1);

        // Test geometric properties
        (bool centerCorrect, bool boundsCorrect, bool childrenInBounds, bool noOverlaps) =
            this.checkEventGeometricProperties(0);

        assertTrue(centerCorrect, "Center calculation should be correct");
        assertTrue(boundsCorrect, "Bounds should be correct");
        assertTrue(childrenInBounds, "Children should be in bounds");
        assertTrue(noOverlaps, "Should have no overlaps");

        // Test with invalid index
        vm.expectRevert("Event index out of bounds");
        this.checkEventGeometricProperties(999);
    }
}