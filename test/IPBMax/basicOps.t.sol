// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "forge-std/Test.sol";
import {IPB} from "../../contracts/IPB_Heavy/IPBMax.sol";

contract BasicOpsTest is Test {
    IPB public ipb;
    address admin = address(1);
    address playerOne = address(2);
    address buyer = address(3);
    address feeRecipient = address(4);

    function setUp() public {
        // Give native POL to users
        vm.deal(playerOne, 1000e18);
        vm.deal(buyer, 1000e18);

        // Deploy IPB
        ipb = new IPB(playerOne, feeRecipient);
    }

    function testBasicOps() public {
        uint256 genesisId = 1;

        // Attempt to list the genesis parcel
        console2.log("=== LISTING PARCEL ===");
        console2.log("Parcel ID:", genesisId);
        console2.log("Price: 100 POL");
        console2.log("Duration: 1 day");
        console2.log("Seller:", playerOne);
        vm.prank(playerOne);
        ipb.exec(3, abi.encode(genesisId, uint120(100e18), uint64(1 days), uint256(block.timestamp + 1 hours)));
        console2.log("Result: Listed successfully");

        // Attempt to buy the parcel
        console2.log("=== BUYING PARCEL ===");
        console2.log("Parcel ID:", genesisId);
        console2.log("Max Price: 100 POL");
        console2.log("Buyer:", buyer);
        console2.log("Seller:", playerOne);
        vm.prank(buyer);
        ipb.exec(5, abi.encode(genesisId, uint120(100e18), uint256(block.timestamp + 1 hours)));
        console2.log("Result: Purchased successfully");

        // Attempt to subdivide the parcel
        console2.log("=== SUBDIVIDING PARCEL ===");
        console2.log("Parent Parcel ID:", genesisId);
        console2.log("Owner:", buyer);
        vm.prank(buyer);
        ipb.exec(1, abi.encode(genesisId));
        uint256 child1 = genesisId + 1;
        uint256 child2 = genesisId + 2;
        uint256 child3 = genesisId + 3;
        uint256 child4 = genesisId + 4;
        console2.log("Result: Subdivided into child parcels:");
        console2.log("Child 1 ID:", child1);
        console2.log("Child 2 ID:", child2);
        console2.log("Child 3 ID:", child3);
        console2.log("Child 4 ID:", child4);

        // Attempt to merge the parcels back
        console2.log("=== MERGING PARCELS ===");
        console2.log("Merging parcel 1:", child1);
        console2.log("Merging parcel 2:", child2);
        console2.log("Merging parcel 3:", child3);
        console2.log("Merging parcel 4:", child4);
        console2.log("Owner:", buyer);
        vm.prank(buyer);
        ipb.exec(21, abi.encode(child1, child2, child3, child4));
        uint256 newParcelId = ipb.nextTokenId() - 1;
        console2.log("Result: Merged into new parcel:");
        console2.log("New Parcel ID:", newParcelId);
        console2.log("Owner:", buyer);
    }
}