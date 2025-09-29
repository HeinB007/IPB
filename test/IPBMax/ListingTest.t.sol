// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "forge-std/Test.sol";
import {IPB} from "../../contracts/IPB_Heavy/IPBMax.sol";

contract ListingTest is Test {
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

    function testListSuccess() public {
        uint256 tokenId = 1;
        uint120 price = 100e18;
        uint64 duration = 30 days;
        uint256 expiry = uint64(block.timestamp) + duration;

        vm.expectEmit(true, true, true, true);
        emit IPB.ParcelListed(tokenId, playerOne, price, true, expiry);

        vm.prank(playerOne);
        ipb.exec(3, abi.encode(tokenId, price, duration, uint256(block.timestamp + 1 hours)));

        // Check state
        (, , , , , uint8 state, , , , uint120 listPrice, uint64 listExpiry, , , , ) = ipb.getParcel(tokenId);
        assertEq(state, uint8(IPB.State.ACTIVE_LISTED));
        assertEq(listPrice, price);
        assertEq(listExpiry, expiry);
    }

    function testCancelListingByOwner() public {
        // List
        vm.prank(playerOne);
        ipb.exec(3, abi.encode(uint256(1), uint120(100e18), uint64(30 days), uint256(block.timestamp + 1 hours)));

        vm.expectEmit(true, false, false, false);
        emit IPB.ListingCancelled(uint256(1), playerOne);

        vm.prank(playerOne);
        ipb.exec(4, abi.encode(uint256(1)));

        // Check state
        (, , , , , uint8 state, , , , uint120 listPrice, uint64 listExpiry, , , , ) = ipb.getParcel(1);
        assertEq(state, uint8(IPB.State.ACTIVE_AVAILABLE));
        assertEq(listPrice, 0);
        assertEq(listExpiry, 0);
    }

    function testCancelListingByAnyoneIfExpired() public {
        // List
        vm.prank(playerOne);
        ipb.exec(3, abi.encode(uint256(1), uint120(100e18), uint64(1 days), uint256(block.timestamp + 1 hours)));

        // Expire
        vm.warp(block.timestamp + 2 days);

        vm.expectEmit(true, false, false, false);
        emit IPB.ListingCancelled(uint256(1), playerOne);

        vm.prank(buyer); // Anyone
        ipb.exec(4, abi.encode(uint256(1)));

        // Check state
        (, , , , , uint8 state, , , , uint120 listPrice, uint64 listExpiry, , , , ) = ipb.getParcel(1);
        assertEq(state, uint8(IPB.State.ACTIVE_AVAILABLE));
        assertEq(listPrice, 0);
        assertEq(listExpiry, 0);
    }

    function testListNonOwnerRevert() public {
        vm.prank(buyer);
        vm.expectRevert(IPB.NotOwner.selector);
        ipb.exec(3, abi.encode(uint256(1), uint120(100e18), uint64(30 days), uint256(block.timestamp + 1 hours)));
    }

    function testListInvalidStateRevert() public {
        // Already listed
        vm.prank(playerOne);
        ipb.exec(3, abi.encode(uint256(1), uint120(100e18), uint64(30 days), uint256(block.timestamp + 1 hours)));

        vm.prank(playerOne);
        vm.expectRevert(IPB.InvalidState.selector);
        ipb.exec(3, abi.encode(uint256(1), uint120(100e18), uint64(30 days), uint256(block.timestamp + 1 hours)));
    }

    function testListPriceTooHighRevert() public {
        vm.prank(playerOne);
        vm.expectRevert(IPB.PriceTooHigh.selector);
        ipb.exec(3, abi.encode(uint256(1), uint120(1_000_001e18), uint64(30 days), uint256(block.timestamp + 1 hours)));
    }

    function testListDurationTooLongRevert() public {
        vm.prank(playerOne);
        vm.expectRevert(IPB.InvalidParam.selector);
        ipb.exec(3, abi.encode(uint256(1), uint120(100e18), uint64(91 days), uint256(block.timestamp + 1 hours)));
    }

    function testListDeadlinePassedRevert() public {
        vm.prank(playerOne);
        vm.expectRevert(IPB.TransactionExpired.selector);
        ipb.exec(3, abi.encode(uint256(1), uint120(100e18), uint64(30 days), uint256(block.timestamp - 1)));
    }

    function testCancelNonExpiredByNonOwnerRevert() public {
        // List
        vm.prank(playerOne);
        ipb.exec(3, abi.encode(uint256(1), uint120(100e18), uint64(30 days), uint256(block.timestamp + 1 hours)));

        vm.prank(buyer);
        vm.expectRevert(IPB.Unauthorized.selector);
        ipb.exec(4, abi.encode(uint256(1)));
    }

    function testCancelNotListedRevert() public {
        vm.prank(playerOne);
        vm.expectRevert(IPB.NotListed.selector);
        ipb.exec(4, abi.encode(uint256(1)));
    }
}