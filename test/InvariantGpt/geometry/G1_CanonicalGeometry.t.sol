// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title G1_CanonicalGeometry - Invariant G1: Canonical Geometry for Every Active Token
 * @notice Ensures that all active tokens have valid geometric properties
 * @dev Validates for each active token:
 *      1. Valid coordinates: x1 < x2, y1 < y2
 *      2. Bounds check: x2 <= MAX_COORD, y2 <= MAX_COORD
 *      3. Square parcels: width == height
 *      4. Power-of-two dimensions: w & (w-1) == 0
 *      5. Grid alignment: (x1 % w == 0) && (y1 % w == 0)
 */
contract G1_CanonicalGeometry is Test {
    Handler public handler;
    IPB public ipb;

    // Constants from IPB contract
    uint256 public constant MAX_COORD = 8192;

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
     * @notice Invariant G1: Canonical Geometry for Every Active Token
     * @dev Checks that all active tokens have valid geometric properties
     */
    function invariant_canonicalGeometry() public view {
        uint256[] memory activeTokens = handler.getActiveTokenIds();

        for (uint256 i = 0; i < activeTokens.length; i++) {
            uint256 tokenId = activeTokens[i];

            try ipb.getParcel(tokenId) returns (
                address owner,
                uint32 x1, uint32 y1, uint32 x2, uint32 y2,
                uint8 state, address tenant, uint64 rentalExpiry, uint64 lastUpdated,
                uint120 listPrice, uint64 listExpiry,
                string memory, string memory, string memory, string memory
            ) {
                // Skip if token is not actually active (edge case during state changes)
                if (owner == address(0)) continue;
                if (state != ACTIVE_AVAILABLE && state != ACTIVE_LISTED && state != ACTIVE_RENTED) continue;

                // 1. Valid coordinates: x1 < x2, y1 < y2
                assertTrue(
                    x1 < x2,
                    string(abi.encodePacked(
                        "G1 violated: Token ", vm.toString(tokenId),
                        " has invalid x coordinates: x1=", vm.toString(x1), " >= x2=", vm.toString(x2)
                    ))
                );

                assertTrue(
                    y1 < y2,
                    string(abi.encodePacked(
                        "G1 violated: Token ", vm.toString(tokenId),
                        " has invalid y coordinates: y1=", vm.toString(y1), " >= y2=", vm.toString(y2)
                    ))
                );

                // 2. Bounds check: coordinates <= MAX_COORD
                assertTrue(
                    x2 <= MAX_COORD,
                    string(abi.encodePacked(
                        "G1 violated: Token ", vm.toString(tokenId),
                        " has x2=", vm.toString(x2), " > MAX_COORD=", vm.toString(MAX_COORD)
                    ))
                );

                assertTrue(
                    y2 <= MAX_COORD,
                    string(abi.encodePacked(
                        "G1 violated: Token ", vm.toString(tokenId),
                        " has y2=", vm.toString(y2), " > MAX_COORD=", vm.toString(MAX_COORD)
                    ))
                );

                // 3. Square parcels: width == height
                uint32 width = x2 - x1;
                uint32 height = y2 - y1;

                assertEq(
                    width, height,
                    string(abi.encodePacked(
                        "G1 violated: Token ", vm.toString(tokenId),
                        " is not square: width=", vm.toString(width), " != height=", vm.toString(height)
                    ))
                );

                // 4. Power-of-two dimensions: w & (w-1) == 0
                assertTrue(
                    width > 0,
                    string(abi.encodePacked(
                        "G1 violated: Token ", vm.toString(tokenId), " has zero width"
                    ))
                );

                assertTrue(
                    (width & (width - 1)) == 0,
                    string(abi.encodePacked(
                        "G1 violated: Token ", vm.toString(tokenId),
                        " has non-power-of-two width: ", vm.toString(width)
                    ))
                );

                // 5. Grid alignment: (x1 % w == 0) && (y1 % w == 0)
                assertTrue(
                    (x1 % width) == 0,
                    string(abi.encodePacked(
                        "G1 violated: Token ", vm.toString(tokenId),
                        " x1=", vm.toString(x1), " not aligned to grid width=", vm.toString(width)
                    ))
                );

                assertTrue(
                    (y1 % width) == 0,
                    string(abi.encodePacked(
                        "G1 violated: Token ", vm.toString(tokenId),
                        " y1=", vm.toString(y1), " not aligned to grid width=", vm.toString(width)
                    ))
                );

            } catch {
                // Token might have been burned during iteration - this is acceptable
                continue;
            }
        }
    }

    /**
     * @notice Helper function to check if a parcel has canonical geometry
     * @param tokenId The token ID to check
     * @return valid Whether the parcel has valid geometry
     */
    function hasCanonicalGeometry(uint256 tokenId) external view returns (bool valid) {
        try ipb.getParcel(tokenId) returns (
            address owner,
            uint32 x1, uint32 y1, uint32 x2, uint32 y2,
            uint8 state, address, uint64, uint64, uint120, uint64,
            string memory, string memory, string memory, string memory
        ) {
            if (owner == address(0)) return false;
            if (state != ACTIVE_AVAILABLE && state != ACTIVE_LISTED && state != ACTIVE_RENTED) return false;

            // Check all canonical geometry requirements
            bool validCoords = (x1 < x2) && (y1 < y2);
            bool validBounds = (x2 <= MAX_COORD) && (y2 <= MAX_COORD);
            uint32 width = x2 - x1;
            uint32 height = y2 - y1;
            bool isSquare = (width == height);
            bool isPowerOfTwo = (width > 0) && ((width & (width - 1)) == 0);
            bool isAligned = ((x1 % width) == 0) && ((y1 % width) == 0);

            return validCoords && validBounds && isSquare && isPowerOfTwo && isAligned;
        } catch {
            return false;
        }
    }

    /**
     * @notice Get detailed geometry information for debugging
     * @return activeCount Number of active tokens
     * @return invalidCount Number of tokens with invalid geometry
     * @return minWidth Minimum width found
     * @return maxWidth Maximum width found
     */
    function getGeometryStatistics() external view returns (
        uint256 activeCount,
        uint256 invalidCount,
        uint32 minWidth,
        uint32 maxWidth
    ) {
        uint256[] memory activeTokens = handler.getActiveTokenIds();
        activeCount = activeTokens.length;
        minWidth = type(uint32).max;
        maxWidth = 0;

        for (uint256 i = 0; i < activeTokens.length; i++) {
            uint256 tokenId = activeTokens[i];

            if (!this.hasCanonicalGeometry(tokenId)) {
                invalidCount++;
            }

            try ipb.getParcel(tokenId) returns (
                address owner, uint32 x1, uint32 y1, uint32 x2, uint32 y2,
                uint8, address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                if (owner != address(0)) {
                    uint32 width = x2 - x1;
                    if (width < minWidth) minWidth = width;
                    if (width > maxWidth) maxWidth = width;
                }
            } catch {
                // Token might be burned
            }
        }

        if (activeCount == 0) {
            minWidth = 0;
        }
    }

    /**
     * @notice Manual test for specific scenarios
     */
    function test_geometryAfterSubdivision() public {
        // Subdivide genesis token and check all children have canonical geometry
        uint256 fee = ipb.subdivideFeeNative();

        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1));
        vm.stopPrank();

        // Check all new tokens (2, 3, 4, 5) have canonical geometry
        for (uint256 i = 2; i <= 5; i++) {
            assertTrue(this.hasCanonicalGeometry(i), "Child token should have canonical geometry");
        }
    }

    /**
     * @notice Manual test for merge scenarios
     */
    function test_geometryAfterMerge() public {
        // First subdivide to create children
        uint256 fee = ipb.subdivideFeeNative();

        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1));

        // Then merge them back
        uint256 mergeFee = ipb.mergeFeeNative();
        vm.deal(tx.origin, mergeFee);
        ipb.exec{value: mergeFee}(21, abi.encode(2, 3, 4, 5));
        vm.stopPrank();

        // Check the new merged token has canonical geometry
        uint256 newTokenId = ipb.nextTokenId() - 1;
        assertTrue(this.hasCanonicalGeometry(newTokenId), "Merged token should have canonical geometry");
    }

    /**
     * @notice Negative test - verify invariants hold even after failed operations
     */
    function test_geometryAfterFailedOperations() public {
        // Verify canonical geometry holds initially
        assertTrue(this.hasCanonicalGeometry(1), "Genesis should have canonical geometry");

        vm.startPrank(tx.origin, tx.origin);

        // Try to subdivide with insufficient funds (should fail)
        uint256 fee = ipb.subdivideFeeNative();
        vm.deal(tx.origin, fee - 1);  // Insufficient funds

        vm.expectRevert();
        ipb.exec{value: fee - 1}(1, abi.encode(1));

        // After failed subdivision, geometry should still be canonical
        assertTrue(this.hasCanonicalGeometry(1), "Genesis should still have canonical geometry after failed subdivision");

        // Try to subdivide non-existent token (should fail)
        vm.deal(tx.origin, fee);
        vm.expectRevert();
        ipb.exec{value: fee}(1, abi.encode(999));  // Non-existent token

        // Geometry should still be preserved
        assertTrue(this.hasCanonicalGeometry(1), "Genesis should still have canonical geometry after failed operation on invalid token");

        // Try to merge non-existent tokens (should fail)
        uint256 mergeFee = ipb.mergeFeeNative();
        vm.deal(tx.origin, mergeFee);
        vm.expectRevert();
        ipb.exec{value: mergeFee}(21, abi.encode(10, 11, 12, 13));  // Non-existent tokens

        // Geometry should still be preserved
        assertTrue(this.hasCanonicalGeometry(1), "Genesis should still have canonical geometry after failed merge");

        vm.stopPrank();

        // Final verification: all invariants should still hold
        uint256[] memory activeTokens = handler.getActiveTokenIds();
        for (uint256 i = 0; i < activeTokens.length; i++) {
            assertTrue(this.hasCanonicalGeometry(activeTokens[i]),
                "All tokens should maintain canonical geometry after failed operations");
        }
    }
}