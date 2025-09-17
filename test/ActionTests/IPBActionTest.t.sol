// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "forge-std/Test.sol";
import {console2} from "forge-std/Test.sol";
import "../../contracts/IPB_Heavy/IPBMax.sol";

contract IPBActionTest is Test {
    IPB ipb;
    address playerOne;
    address feeRecipient;

    function setUp() public {
        // Use a fixed EOA not used elsewhere in tests
        playerOne = address(0x1234567890123456789012345678901234567890);
        feeRecipient = address(0x0987654321098765432109876543210987654321);

        // Ensure they are EOAs (no code)
        vm.assume(playerOne.code.length == 0);
        vm.assume(feeRecipient.code.length == 0);

        // Fund playerOne with POL for any fees
        vm.deal(playerOne, 100 ether);

        console2.log("Setting up IPB contract");
        console2.log("PlayerOne address:", playerOne);
        console2.log("FeeRecipient address:", feeRecipient);

        ipb = new IPB(playerOne, feeRecipient);
        console2.log("IPB contract deployed at:", address(ipb));
    }

    function testSubdivideAndMerge() public {
        vm.startPrank(playerOne);
        console2.log("Starting test as playerOne:", playerOne);

        // Initial state: Genesis parcel tokenId 1
        console2.log("Genesis parcel tokenId: 1");
        (address owner, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint8 state, address tenant, uint64 rentalExpiry, uint64 lastUpdated, uint120 listPrice, uint64 listExpiry, string memory name_, string memory description_, string memory url_, string memory mediaUrl_) = ipb.getParcel(1);
        console2.log("Genesis owner:", owner);
        console2.log("x1:", x1);
        console2.log("y1:", y1);
        console2.log("x2:", x2);
        console2.log("y2:", y2);
        console2.log("state:", state);

        // Subdivide genesis parcel (op=1, data=tokenId)
        console2.log("Calling exec op=1 (subdivide) on tokenId 1");
        console2.log("from", msg.sender);
        ipb.exec{value: 0}(1, abi.encode(uint256(1)));
        console2.log("Subdivided genesis into new parcels");

        // Check new parcels: 2,3,4,5
        for (uint256 i = 2; i <= 5; i++) {
            (owner, x1, y1, x2, y2, state, tenant, rentalExpiry, lastUpdated, listPrice, listExpiry, name_, description_, url_, mediaUrl_) = ipb.getParcel(i);
            console2.log("New parcel");
            console2.log("id:", i);
            console2.log("owner:", owner);
            console2.log("x1:", x1);
            console2.log("y1:", y1);
            console2.log("x2:", x2);
            console2.log("y2:", y2);
            console2.log("state:", state);
        }

        // Subdivide each resulting parcel
        uint256[] memory firstLevel = new uint256[](4);
        firstLevel[0] = 2;
        firstLevel[1] = 3;
        firstLevel[2] = 4;
        firstLevel[3] = 5;

        for (uint256 i = 0; i < 4; i++) {
            uint256 tokenId = firstLevel[i];
            console2.log("Calling exec op=1 (subdivide) on tokenId");
            console2.log("tokenId:", tokenId);
            console2.log("from", msg.sender);
            ipb.exec{value: 0}(1, abi.encode(tokenId));
            console2.log("Subdivided parcel");
            console2.log("tokenId:", tokenId);
        }

        // Now parcels: 6-9 from 2, 10-13 from 3, 14-17 from 4, 18-21 from 5
        console2.log("All parcels subdivided. New parcel IDs: 6-9 (from 2), 10-13 (from 3), 14-17 (from 4), 18-21 (from 5)");

        // Merge top-left quadrant: parcels 6,7,8,9 (from subdividing 2)
        console2.log("Calling exec op=21 (merge) on parcels 6,7,8,9 (top-left quadrant) from", msg.sender);
        ipb.exec{value: 0}(21, abi.encode(uint256(6), uint256(7), uint256(8), uint256(9)));
        console2.log("Merged top-left quadrant back into a single parcel");

        // Merge bottom-right quadrant: parcels 18,19,20,21 (from subdividing 5)
        console2.log("Calling exec op=21 (merge) on parcels 18,19,20,21 (bottom-right quadrant) from", msg.sender);
        ipb.exec{value: 0}(21, abi.encode(uint256(18), uint256(19), uint256(20), uint256(21)));
        console2.log("Merged bottom-right quadrant back into a single parcel");

        // Final check
        console2.log("Test completed. Checking final state...");

        vm.stopPrank();
    }
}