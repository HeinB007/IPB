// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title NonOverlappingInvariant - Test Invariant #5: Non-Overlapping Parcels
 * @notice Ensures that no two active parcels overlap in coordinate space
 * @dev Logic (O(n²) but efficient implementation):
 *      1. Gather a list of all active parcels and their coordinates
 *      2. Use a nested loop to compare every active parcel (p1) with every other active parcel (p2)
 *      3. For each pair, assert that they do not overlap
 *      4. Overlap condition: (p1.x1 < p2.x2 && p2.x1 < p1.x2 && p1.y1 < p2.y2 && p2.y1 < p1.y2)
 *      5. Assertion should check that this condition is FALSE
 */
contract NonOverlappingInvariant is Test {
    Handler public handler;
    IPB public ipb;
    
    // ACTIVE states as defined in IPB contract
    uint8 public constant ACTIVE_AVAILABLE = 0;
    uint8 public constant ACTIVE_LISTED = 1;
    uint8 public constant ACTIVE_RENTED = 2;
    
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
     * @notice Invariant #5: Non-Overlapping Parcels
     * @dev Checks that no two active parcels overlap in coordinate space
     */
    function invariant_nonOverlappingParcels() public view {
        ParcelCoords[] memory activeParcels = getActiveParcels();
        
        // Compare every pair of active parcels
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
                        "Invariant #5 violated: Parcels ", 
                        vm.toString(p1.tokenId), 
                        " and ", 
                        vm.toString(p2.tokenId),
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
        uint256 nextTokenId = ipb.nextTokenId();
        
        // First pass: count active parcels
        uint256 activeCount = 0;
        for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
            if (isParcelActive(tokenId)) {
                activeCount++;
            }
        }
        
        // Second pass: collect active parcels
        activeParcels = new ParcelCoords[](activeCount);
        uint256 index = 0;
        
        for (uint256 tokenId = 1; tokenId < nextTokenId && index < activeCount; tokenId++) {
            if (isParcelActive(tokenId)) {
                try ipb.getParcel(tokenId) returns (
                    address, 
                    uint32 x1, uint32 y1, uint32 x2, uint32 y2,
                    uint8, address, uint64, uint64, uint120, uint64,
                    string memory, string memory, string memory, string memory
                ) {
                    activeParcels[index] = ParcelCoords({
                        tokenId: tokenId,
                        x1: x1,
                        y1: y1,
                        x2: x2,
                        y2: y2
                    });
                    index++;
                } catch {
                    // This shouldn't happen if isParcelActive returned true, but handle gracefully
                }
            }
        }
        
        // Resize array if needed (in case some parcels became inactive during iteration)
        if (index < activeCount) {
            ParcelCoords[] memory resizedArray = new ParcelCoords[](index);
            for (uint256 i = 0; i < index; i++) {
                resizedArray[i] = activeParcels[i];
            }
            return resizedArray;
        }
        
        return activeParcels;
    }
    
    /**
     * @notice Check if a parcel is active
     * @param tokenId The token ID to check
     * @return active Whether the parcel is active
     */
    function isParcelActive(uint256 tokenId) public view returns (bool active) {
        try ipb.getParcel(tokenId) returns (
            address, uint32, uint32, uint32, uint32,
            uint8 state, address, uint64, uint64, uint120, uint64,
            string memory, string memory, string memory, string memory
        ) {
            return (state == ACTIVE_AVAILABLE || state == ACTIVE_LISTED || state == ACTIVE_RENTED);
        } catch {
            return false;
        }
    }
    
    /**
     * @notice Check if two parcels overlap
     * @param tokenId1 First parcel token ID
     * @param tokenId2 Second parcel token ID
     * @return overlaps Whether the parcels overlap
     */
    function checkParcelsOverlap(uint256 tokenId1, uint256 tokenId2) 
        external 
        view 
        returns (bool overlaps) 
    {
        if (tokenId1 == tokenId2) return false;
        
        // Get first parcel coordinates
        (uint32 x1_1, uint32 y1_1, uint32 x2_1, uint32 y2_1) = getParcelCoordinates(tokenId1);
        if (x1_1 == 0 && y1_1 == 0 && x2_1 == 0 && y2_1 == 0) return false; // Parcel doesn't exist
        
        // Get second parcel coordinates
        (uint32 x1_2, uint32 y1_2, uint32 x2_2, uint32 y2_2) = getParcelCoordinates(tokenId2);
        if (x1_2 == 0 && y1_2 == 0 && x2_2 == 0 && y2_2 == 0) return false; // Parcel doesn't exist
        
        // Check overlap
        overlaps = (
            x1_1 < x2_2 && 
            x1_2 < x2_1 && 
            y1_1 < y2_2 && 
            y1_2 < y2_1
        );
    }
    
    /**
     * @notice Get parcel coordinates, returns (0,0,0,0) if parcel doesn't exist or isn't active
     * @param tokenId The token ID to get coordinates for
     * @return x1 Left coordinate
     * @return y1 Bottom coordinate
     * @return x2 Right coordinate
     * @return y2 Top coordinate
     */
    function getParcelCoordinates(uint256 tokenId) 
        public 
        view 
        returns (uint32 x1, uint32 y1, uint32 x2, uint32 y2) 
    {
        try ipb.getParcel(tokenId) returns (
            address, 
            uint32 _x1, uint32 _y1, uint32 _x2, uint32 _y2,
            uint8 state, address, uint64, uint64, uint120, uint64,
            string memory, string memory, string memory, string memory
        ) {
            if (state == ACTIVE_AVAILABLE || state == ACTIVE_LISTED || state == ACTIVE_RENTED) {
                return (_x1, _y1, _x2, _y2);
            }
        } catch {
            // Return zero coordinates if parcel doesn't exist
        }
        
        return (0, 0, 0, 0);
    }
    
    /**
     * @notice Find all overlapping parcel pairs
     * @return overlappingPairs Array of pairs [tokenId1, tokenId2] that overlap
     */
    function findAllOverlaps() 
        external 
        view 
        returns (uint256[2][] memory overlappingPairs) 
    {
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
        
        for (uint256 i = 0; i < activeParcels.length && index < overlapCount; i++) {
            for (uint256 j = i + 1; j < activeParcels.length && index < overlapCount; j++) {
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
     * @notice Get overlap statistics
     * @return activeParcelCount Number of active parcels
     * @return totalComparisons Number of pairwise comparisons made
     * @return overlapCount Number of overlapping pairs found
     */
    function getOverlapStatistics() 
        external 
        view 
        returns (
            uint256 activeParcelCount,
            uint256 totalComparisons,
            uint256 overlapCount
        ) 
    {
        ParcelCoords[] memory activeParcels = getActiveParcels();
        activeParcelCount = activeParcels.length;
        
        if (activeParcelCount > 1) {
            totalComparisons = (activeParcelCount * (activeParcelCount - 1)) / 2;
        }
        
        // Count overlaps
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
}