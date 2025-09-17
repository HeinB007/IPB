// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title G5_WorldAnchoring - Invariant G5: World Anchoring (Stronger Geometry Closure)
 * @notice Ensures that active tokens exactly tile the world (0,0) to (8192,8192)
 * @dev Validates: Over all active tokens: minX1 == 0, minY1 == 0, maxX2 == MAX_COORD, maxY2 == MAX_COORD
 *      Together with G1 (in-bounds), G2 (no overlaps) and G3 (area conservation),
 *      this proves the active set exactly tiles the world with no holes or spillover.
 */
contract G5_WorldAnchoring is Test {
    Handler public handler;
    IPB public ipb;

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
     * @notice Invariant G5: World Anchoring
     * @dev Checks that active tokens exactly tile the entire world space
     */
    function invariant_worldAnchoring() public view {
        uint256 activeCount = handler.getActiveTokenCount();

        if (activeCount == 0) {
            // No active tokens - this would violate world anchoring
            assertTrue(false, "G5 violated: No active tokens found");
            return;
        }

        // Track extrema across all active tokens
        uint32 minX1 = type(uint32).max;
        uint32 minY1 = type(uint32).max;
        uint32 maxX2 = 0;
        uint32 maxY2 = 0;

        // Scan all active tokens to find extrema
        for (uint256 i = 0; i < activeCount; i++) {
            uint256 tokenId = handler.getActiveToken(i);

            try ipb.getParcel(tokenId) returns (
                address, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint8 state,
                address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                // Only consider truly active tokens
                if (state == uint8(IPB.State.ACTIVE_AVAILABLE) ||
                    state == uint8(IPB.State.ACTIVE_LISTED) ||
                    state == uint8(IPB.State.ACTIVE_RENTED)) {

                    // Update extrema
                    if (x1 < minX1) minX1 = x1;
                    if (y1 < minY1) minY1 = y1;
                    if (x2 > maxX2) maxX2 = x2;
                    if (y2 > maxY2) maxY2 = y2;
                }
            } catch {
                // Token doesn't exist - this should not happen for tracked active tokens
                assertTrue(false,
                    string(abi.encodePacked(
                        "G5 violated: Active token ", vm.toString(tokenId), " does not exist"
                    ))
                );
            }
        }

        // World anchoring invariant: active tokens should exactly cover (0,0) to (8192,8192)
        assertEq(minX1, 0,
            string(abi.encodePacked(
                "G5 violated: Minimum X1 is ", vm.toString(minX1), " but should be 0"
            ))
        );

        assertEq(minY1, 0,
            string(abi.encodePacked(
                "G5 violated: Minimum Y1 is ", vm.toString(minY1), " but should be 0"
            ))
        );

        assertEq(maxX2, handler.MAX_COORD(),
            string(abi.encodePacked(
                "G5 violated: Maximum X2 is ", vm.toString(maxX2),
                " but should be ", vm.toString(handler.MAX_COORD())
            ))
        );

        assertEq(maxY2, handler.MAX_COORD(),
            string(abi.encodePacked(
                "G5 violated: Maximum Y2 is ", vm.toString(maxY2),
                " but should be ", vm.toString(handler.MAX_COORD())
            ))
        );
    }

    /**
     * @notice Get world anchoring validation details
     * @return minX1 Minimum X1 coordinate across all active tokens
     * @return minY1 Minimum Y1 coordinate across all active tokens
     * @return maxX2 Maximum X2 coordinate across all active tokens
     * @return maxY2 Maximum Y2 coordinate across all active tokens
     * @return activeTokenCount Number of active tokens analyzed
     */
    function getWorldAnchoringDetails() external view returns (
        uint32 minX1,
        uint32 minY1,
        uint32 maxX2,
        uint32 maxY2,
        uint256 activeTokenCount
    ) {
        activeTokenCount = handler.getActiveTokenCount();

        if (activeTokenCount == 0) {
            return (0, 0, 0, 0, 0);
        }

        minX1 = type(uint32).max;
        minY1 = type(uint32).max;
        maxX2 = 0;
        maxY2 = 0;

        for (uint256 i = 0; i < activeTokenCount; i++) {
            uint256 tokenId = handler.getActiveToken(i);

            try ipb.getParcel(tokenId) returns (
                address, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint8 state,
                address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                if (state == uint8(IPB.State.ACTIVE_AVAILABLE) ||
                    state == uint8(IPB.State.ACTIVE_LISTED) ||
                    state == uint8(IPB.State.ACTIVE_RENTED)) {

                    if (x1 < minX1) minX1 = x1;
                    if (y1 < minY1) minY1 = y1;
                    if (x2 > maxX2) maxX2 = x2;
                    if (y2 > maxY2) maxY2 = y2;
                }
            } catch {
                // Skip invalid tokens
            }
        }

        // If no valid active tokens found, return zeros
        if (minX1 == type(uint32).max) {
            minX1 = 0;
            minY1 = 0;
        }
    }

    /**
     * @notice Check if world anchoring invariant is currently satisfied
     * @return isAnchored Whether world is properly anchored
     * @return reason Description of any violation
     */
    function checkWorldAnchoring() external view returns (bool isAnchored, string memory reason) {
        (uint32 minX1, uint32 minY1, uint32 maxX2, uint32 maxY2, uint256 activeCount) = this.getWorldAnchoringDetails();

        if (activeCount == 0) {
            return (false, "No active tokens found");
        }

        if (minX1 != 0) {
            return (false, string(abi.encodePacked("minX1 is ", vm.toString(minX1), " not 0")));
        }

        if (minY1 != 0) {
            return (false, string(abi.encodePacked("minY1 is ", vm.toString(minY1), " not 0")));
        }

        if (maxX2 != handler.MAX_COORD()) {
            return (false, string(abi.encodePacked("maxX2 is ", vm.toString(maxX2), " not ", vm.toString(handler.MAX_COORD()))));
        }

        if (maxY2 != handler.MAX_COORD()) {
            return (false, string(abi.encodePacked("maxY2 is ", vm.toString(maxY2), " not ", vm.toString(handler.MAX_COORD()))));
        }

        return (true, "World is properly anchored");
    }
}