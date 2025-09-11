// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title ParcelAlgebraicInvariant - Test Invariant #6: Parcel Algebraic Closure
 * @notice Ensures that all active parcels are squares with power-of-two dimensions
 * @dev Logic: For each active parcel:
 *      1. Calculate width (w = p.x2 - p.x1) and height (h = p.y2 - p.y1)
 *      2. Assert that w == h (it's a square)
 *      3. Assert that w > 0 and (w & (w - 1)) == 0 (it's a power of two)
 *      This ensures all parcels maintain the mathematical properties required by the system.
 */
contract ParcelAlgebraicInvariant is Test {
    Handler public handler;
    IPB public ipb;
    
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
     * @notice Invariant #6: Parcel Algebraic Closure
     * @dev Checks that all active parcels are squares with power-of-two dimensions
     */
    function invariant_parcelAlgebraicClosure() public view {
        uint256 nextTokenId = ipb.nextTokenId();
        
        // Iterate through all token IDs
        for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
            try ipb.getParcel(tokenId) returns (
                address, 
                uint32 x1, uint32 y1, uint32 x2, uint32 y2,
                uint8 state, address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                // Only check active parcels
                if (state == ACTIVE_AVAILABLE || state == ACTIVE_LISTED || state == ACTIVE_RENTED) {
                    uint256 width = uint256(x2) - uint256(x1);
                    uint256 height = uint256(y2) - uint256(y1);
                    
                    // Check that it's a square (width == height)
                    assertEq(
                        width,
                        height,
                        string(abi.encodePacked(
                            "Invariant #6 violated: Parcel ", 
                            vm.toString(tokenId),
                            " is not a square. Width: ",
                            vm.toString(width),
                            ", Height: ",
                            vm.toString(height)
                        ))
                    );
                    
                    // Check that width > 0
                    assertGt(
                        width,
                        0,
                        string(abi.encodePacked(
                            "Invariant #6 violated: Parcel ",
                            vm.toString(tokenId),
                            " has zero or negative width"
                        ))
                    );
                    
                    // Check that width is a power of two: (w & (w - 1)) == 0
                    assertTrue(
                        isPowerOfTwo(width),
                        string(abi.encodePacked(
                            "Invariant #6 violated: Parcel ",
                            vm.toString(tokenId),
                            " has width ",
                            vm.toString(width),
                            " which is not a power of two"
                        ))
                    );
                }
            } catch {
                // Token might not exist - this is expected for some IDs
                // Skip and continue
            }
        }
    }
    
    /**
     * @notice Check if a number is a power of two
     * @param n The number to check
     * @return isPow2 Whether n is a power of two
     */
    function isPowerOfTwo(uint256 n) public pure returns (bool isPow2) {
        return n > 0 && (n & (n - 1)) == 0;
    }
    
    /**
     * @notice Check algebraic properties of a specific parcel
     * @param tokenId The token to check
     * @return isActive Whether the parcel is active
     * @return isSquare Whether the parcel is a square
     * @return isPow2 Whether the dimensions are power of two
     * @return width Width of the parcel
     * @return height Height of the parcel
     */
    function checkParcelAlgebra(uint256 tokenId) 
        external 
        view 
        returns (
            bool isActive,
            bool isSquare, 
            bool isPow2,
            uint256 width,
            uint256 height
        ) 
    {
        try ipb.getParcel(tokenId) returns (
            address, 
            uint32 x1, uint32 y1, uint32 x2, uint32 y2,
            uint8 state, address, uint64, uint64, uint120, uint64,
            string memory, string memory, string memory, string memory
        ) {
            isActive = (state == ACTIVE_AVAILABLE || state == ACTIVE_LISTED || state == ACTIVE_RENTED);
            
            width = uint256(x2) - uint256(x1);
            height = uint256(y2) - uint256(y1);
            
            isSquare = (width == height);
            isPow2 = isPowerOfTwo(width);
            
        } catch {
            // Parcel doesn't exist
            return (false, false, false, 0, 0);
        }
    }
    
    /**
     * @notice Get all active parcels with their algebraic properties
     * @return tokenIds Array of token IDs
     * @return dimensions Array of dimensions (all should be same width and height for squares)
     * @return isSquares Array indicating if each parcel is a square
     * @return isPow2s Array indicating if each dimension is power of two
     */
    function getAlgebraicBreakdown() 
        external 
        view 
        returns (
            uint256[] memory tokenIds,
            uint256[] memory dimensions,
            bool[] memory isSquares,
            bool[] memory isPow2s
        ) 
    {
        uint256 nextTokenId = ipb.nextTokenId();
        
        // First pass: count active parcels
        uint256 activeCount = 0;
        for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
            (bool isActive,,,,) = this.checkParcelAlgebra(tokenId);
            if (isActive) {
                activeCount++;
            }
        }
        
        // Second pass: collect data
        tokenIds = new uint256[](activeCount);
        dimensions = new uint256[](activeCount);
        isSquares = new bool[](activeCount);
        isPow2s = new bool[](activeCount);
        
        uint256 index = 0;
        for (uint256 tokenId = 1; tokenId < nextTokenId && index < activeCount; tokenId++) {
            (bool isActive, bool isSquare, bool isPow2, uint256 width,) = this.checkParcelAlgebra(tokenId);
            if (isActive) {
                tokenIds[index] = tokenId;
                dimensions[index] = width;
                isSquares[index] = isSquare;
                isPow2s[index] = isPow2;
                index++;
            }
        }
    }
    
    /**
     * @notice Count violations of the algebraic invariant
     * @return totalViolations Total number of violations
     * @return notSquareCount Number of parcels that are not squares
     * @return notPow2Count Number of parcels with non-power-of-two dimensions
     * @return zeroDimensionCount Number of parcels with zero dimensions
     */
    function getAlgebraicViolationCount() 
        external 
        view 
        returns (
            uint256 totalViolations,
            uint256 notSquareCount,
            uint256 notPow2Count,
            uint256 zeroDimensionCount
        ) 
    {
        uint256 nextTokenId = ipb.nextTokenId();
        
        for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
            (bool isActive, bool isSquare, bool isPow2, uint256 width,) = this.checkParcelAlgebra(tokenId);
            
            if (isActive) {
                if (width == 0) {
                    zeroDimensionCount++;
                    totalViolations++;
                }
                if (!isSquare) {
                    notSquareCount++;
                    totalViolations++;
                }
                if (!isPow2) {
                    notPow2Count++;
                    totalViolations++;
                }
            }
        }
    }
    
    /**
     * @notice Get statistics about parcel dimensions
     * @return dimensionSizes Array of unique dimension sizes found
     * @return dimensionCounts Array of counts for each dimension size
     * @return totalActiveParcels Total number of active parcels
     */
    function getDimensionStatistics() 
        external 
        view 
        returns (
            uint256[] memory dimensionSizes,
            uint256[] memory dimensionCounts,
            uint256 totalActiveParcels
        ) 
    {
        uint256 nextTokenId = ipb.nextTokenId();
        
        // Count active parcels
        for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
            (bool isActive,,,,) = this.checkParcelAlgebra(tokenId);
            if (isActive) {
                totalActiveParcels++;
            }
        }
        
        // Collect dimensions (use a simple approach since we don't know how many unique sizes there are)
        uint256[] memory allDimensions = new uint256[](totalActiveParcels);
        uint256 index = 0;
        
        for (uint256 tokenId = 1; tokenId < nextTokenId && index < totalActiveParcels; tokenId++) {
            (bool isActive,,,uint256 width,) = this.checkParcelAlgebra(tokenId);
            if (isActive) {
                allDimensions[index] = width;
                index++;
            }
        }
        
        // Count unique dimensions (simple implementation)
        uint256 uniqueCount = 0;
        for (uint256 i = 0; i < allDimensions.length; i++) {
            bool isUnique = true;
            for (uint256 j = 0; j < i; j++) {
                if (allDimensions[i] == allDimensions[j]) {
                    isUnique = false;
                    break;
                }
            }
            if (isUnique) {
                uniqueCount++;
            }
        }
        
        dimensionSizes = new uint256[](uniqueCount);
        dimensionCounts = new uint256[](uniqueCount);
        
        index = 0;
        for (uint256 i = 0; i < allDimensions.length && index < uniqueCount; i++) {
            bool isUnique = true;
            for (uint256 j = 0; j < i; j++) {
                if (allDimensions[i] == allDimensions[j]) {
                    isUnique = false;
                    break;
                }
            }
            
            if (isUnique) {
                dimensionSizes[index] = allDimensions[i];
                
                // Count occurrences of this dimension
                for (uint256 k = 0; k < allDimensions.length; k++) {
                    if (allDimensions[k] == allDimensions[i]) {
                        dimensionCounts[index]++;
                    }
                }
                
                index++;
            }
        }
    }
}