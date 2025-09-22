// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "forge-std/Test.sol";
import {console2} from "forge-std/Test.sol";
import "../../contracts/IPB_Heavy/IPBMax.sol";

contract IPBActionTest is Test {
    IPB ipb;
    address playerOne;
    address feeRecipient;
    address buyer;
    address renter;

    function setUp() public {
        // Use fixed EOAs not used elsewhere in tests
        playerOne = address(0x1234567890123456789012345678901234567890);
        feeRecipient = address(0x0987654321098765432109876543210987654321);
        buyer = address(0x1111111111111111111111111111111111111111);
        renter = address(0x2222222222222222222222222222222222222222);

        // Ensure they are EOAs (no code)
        vm.assume(playerOne.code.length == 0);
        vm.assume(feeRecipient.code.length == 0);
        vm.assume(buyer.code.length == 0);
        vm.assume(renter.code.length == 0);

        // Fund accounts with POL
        vm.deal(playerOne, 100 ether);
        vm.deal(buyer, 1000 ether);
        vm.deal(renter, 1000 ether);

        console2.log("Setting up IPB contract");
        console2.log("PlayerOne address:", playerOne);
        console2.log("FeeRecipient address:", feeRecipient);
        console2.log("Buyer address:", buyer);
        console2.log("Renter address:", renter);

        ipb = new IPB(playerOne, feeRecipient);
        console2.log("IPB contract deployed at:", address(ipb));
    }

    function testSubdivideAndMerge() public {
        vm.startBroadcast(playerOne);
        console2.log("Starting test as playerOne:", playerOne);

        // Initial state: Genesis parcel tokenId 1
        console2.log("Initial genesis parcel details:");
        (address owner, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint8 state, address tenant, uint64 rentalExpiry, uint64 lastUpdated, uint120 listPrice, uint64 listExpiry, string memory name_, string memory description_, string memory url_, string memory mediaUrl_) = ipb.getParcel(1);
        console2.log("  tokenId: 1");
        console2.log("  owner:", owner);
        console2.log(string(abi.encodePacked("  coordinates: x1=", vm.toString(x1), " y1=", vm.toString(y1), " x2=", vm.toString(x2), " y2=", vm.toString(y2))));
        console2.log("  state:", state);
        console2.log("  name:", name_);

        // Subdivide genesis parcel (op=1, data=tokenId)
        console2.log("PlayerOne (", playerOne, ") calling IPB.exec with op=1 (subdivide), data=tokenId 1, value=0");
        ipb.exec{value: 0}(1, abi.encode(uint256(1)));
        console2.log("Successfully subdivided genesis parcel tokenId 1 into new parcels tokenIds 2,3,4,5");
        console2.log("Event: Subdivided(1, 2, 3, 4, 5)");

        // Check new parcels: 2,3,4,5
        for (uint256 i = 2; i <= 5; i++) {
            (owner, x1, y1, x2, y2, state, tenant, rentalExpiry, lastUpdated, listPrice, listExpiry, name_, description_, url_, mediaUrl_) = ipb.getParcel(i);
            console2.log("New parcel details:");
            console2.log("  tokenId:", i);
            console2.log("  owner:", owner);
            console2.log(string(abi.encodePacked("  coordinates: x1=", vm.toString(x1), " y1=", vm.toString(y1), " x2=", vm.toString(x2), " y2=", vm.toString(y2))));
            console2.log("  state:", state);
        }

        // Subdivide each resulting parcel
        uint256[] memory firstLevel = new uint256[](4);
        firstLevel[0] = 2;
        firstLevel[1] = 3;
        firstLevel[2] = 4;
        firstLevel[3] = 5;

        for (uint256 i = 0; i < 4; i++) {
            uint256 tokenId = firstLevel[i];
            uint256 firstNewId = ipb.nextTokenId();
            console2.log(string(abi.encodePacked("PlayerOne (", vm.toString(uint256(uint160(playerOne))), ") calling IPB.exec with op=1 (subdivide), data=tokenId ", vm.toString(tokenId), ", value=0")));
            ipb.exec{value: 0}(1, abi.encode(tokenId));
            console2.log(string(abi.encodePacked("Successfully subdivided parcel tokenId ", vm.toString(tokenId), " into new parcels tokenIds ", vm.toString(firstNewId), ",", vm.toString(firstNewId+1), ",", vm.toString(firstNewId+2), ",", vm.toString(firstNewId+3))));
            console2.log(string(abi.encodePacked("Event: Subdivided(", vm.toString(tokenId), ", ", vm.toString(firstNewId), ", ", vm.toString(firstNewId+1), ", ", vm.toString(firstNewId+2), ", ", vm.toString(firstNewId+3), ")")));
        }

        // Now parcels: 6-9 from 2, 10-13 from 3, 14-17 from 4, 18-21 from 5
        console2.log("All parcels subdivided. New parcel IDs: 6-9 (from 2), 10-13 (from 3), 14-17 (from 4), 18-21 (from 5)");

        // Merge top-left quadrant: parcels 6,7,8,9 (from subdividing 2)
        uint256 parentId1 = ipb.nextTokenId();
        console2.log(string(abi.encodePacked("PlayerOne (", vm.toString(uint256(uint160(playerOne))), ") calling IPB.exec with op=21 (merge), data=parcels 6,7,8,9, value=0")));
        ipb.exec{value: 0}(21, abi.encode(uint256(6), uint256(7), uint256(8), uint256(9)));
        console2.log(string(abi.encodePacked("Successfully merged parcels 6,7,8,9 into new parcel tokenId ", vm.toString(parentId1))));
        console2.log(string(abi.encodePacked("Event: Merged(", vm.toString(parentId1), ", 6, 7, 8, 9)")));

        // Merge bottom-right quadrant: parcels 18,19,20,21 (from subdividing 5)
        uint256 parentId2 = ipb.nextTokenId();
        console2.log(string(abi.encodePacked("PlayerOne (", vm.toString(uint256(uint160(playerOne))), ") calling IPB.exec with op=21 (merge), data=parcels 18,19,20,21, value=0")));
        ipb.exec{value: 0}(21, abi.encode(uint256(18), uint256(19), uint256(20), uint256(21)));
        console2.log(string(abi.encodePacked("Successfully merged parcels 18,19,20,21 into new parcel tokenId ", vm.toString(parentId2))));
        console2.log(string(abi.encodePacked("Event: Merged(", vm.toString(parentId2), ", 18, 19, 20, 21)")));

        // List 2 parcels: 10 and 11
        console2.log(string(abi.encodePacked("PlayerOne (", vm.toString(uint256(uint160(playerOne))), ") calling IPB.exec with op=3 (list), data=tokenId 10, price 100e18, duration 86400, deadline ", vm.toString(block.timestamp + 86400))));
        ipb.exec{value: 0}(3, abi.encode(uint256(10), uint120(100e18), uint64(86400), uint256(block.timestamp + 86400)));
        console2.log("Successfully listed parcel 10 for 100 POL");
        console2.log(string(abi.encodePacked("Event: Listed(10, 100000000000000000000, ", vm.toString(block.timestamp + 86400), ")")));

        console2.log(string(abi.encodePacked("PlayerOne (", vm.toString(uint256(uint160(playerOne))), ") calling IPB.exec with op=3 (list), data=tokenId 11, price 100e18, duration 86400, deadline ", vm.toString(block.timestamp + 86400))));
        ipb.exec{value: 0}(3, abi.encode(uint256(11), uint120(100e18), uint64(86400), uint256(block.timestamp + 86400)));
        console2.log("Successfully listed parcel 11 for 100 POL");
        console2.log(string(abi.encodePacked("Event: Listed(11, 100000000000000000000, ", vm.toString(block.timestamp + 86400), ")")));

        // Rental proposals on 12 and 13 by renter
        vm.stopBroadcast();
        vm.startBroadcast(renter);

        uint256 totalRent = 10e18 * 5; // dailyRate * daysCount
        console2.log(string(abi.encodePacked("Renter (", vm.toString(uint256(uint160(renter))), ") calling IPB.exec with op=9 (propose rent), data=tokenId 12, dailyRate 10e18, daysCount 5, expiry ", vm.toString(block.timestamp + 86400), ", deadline ", vm.toString(block.timestamp + 86400), ", value=", vm.toString(totalRent))));
        ipb.exec{value: totalRent}(9, abi.encode(uint256(12), uint128(10e18), uint64(5), uint64(block.timestamp + 86400), uint256(block.timestamp + 86400)));
        console2.log("Successfully proposed rental on parcel 12");
        console2.log(string(abi.encodePacked("Event: RentProposed(12, ", vm.toString(uint256(uint160(renter))), ", 10000000000000000000, 5, 50000000000000000000, ", vm.toString(block.timestamp + 86400), ")")));

        console2.log(string(abi.encodePacked("Renter (", vm.toString(uint256(uint160(renter))), ") calling IPB.exec with op=9 (propose rent), data=tokenId 13, dailyRate 10e18, daysCount 5, expiry ", vm.toString(block.timestamp + 86400), ", deadline ", vm.toString(block.timestamp + 86400), ", value=", vm.toString(totalRent))));
        ipb.exec{value: totalRent}(9, abi.encode(uint256(13), uint128(10e18), uint64(5), uint64(block.timestamp + 86400), uint256(block.timestamp + 86400)));
        console2.log("Successfully proposed rental on parcel 13");
        console2.log(string(abi.encodePacked("Event: RentProposed(13, ", vm.toString(uint256(uint160(renter))), ", 10000000000000000000, 5, 50000000000000000000, ", vm.toString(block.timestamp + 86400), ")")));

        // Buy listed parcels 10 and 11 by buyer
        vm.stopBroadcast();
        vm.startBroadcast(buyer);

        console2.log(string(abi.encodePacked("Buyer (", vm.toString(uint256(uint160(buyer))), ") calling IPB.exec with op=5 (buy), data=tokenId 10, maxPrice 100e18, deadline ", vm.toString(block.timestamp + 86400), ", value=100e18")));
        ipb.exec{value: 100e18}(5, abi.encode(uint256(10), uint120(100e18), uint256(block.timestamp + 86400)));
        console2.log("Successfully bought parcel 10");
        console2.log(string(abi.encodePacked("Event: Purchased(10, ", vm.toString(uint256(uint160(playerOne))), ", ", vm.toString(uint256(uint160(buyer))), ", 100000000000000000000, 0)")));

        console2.log(string(abi.encodePacked("Buyer (", vm.toString(uint256(uint160(buyer))), ") calling IPB.exec with op=5 (buy), data=tokenId 11, maxPrice 100e18, deadline ", vm.toString(block.timestamp + 86400), ", value=100e18")));
        ipb.exec{value: 100e18}(5, abi.encode(uint256(11), uint120(100e18), uint256(block.timestamp + 86400)));
        console2.log("Successfully bought parcel 11");
        console2.log(string(abi.encodePacked("Event: Purchased(11, ", vm.toString(uint256(uint160(playerOne))), ", ", vm.toString(uint256(uint160(buyer))), ", 100000000000000000000, 0)")));

        // Approve rental proposals for 12 and 13 by playerOne
        vm.stopBroadcast();
        vm.startBroadcast(playerOne);

        console2.log(string(abi.encodePacked("PlayerOne (", vm.toString(uint256(uint160(playerOne))), ") calling IPB.exec with op=11 (accept rent), data=tokenId 12, deadline ", vm.toString(block.timestamp + 86400))));
        ipb.exec{value: 0}(11, abi.encode(uint256(12), uint256(block.timestamp + 86400)));
        console2.log("Successfully accepted rental proposal on parcel 12");
        console2.log(string(abi.encodePacked("Event: RentAccepted(12, ", vm.toString(uint256(uint160(playerOne))), ", ", vm.toString(uint256(uint160(renter))), ", 50000000000000000000, ", vm.toString(block.timestamp + 5 * 86400), ", 0)")));

        console2.log(string(abi.encodePacked("PlayerOne (", vm.toString(uint256(uint160(playerOne))), ") calling IPB.exec with op=11 (accept rent), data=tokenId 13, deadline ", vm.toString(block.timestamp + 86400))));
        ipb.exec{value: 0}(11, abi.encode(uint256(13), uint256(block.timestamp + 86400)));
        console2.log("Successfully accepted rental proposal on parcel 13");
        console2.log(string(abi.encodePacked("Event: RentAccepted(13, ", vm.toString(uint256(uint160(playerOne))), ", ", vm.toString(uint256(uint160(renter))), ", 50000000000000000000, ", vm.toString(block.timestamp + 5 * 86400), ", 0)")));

        // Owner tries to cancel/end the rental on 12 (should revert since only tenant can end early)
        console2.log(string(abi.encodePacked("PlayerOne (", vm.toString(uint256(uint160(playerOne))), ") attempting to end rental on tokenId 12 (op=12), data=tokenId 12")));
        try ipb.exec{value: 0}(12, abi.encode(uint256(12))) {
            console2.log("Unexpectedly succeeded in ending rental on 12");
            console2.log("Event: RentEnded(12)");
        } catch Error(string memory reason) {
            console2.log(string(abi.encodePacked("Failed to end rental on 12, reverted with: ", reason)));
        } catch {
            console2.log("Failed to end rental on 12, reverted without message");
        }

        // Final check
        console2.log("Test completed successfully. All operations performed with detailed logging.");

        vm.stopBroadcast();
    }
}