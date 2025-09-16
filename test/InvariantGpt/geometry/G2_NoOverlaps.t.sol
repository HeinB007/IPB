// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title G2_NoOverlaps - Invariant G2: No Overlaps Between Active Tokens
 * @notice Ensures that no two active parcels overlap in coordinate space
 * @dev Uses O(n²) pairwise comparison with optimized implementation:
 *      1. Gather all active parcels with coordinates
 *      2. Compare every pair for overlap
 *      3. Overlap condition: (A.x1 < B.x2 && B.x1 < A.x2 && A.y1 < B.y2 && B.y1 < A.y2)
 *      4. Assert this condition is FALSE for all pairs
 */
contract G2_NoOverlaps is Test {
    Handler public handler;
    IPB public ipb;

    // ACTIVE states
    uint8 public constant ACTIVE_AVAILABLE = 1;
    uint8 public constant ACTIVE_LISTED = 2;
    uint8 public constant ACTIVE_RENTED = 3;

    struct ParcelCoords {
        uint256 tokenId;
        uint32 x1;
        uint32 y1;
        uint32 x2;
        uint32 y2;
    }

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
     * @notice Invariant G2: No Overlaps Between Active Tokens
     * @dev Checks that no two active parcels overlap in coordinate space
     */
    function invariant_noOverlaps() public view {
        ParcelCoords[] memory activeParcels = getActiveParcels();

        // O(n²) comparison - acceptable for bounded token counts
        for (uint256 i = 0; i < activeParcels.length; i++) {
            for (uint256 j = i + 1; j < activeParcels.length; j++) {
                ParcelCoords memory p1 = activeParcels[i];
                ParcelCoords memory p2 = activeParcels[j];

                // Check if parcels overlap
                bool overlaps = (
                    p1.x1 < p2.x2 &&
                    p2.x1 < p1.x2 &&
                    p1.y1 < p2.y2 &&
                    p2.y1 < p1.y2
                );

                assertFalse(
                    overlaps,
                    string(abi.encodePacked(
                        "G2 violated: Parcels ", vm.toString(p1.tokenId), " and ", vm.toString(p2.tokenId),
                        " overlap. P1: (", vm.toString(p1.x1), ",", vm.toString(p1.y1),
                        ")-(", vm.toString(p1.x2), ",", vm.toString(p1.y2), "), ",
                        "P2: (", vm.toString(p2.x1), ",", vm.toString(p2.y1),
                        ")-(", vm.toString(p2.x2), ",", vm.toString(p2.y2), ")"
                    ))
                );
            }
        }
    }

    /**
     * @notice Get all active parcels with their coordinates
     * @return activeParcels Array of active parcel coordinates
     */
    function getActiveParcels() public view returns (ParcelCoords[] memory activeParcels) {
        uint256[] memory activeTokens = handler.getActiveTokenIds();

        // First pass: count actually valid parcels
        uint256 validCount = 0;
        for (uint256 i = 0; i < activeTokens.length; i++) {
            if (isParcelActiveWithCoords(activeTokens[i])) {
                validCount++;
            }
        }

        // Second pass: collect valid parcels
        activeParcels = new ParcelCoords[](validCount);
        uint256 index = 0;

        for (uint256 i = 0; i < activeTokens.length && index < validCount; i++) {
            uint256 tokenId = activeTokens[i];

            try ipb.getParcel(tokenId) returns (
                address owner,
                uint32 x1, uint32 y1, uint32 x2, uint32 y2,
                uint8 state, address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                // Only include truly active parcels
                if (owner != address(0) && (state == ACTIVE_AVAILABLE || state == ACTIVE_LISTED || state == ACTIVE_RENTED)) {
                    activeParcels[index] = ParcelCoords({
                        tokenId: tokenId,
                        x1: x1,
                        y1: y1,
                        x2: x2,
                        y2: y2
                    });
                    index++;
                }
            } catch {
                // Parcel doesn't exist or is burned - skip
                continue;
            }
        }

        // Resize if needed (some parcels became inactive during iteration)
        if (index < validCount) {
            ParcelCoords[] memory resizedArray = new ParcelCoords[](index);
            for (uint256 i = 0; i < index; i++) {
                resizedArray[i] = activeParcels[i];
            }
            return resizedArray;
        }
    }

    /**
     * @notice Check if a parcel is active and has valid coordinates
     * @param tokenId The token ID to check
     * @return valid Whether the parcel is active with coordinates
     */
    function isParcelActiveWithCoords(uint256 tokenId) public view returns (bool valid) {
        try ipb.getParcel(tokenId) returns (
            address owner, uint32, uint32, uint32, uint32,
            uint8 state, address, uint64, uint64, uint120, uint64,
            string memory, string memory, string memory, string memory
        ) {
            return owner != address(0) && (state == ACTIVE_AVAILABLE || state == ACTIVE_LISTED || state == ACTIVE_RENTED);
        } catch {
            return false;
        }
    }

    /**
     * @notice Check if two specific parcels overlap
     * @param tokenId1 First token ID
     * @param tokenId2 Second token ID
     * @return overlaps Whether the parcels overlap
     */
    function checkOverlap(uint256 tokenId1, uint256 tokenId2) external view returns (bool overlaps) {
        if (tokenId1 == tokenId2) return false;

        try ipb.getParcel(tokenId1) returns (
            address owner1, uint32 x1_1, uint32 y1_1, uint32 x2_1, uint32 y2_1,
            uint8 state1, address, uint64, uint64, uint120, uint64,
            string memory, string memory, string memory, string memory
        ) {
            if (owner1 == address(0) || (state1 != ACTIVE_AVAILABLE && state1 != ACTIVE_LISTED && state1 != ACTIVE_RENTED)) {
                return false;
            }

            try ipb.getParcel(tokenId2) returns (
                address owner2, uint32 x1_2, uint32 y1_2, uint32 x2_2, uint32 y2_2,
                uint8 state2, address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                if (owner2 == address(0) || (state2 != ACTIVE_AVAILABLE && state2 != ACTIVE_LISTED && state2 != ACTIVE_RENTED)) {
                    return false;
                }

                return (x1_1 < x2_2 && x1_2 < x2_1 && y1_1 < y2_2 && y1_2 < y2_1);
            } catch {
                return false;
            }
        } catch {
            return false;
        }
    }

    /**
     * @notice Get overlap statistics for debugging
     * @return activeCount Number of active parcels
     * @return pairCount Number of parcel pairs checked
     * @return overlapCount Number of overlapping pairs found
     */
    function getOverlapStatistics() external view returns (
        uint256 activeCount,
        uint256 pairCount,
        uint256 overlapCount
    ) {
        ParcelCoords[] memory activeParcels = getActiveParcels();
        activeCount = activeParcels.length;
        pairCount = (activeCount * (activeCount - 1)) / 2;

        for (uint256 i = 0; i < activeParcels.length; i++) {
            for (uint256 j = i + 1; j < activeParcels.length; j++) {
                ParcelCoords memory p1 = activeParcels[i];
                ParcelCoords memory p2 = activeParcels[j];

                bool overlaps = (
                    p1.x1 < p2.x2 &&
                    p2.x1 < p1.x2 &&
                    p1.y1 < p2.y2 &&
                    p2.y1 < p1.y2
                );

                if (overlaps) {
                    overlapCount++;
                }
            }
        }
    }

    /**
     * @notice Find all overlapping pairs (for debugging)
     * @return overlappingPairs Array of token ID pairs that overlap
     */
    function findOverlappingPairs() external view returns (uint256[2][] memory overlappingPairs) {
        ParcelCoords[] memory activeParcels = getActiveParcels();

        // First pass: count overlaps
        uint256 overlapCount = 0;
        for (uint256 i = 0; i < activeParcels.length; i++) {
            for (uint256 j = i + 1; j < activeParcels.length; j++) {
                ParcelCoords memory p1 = activeParcels[i];
                ParcelCoords memory p2 = activeParcels[j];

                bool overlaps = (
                    p1.x1 < p2.x2 &&
                    p2.x1 < p1.x2 &&
                    p1.y1 < p2.y2 &&
                    p2.y1 < p1.y2
                );

                if (overlaps) {
                    overlapCount++;
                }
            }
        }

        // Second pass: collect overlapping pairs
        overlappingPairs = new uint256[2][](overlapCount);
        uint256 index = 0;

        for (uint256 i = 0; i < activeParcels.length; i++) {
            for (uint256 j = i + 1; j < activeParcels.length; j++) {
                ParcelCoords memory p1 = activeParcels[i];
                ParcelCoords memory p2 = activeParcels[j];

                bool overlaps = (
                    p1.x1 < p2.x2 &&
                    p2.x1 < p1.x2 &&
                    p1.y1 < p2.y2 &&
                    p2.y1 < p1.y2
                );

                if (overlaps) {
                    overlappingPairs[index] = [p1.tokenId, p2.tokenId];
                    index++;
                }
            }
        }
    }

    /**
     * @notice Manual test for subdivision scenarios
     */
    function test_noOverlapsAfterSubdivision() public {
        // Subdivide genesis token
        uint256 fee = ipb.subdivideFeeNative();

        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1));

        // Check no overlaps among children
        for (uint256 i = 2; i <= 5; i++) {
            for (uint256 j = i + 1; j <= 5; j++) {
                assertFalse(this.checkOverlap(i, j), "Child parcels should not overlap");
            }
        }
    }

    /**
     * @notice Manual test for multiple subdivisions
     */
    function test_noOverlapsAfterMultipleSubdivisions() public {
        // Subdivide genesis token
        uint256 fee = ipb.subdivideFeeNative();

        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1));

        // Subdivide one of the children
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(2));

        // Get all active parcels and check no overlaps
        (uint256 activeCount, , uint256 overlapCount) = this.getOverlapStatistics();

        assertGt(activeCount, 0, "Should have active parcels");
        assertEq(overlapCount, 0, "Should have no overlaps after subdivisions");
    }
}