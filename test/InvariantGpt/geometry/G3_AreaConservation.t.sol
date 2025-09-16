// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title G3_AreaConservation - Invariant G3: Area Conservation (World Coverage)
 * @notice Ensures that the sum of areas of all active tokens equals the genesis area
 * @dev Validates: sum_over_active[(x2-x1)*(y2-y1)] == MAX_COORD * MAX_COORD
 *      This ensures perfect partition without gaps or overlaps
 */
contract G3_AreaConservation is Test {
    Handler public handler;
    IPB public ipb;

    // Constants
    uint256 public constant MAX_COORD = 8192;
    uint256 public constant TOTAL_WORLD_AREA = MAX_COORD * MAX_COORD; // 67,108,864

    // ACTIVE states
    uint8 public constant ACTIVE_AVAILABLE = 1;
    uint8 public constant ACTIVE_LISTED = 2;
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
     * @notice Invariant G3: Area Conservation (World Coverage)
     * @dev Checks that sum of all active parcel areas equals total world area
     */
    function invariant_areaConservation() public view {
        uint256 totalActiveArea = calculateTotalActiveArea();

        assertEq(
            totalActiveArea, TOTAL_WORLD_AREA,
            string(abi.encodePacked(
                "G3 violated: Total active area ", vm.toString(totalActiveArea),
                " != expected world area ", vm.toString(TOTAL_WORLD_AREA)
            ))
        );
    }

    /**
     * @notice Calculate the total area of all active parcels
     * @return totalArea Sum of areas of all active parcels
     */
    function calculateTotalActiveArea() public view returns (uint256 totalArea) {
        uint256[] memory activeTokens = handler.getActiveTokenIds();

        for (uint256 i = 0; i < activeTokens.length; i++) {
            uint256 tokenId = activeTokens[i];

            try ipb.getParcel(tokenId) returns (
                address owner,
                uint32 x1, uint32 y1, uint32 x2, uint32 y2,
                uint8 state, address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                // Only count truly active parcels
                if (owner != address(0) && (state == ACTIVE_AVAILABLE || state == ACTIVE_LISTED || state == ACTIVE_RENTED)) {
                    uint256 width = uint256(x2 - x1);
                    uint256 height = uint256(y2 - y1);
                    uint256 area = width * height;

                    // Overflow protection (though MAX_COORD^2 fits in uint256)
                    require(totalArea + area >= totalArea, "Area calculation overflow");
                    totalArea += area;
                }
            } catch {
                // Token might be burned during iteration - skip
                continue;
            }
        }
    }

    /**
     * @notice Get detailed area statistics for debugging
     * @return activeCount Number of active parcels
     * @return totalArea Total area of active parcels
     * @return expectedArea Expected total area (TOTAL_WORLD_AREA)
     * @return areaDifference Absolute difference from expected
     * @return minParcelArea Smallest parcel area
     * @return maxParcelArea Largest parcel area
     */
    function getAreaStatistics() external view returns (
        uint256 activeCount,
        uint256 totalArea,
        uint256 expectedArea,
        uint256 areaDifference,
        uint256 minParcelArea,
        uint256 maxParcelArea
    ) {
        uint256[] memory activeTokens = handler.getActiveTokenIds();
        activeCount = 0;
        totalArea = 0;
        expectedArea = TOTAL_WORLD_AREA;
        minParcelArea = type(uint256).max;
        maxParcelArea = 0;

        for (uint256 i = 0; i < activeTokens.length; i++) {
            uint256 tokenId = activeTokens[i];

            try ipb.getParcel(tokenId) returns (
                address owner,
                uint32 x1, uint32 y1, uint32 x2, uint32 y2,
                uint8 state, address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                if (owner != address(0) && (state == ACTIVE_AVAILABLE || state == ACTIVE_LISTED || state == ACTIVE_RENTED)) {
                    activeCount++;
                    uint256 width = uint256(x2 - x1);
                    uint256 height = uint256(y2 - y1);
                    uint256 area = width * height;

                    totalArea += area;

                    if (area < minParcelArea) minParcelArea = area;
                    if (area > maxParcelArea) maxParcelArea = area;
                }
            } catch {
                continue;
            }
        }

        if (activeCount == 0) {
            minParcelArea = 0;
        }

        areaDifference = totalArea > expectedArea
            ? totalArea - expectedArea
            : expectedArea - totalArea;
    }

    /**
     * @notice Get area breakdown by parcel size
     * @return size8x8Count Number of 8x8 parcels
     * @return size16x16Count Number of 16x16 parcels
     * @return size32x32Count Number of 32x32 parcels
     * @return size64x64Count Number of 64x64 parcels
     * @return size128x128Count Number of 128x128 parcels
     * @return size256x256Count Number of 256x256 parcels
     * @return largerSizeCount Number of parcels larger than 256x256
     */
    function getAreaBreakdown() external view returns (
        uint256 size8x8Count,
        uint256 size16x16Count,
        uint256 size32x32Count,
        uint256 size64x64Count,
        uint256 size128x128Count,
        uint256 size256x256Count,
        uint256 largerSizeCount
    ) {
        uint256[] memory activeTokens = handler.getActiveTokenIds();

        for (uint256 i = 0; i < activeTokens.length; i++) {
            uint256 tokenId = activeTokens[i];

            try ipb.getParcel(tokenId) returns (
                address owner,
                uint32 x1, uint32 y1, uint32 x2, uint32 y2,
                uint8 state, address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                if (owner != address(0) && (state == ACTIVE_AVAILABLE || state == ACTIVE_LISTED || state == ACTIVE_RENTED)) {
                    uint32 width = x2 - x1;

                    if (width == 8) size8x8Count++;
                    else if (width == 16) size16x16Count++;
                    else if (width == 32) size32x32Count++;
                    else if (width == 64) size64x64Count++;
                    else if (width == 128) size128x128Count++;
                    else if (width == 256) size256x256Count++;
                    else largerSizeCount++;
                }
            } catch {
                continue;
            }
        }
    }

    /**
     * @notice Check if area is conserved for a specific set of tokens
     * @param tokenIds Array of token IDs to check
     * @return conserved Whether area is conserved for these tokens
     * @return totalArea Total area of the specified tokens
     */
    function checkAreaConservation(uint256[] calldata tokenIds) external view returns (bool conserved, uint256 totalArea) {
        for (uint256 i = 0; i < tokenIds.length; i++) {
            uint256 tokenId = tokenIds[i];

            try ipb.getParcel(tokenId) returns (
                address owner,
                uint32 x1, uint32 y1, uint32 x2, uint32 y2,
                uint8 state, address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                if (owner != address(0) && (state == ACTIVE_AVAILABLE || state == ACTIVE_LISTED || state == ACTIVE_RENTED)) {
                    uint256 width = uint256(x2 - x1);
                    uint256 height = uint256(y2 - y1);
                    totalArea += width * height;
                }
            } catch {
                continue;
            }
        }

        conserved = (totalArea == TOTAL_WORLD_AREA);
    }

    /**
     * @notice Manual test for area conservation after subdivision
     */
    function test_areaConservationAfterSubdivision() public {
        // Check initial area (genesis token)
        uint256 initialArea = calculateTotalActiveArea();
        assertEq(initialArea, TOTAL_WORLD_AREA, "Initial area should equal world area");

        // Subdivide genesis token
        uint256 fee = ipb.subdivideFeeNative();

        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1));

        // Check area after subdivision
        uint256 areaAfterSubdivision = calculateTotalActiveArea();
        assertEq(areaAfterSubdivision, TOTAL_WORLD_AREA, "Area should be conserved after subdivision");
    }

    /**
     * @notice Manual test for area conservation after merge
     */
    function test_areaConservationAfterMerge() public {
        // First subdivide to create children
        uint256 fee = ipb.subdivideFeeNative();

        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1));

        uint256 areaAfterSubdivision = calculateTotalActiveArea();
        assertEq(areaAfterSubdivision, TOTAL_WORLD_AREA, "Area should be conserved after subdivision");

        // Then merge them back
        uint256 mergeFee = ipb.mergeFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, mergeFee);
        ipb.exec{value: mergeFee}(21, abi.encode(2, 3, 4, 5));

        uint256 areaAfterMerge = calculateTotalActiveArea();
        assertEq(areaAfterMerge, TOTAL_WORLD_AREA, "Area should be conserved after merge");
    }

    /**
     * @notice Manual test for area conservation after multiple operations
     */
    function test_areaConservationAfterMultipleOperations() public {
        uint256 fee = ipb.subdivideFeeNative();

        // Multiple subdivisions
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1)); // Subdivide genesis

        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(2)); // Subdivide first child

        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(3)); // Subdivide second child

        // Check area conservation throughout
        uint256 finalArea = calculateTotalActiveArea();
        assertEq(finalArea, TOTAL_WORLD_AREA, "Area should be conserved after multiple subdivisions");

        // Get statistics for verification
        (uint256 activeCount, uint256 totalArea, , uint256 areaDifference, , ) = this.getAreaStatistics();

        assertGt(activeCount, 1, "Should have multiple active parcels");
        assertEq(totalArea, TOTAL_WORLD_AREA, "Total area should equal world area");
        assertEq(areaDifference, 0, "Area difference should be zero");
    }

    /**
     * @notice Test area calculation with edge cases
     */
    function test_areaCalculationEdgeCases() public {
        // Test with empty array
        uint256[] memory emptyArray = new uint256[](0);
        (bool conserved, uint256 totalArea) = this.checkAreaConservation(emptyArray);
        assertFalse(conserved, "Empty array should not be conserved");
        assertEq(totalArea, 0, "Empty array should have zero area");

        // Test with non-existent token
        uint256[] memory nonExistentArray = new uint256[](1);
        nonExistentArray[0] = 999999;
        (conserved, totalArea) = this.checkAreaConservation(nonExistentArray);
        assertFalse(conserved, "Non-existent token should not be conserved");
        assertEq(totalArea, 0, "Non-existent token should have zero area");

        // Test with genesis token
        uint256[] memory genesisArray = new uint256[](1);
        genesisArray[0] = 1;
        (conserved, totalArea) = this.checkAreaConservation(genesisArray);
        assertTrue(conserved, "Genesis token alone should be conserved");
        assertEq(totalArea, TOTAL_WORLD_AREA, "Genesis token should have full world area");
    }
}