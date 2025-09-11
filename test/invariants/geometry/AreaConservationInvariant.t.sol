// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title AreaConservationInvariant - Test Invariant #4: Conservation of Area
 * @notice Ensures that the total area of all active parcels always equals the total world area
 * @dev Logic: 
 *      1. Initialize totalArea to zero
 *      2. Iterate through all token IDs from 1 to ipb.nextTokenId()
 *      3. For each tokenId, fetch its parcel data
 *      4. If the parcel's state is ACTIVE_AVAILABLE, ACTIVE_LISTED, or ACTIVE_RENTED:
 *         - Calculate the parcel's area: (p.x2 - p.x1) * (p.y2 - p.y1)
 *         - Add this area to totalArea
 *      5. Assert that totalArea == 8192 * 8192 = 67,108,864
 */
contract AreaConservationInvariant is Test {
    Handler public handler;
    IPB public ipb;
    
    uint256 public constant TOTAL_WORLD_AREA = 8192 * 8192; // 67,108,864
    
    // ACTIVE states as defined in IPB contract
    uint8 public constant ACTIVE_AVAILABLE = 0;
    uint8 public constant ACTIVE_LISTED = 1;
    uint8 public constant ACTIVE_RENTED = 2;
    
    address public alice;
    address public feeRecipient;
    
    function setUp() public {
        // Deploy IPB contract
        alice = makeAddr("alice");
        feeRecipient = makeAddr("feeRecipient");
        ipb = new IPB(alice, feeRecipient);
        
        // Deploy handler
        handler = new Handler(ipb);
        
        // Set up test environment
        targetContract(address(handler));
    }
    
    /**
     * @notice Invariant #4: Conservation of Area
     * @dev Checks that total area of all active parcels equals the world area
     */
    function invariant_conservationOfArea() public view {
        uint256 totalActiveArea = calculateTotalActiveArea();
        
        assertEq(
            totalActiveArea,
            TOTAL_WORLD_AREA,
            string(abi.encodePacked(
                "Invariant #4 violated: Total active area is ", 
                vm.toString(totalActiveArea),
                " but should be ",
                vm.toString(TOTAL_WORLD_AREA)
            ))
        );
    }
    
    /**
     * @notice Calculate the total area of all active parcels
     * @return totalArea Sum of areas of all active parcels
     */
    function calculateTotalActiveArea() public view returns (uint256 totalArea) {
        uint256 nextTokenId = ipb.nextTokenId();
        
        // Iterate through all token IDs
        for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
            try ipb.getParcel(tokenId) returns (
                address, // owner
                uint32 x1, uint32 y1, uint32 x2, uint32 y2,
                uint8 state, address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                // Check if parcel is in an active state
                if (state == ACTIVE_AVAILABLE || state == ACTIVE_LISTED || state == ACTIVE_RENTED) {
                    // Calculate area: (x2 - x1) * (y2 - y1)
                    uint256 width = uint256(x2) - uint256(x1);
                    uint256 height = uint256(y2) - uint256(y1);
                    uint256 parcelArea = width * height;
                    
                    totalArea += parcelArea;
                }
            } catch {
                // Token might not exist - this is expected for some IDs
                // Skip and continue
            }
        }
        
        return totalArea;
    }
    
    /**
     * @notice Get detailed breakdown of all active parcels
     * @return tokenIds Array of active token IDs
     * @return areas Array of corresponding areas
     * @return states Array of corresponding states
     * @return coordinates Array of coordinates [x1,y1,x2,y2] for each parcel
     */
    function getActiveParcelBreakdown() 
        external 
        view 
        returns (
            uint256[] memory tokenIds,
            uint256[] memory areas,
            uint8[] memory states,
            uint32[4][] memory coordinates
        ) 
    {
        uint256 nextTokenId = ipb.nextTokenId();
        
        // First pass: count active parcels
        uint256 activeCount = 0;
        for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
            try ipb.getParcel(tokenId) returns (
                address, uint32, uint32, uint32, uint32,
                uint8 state, address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                if (state == ACTIVE_AVAILABLE || state == ACTIVE_LISTED || state == ACTIVE_RENTED) {
                    activeCount++;
                }
            } catch {
                // Skip non-existent tokens
            }
        }
        
        // Second pass: collect data
        tokenIds = new uint256[](activeCount);
        areas = new uint256[](activeCount);
        states = new uint8[](activeCount);
        coordinates = new uint32[4][](activeCount);
        
        uint256 index = 0;
        for (uint256 tokenId = 1; tokenId < nextTokenId && index < activeCount; tokenId++) {
            try ipb.getParcel(tokenId) returns (
                address, 
                uint32 x1, uint32 y1, uint32 x2, uint32 y2,
                uint8 state, address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                if (state == ACTIVE_AVAILABLE || state == ACTIVE_LISTED || state == ACTIVE_RENTED) {
                    tokenIds[index] = tokenId;
                    areas[index] = (uint256(x2) - uint256(x1)) * (uint256(y2) - uint256(y1));
                    states[index] = state;
                    coordinates[index] = [x1, y1, x2, y2];
                    index++;
                }
            } catch {
                // Skip non-existent tokens
            }
        }
    }
    
    /**
     * @notice Calculate area statistics
     * @return totalArea Total area of all active parcels
     * @return parcelCount Number of active parcels
     * @return averageArea Average area per parcel
     * @return minArea Smallest parcel area
     * @return maxArea Largest parcel area
     */
    function getAreaStatistics() 
        external 
        view 
        returns (
            uint256 totalArea,
            uint256 parcelCount,
            uint256 averageArea,
            uint256 minArea,
            uint256 maxArea
        ) 
    {
        uint256 nextTokenId = ipb.nextTokenId();
        minArea = type(uint256).max;
        maxArea = 0;
        parcelCount = 0;
        totalArea = 0;
        
        for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
            try ipb.getParcel(tokenId) returns (
                address, 
                uint32 x1, uint32 y1, uint32 x2, uint32 y2,
                uint8 state, address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                if (state == ACTIVE_AVAILABLE || state == ACTIVE_LISTED || state == ACTIVE_RENTED) {
                    uint256 area = (uint256(x2) - uint256(x1)) * (uint256(y2) - uint256(y1));
                    totalArea += area;
                    parcelCount++;
                    
                    if (area < minArea) {
                        minArea = area;
                    }
                    if (area > maxArea) {
                        maxArea = area;
                    }
                }
            } catch {
                // Skip non-existent tokens
            }
        }
        
        if (parcelCount == 0) {
            minArea = 0;
            averageArea = 0;
        } else {
            averageArea = totalArea / parcelCount;
        }
    }
    
    /**
     * @notice Check if area conservation holds and get violation details
     * @return isValid Whether the invariant holds
     * @return actualArea Actual total area calculated
     * @return expectedArea Expected total area (should be TOTAL_WORLD_AREA)
     * @return difference Absolute difference between actual and expected
     */
    function checkAreaConservation() 
        external 
        view 
        returns (
            bool isValid,
            uint256 actualArea,
            uint256 expectedArea,
            uint256 difference
        ) 
    {
        actualArea = calculateTotalActiveArea();
        expectedArea = TOTAL_WORLD_AREA;
        
        isValid = (actualArea == expectedArea);
        
        if (actualArea > expectedArea) {
            difference = actualArea - expectedArea;
        } else {
            difference = expectedArea - actualArea;
        }
    }
}