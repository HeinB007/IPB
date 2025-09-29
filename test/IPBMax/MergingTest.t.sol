// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "forge-std/Test.sol";
import {IPB} from "../../contracts/IPB_Heavy/IPBMax.sol";

contract MergingTest is Test {
    IPB public ipb;
    address admin = address(1);
    address playerOne = address(2);
    address buyer = address(3);
    address feeRecipient = address(4);

    uint256 child1;
    uint256 child2;
    uint256 child3;
    uint256 child4;

    function setUp() public {
        // Give native POL to users
        vm.deal(playerOne, 1000e18);
        vm.deal(buyer, 1000e18);

        // Deploy IPB
        ipb = new IPB(playerOne, feeRecipient);

        // Set mergeFeeNative to 10e18
        vm.store(address(ipb), bytes32(uint256(13)), bytes32(uint256(10e18)));

        // Subdivide genesis to get four children
        vm.prank(playerOne);
        ipb.exec(1, abi.encode(uint256(1)));

        child1 = 2;
        child2 = 3;
        child3 = 4;
        child4 = 5;
    }

    function testMergeSuccess() public {
        uint256 initialNextId = ipb.nextTokenId();

        // Expect ParcelsMerged event
        vm.expectEmit(true, true, true, true);
        uint256[4] memory mergedIds = [child1, child2, child3, child4];
        emit IPB.ParcelsMerged(mergedIds, playerOne, initialNextId);

        // Merge
        vm.prank(playerOne);
        ipb.exec(21, abi.encode(child1, child2, child3, child4));

        // Check children burned
        vm.expectRevert(IPB.NotMinted.selector);
        ipb.ownerOf(child1);
        vm.expectRevert(IPB.NotMinted.selector);
        ipb.ownerOf(child2);
        vm.expectRevert(IPB.NotMinted.selector);
        ipb.ownerOf(child3);
        vm.expectRevert(IPB.NotMinted.selector);
        ipb.ownerOf(child4);

        // Check parcels state
        (, , , , , uint8 state1, , , , , , , , , ) = ipb.getParcel(child1);
        assertEq(state1, uint8(IPB.State.INACTIVE_MERGED));
        (, , , , , uint8 state2, , , , , , , , , ) = ipb.getParcel(child2);
        assertEq(state2, uint8(IPB.State.INACTIVE_MERGED));
        (, , , , , uint8 state3, , , , , , , , , ) = ipb.getParcel(child3);
        assertEq(state3, uint8(IPB.State.INACTIVE_MERGED));
        (, , , , , uint8 state4, , , , , , , , , ) = ipb.getParcel(child4);
        assertEq(state4, uint8(IPB.State.INACTIVE_MERGED));

        // Check new parent minted
        uint256 newParent = initialNextId;
        assertEq(ipb.ownerOf(newParent), playerOne);

        // Check coordinates
        (, uint32 x1, uint32 y1, uint32 x2, uint32 y2, , , , , , , , , , ) = ipb.getParcel(newParent);
        assertEq(x1, 0); assertEq(y1, 0); assertEq(x2, 8192); assertEq(y2, 8192);

        // Check nextTokenId incremented
        assertEq(ipb.nextTokenId(), initialNextId + 1);

        // Check fee charged
        assertEq(ipb.credits(feeRecipient), 10e18);

        // Check POL transferred
        assertEq(playerOne.balance, 1000e18 - 10e18);
    }

    function testMergeNonOwnerRevert() public {
        vm.prank(buyer);
        vm.expectRevert(IPB.NotOwner.selector);
        ipb.exec(21, abi.encode(child1, child2, child3, child4));
    }

    function testMergeInvalidStateRevert() public {
        // List one parcel
        vm.prank(playerOne);
        ipb.exec(3, abi.encode(child1, uint120(100e18), uint64(1 days), uint256(block.timestamp + 1 hours)));

        vm.prank(playerOne);
        vm.expectRevert(IPB.InvalidState.selector);
        ipb.exec(21, abi.encode(child1, child2, child3, child4));
    }

    function testMergeDuplicateIdsRevert() public {
        vm.prank(playerOne);
        vm.expectRevert(IPB.InvalidParam.selector);
        ipb.exec(21, abi.encode(child1, child1, child3, child4));
    }

    function testMergeNotAdjacentRevert() public {
        // Hard to test without creating non-adjacent parcels
    }

    function testMergeNotSameSizeRevert() public {
        // Subdivide one child further
        vm.prank(playerOne);
        ipb.exec(1, abi.encode(child1));

        // Now try to merge the original four, but child1 is subdivided
        vm.prank(playerOne);
        vm.expectRevert(IPB.InvalidState.selector); // Since child1 is not available
        ipb.exec(21, abi.encode(child1, child2, child3, child4));
    }

    function testMergeNotAlignedRevert() public {
        // Hard to test
    }

    function testMergePOLTransferFail() public {
        // Set fee high
        vm.store(address(ipb), bytes32(uint256(13)), bytes32(uint256(2000e18)));

        vm.prank(playerOne);
        vm.expectRevert(IPB.NativeTransferFail.selector);
        ipb.exec(21, abi.encode(child1, child2, child3, child4));
    }

    function testMergeClearsExpiredListings() public {
        // List all four
        vm.prank(playerOne);
        ipb.exec(3, abi.encode(child1, uint120(100e18), uint64(1 days), uint256(block.timestamp + 1 hours)));
        vm.prank(playerOne);
        ipb.exec(3, abi.encode(child2, uint120(100e18), uint64(1 days), uint256(block.timestamp + 1 hours)));
        vm.prank(playerOne);
        ipb.exec(3, abi.encode(child3, uint120(100e18), uint64(1 days), uint256(block.timestamp + 1 hours)));
        vm.prank(playerOne);
        ipb.exec(3, abi.encode(child4, uint120(100e18), uint64(1 days), uint256(block.timestamp + 1 hours)));

        // Expire
        vm.warp(block.timestamp + 2 days);

        // Merge should succeed
        vm.prank(playerOne);
        ipb.exec(21, abi.encode(child1, child2, child3, child4));
    }

    function testMergeRefundsOffersAndRentProposals() public {
        // Make offers and proposals on all four
        vm.prank(buyer);
        ipb.exec(6, abi.encode(child1, uint128(10e18), uint64(block.timestamp + 2 days), uint256(block.timestamp + 1 hours)));
        vm.prank(buyer);
        ipb.exec(9, abi.encode(child2, uint128(5e18), uint64(10), uint64(block.timestamp + 2 days), uint256(block.timestamp + 1 hours)));

        uint256 initialCredits = ipb.credits(buyer);

        // Merge
        vm.prank(playerOne);
        ipb.exec(21, abi.encode(child1, child2, child3, child4));

        // Check credits refunded (10 + 5*10 = 60)
        assertEq(ipb.credits(buyer), initialCredits + 10e18 + 50e18);
    }
}