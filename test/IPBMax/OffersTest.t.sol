// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "forge-std/Test.sol";
import {IPB} from "../../contracts/IPB_Heavy/IPBMax.sol";

contract OffersTest is Test {
    IPB public ipb;
    address admin = address(1);
    address playerOne = address(2);
    address buyer = address(3);
    address feeRecipient = address(4);
    address offerer = address(5);

    function setUp() public {
        // Give native POL to users
        vm.deal(playerOne, 1000e18);
        vm.deal(buyer, 1000e18);
        vm.deal(offerer, 1000e18);

        // Deploy IPB
        ipb = new IPB(playerOne, feeRecipient);
    }

    function testMakeOfferSuccess() public {
        uint256 tokenId = 1;
        uint128 amount = 50e18;
        uint64 expiry = uint64(block.timestamp + 2 days);

        vm.expectEmit(true, true, true, true);
        emit IPB.OfferMade(tokenId, buyer, playerOne, amount, expiry, 0, 0, feeRecipient);

        vm.prank(buyer);
        ipb.exec(6, abi.encode(tokenId, amount, expiry, uint256(block.timestamp + 1 hours)));

        // Check offer
        (address buyer_, uint128 amt, uint64 exp) = ipb.offers(tokenId);
        assertEq(buyer_, buyer);
        assertEq(amt, amount);
        assertEq(exp, expiry);
    }

    function testOutbidOffer() public {
        uint256 tokenId = 1;
        uint128 amount1 = 50e18;
        uint128 amount2 = 55e18; // 5% higher
        uint64 expiry = uint64(block.timestamp + 2 days);

        // First offer
        vm.prank(buyer);
        ipb.exec(6, abi.encode(tokenId, amount1, expiry, uint256(block.timestamp + 1 hours)));

        uint256 initialCredits = ipb.credits(buyer);

        // Second offer
        vm.prank(offerer); // Different buyer
        ipb.exec(6, abi.encode(tokenId, amount2, expiry, uint256(block.timestamp + 1 hours)));

        // Check first buyer refunded
        assertEq(ipb.credits(buyer), initialCredits + amount1);

        // Check new offer
        (address buyer_, uint128 amt, ) = ipb.offers(tokenId);
        assertEq(buyer_, offerer);
        assertEq(amt, amount2);
    }

    function testCancelOfferByOfferer() public {
        // Make offer
        vm.prank(buyer);
        ipb.exec(6, abi.encode(uint256(1), uint128(50e18), uint64(block.timestamp + 2 days), uint256(block.timestamp + 1 hours)));

        uint256 initialCredits = ipb.credits(buyer);

        vm.expectEmit(true, false, false, false);
        emit IPB.OfferCancelled(uint256(1), buyer);

        vm.prank(buyer);
        ipb.exec(7, abi.encode(uint256(1)));

        // Check refunded
        assertEq(ipb.credits(buyer), initialCredits + 50e18);

        // Check offer cleared
        (address buyer_, , ) = ipb.offers(1);
        assertEq(buyer_, address(0));
    }

    function testCancelOfferByOwner() public {
        // Make offer
        vm.prank(buyer);
        ipb.exec(6, abi.encode(uint256(1), uint128(50e18), uint64(block.timestamp + 2 days), uint256(block.timestamp + 1 hours)));

        uint256 initialCredits = ipb.credits(buyer);

        vm.expectEmit(true, false, false, false);
        emit IPB.OfferCancelled(uint256(1), buyer);

        vm.prank(playerOne);
        ipb.exec(7, abi.encode(uint256(1)));

        // Check refunded
        assertEq(ipb.credits(buyer), initialCredits + 50e18);
    }

    function testCancelExpiredOfferByAnyone() public {
        // Make offer
        vm.prank(buyer);
        ipb.exec(6, abi.encode(uint256(1), uint128(50e18), uint64(block.timestamp + 1 days), uint256(block.timestamp + 1 hours)));

        // Expire
        vm.warp(block.timestamp + 2 days);

        uint256 initialCredits = ipb.credits(buyer);

        vm.expectEmit(true, false, false, false);
        emit IPB.OfferCancelled(uint256(1), buyer);

        vm.prank(playerOne);
        ipb.exec(7, abi.encode(uint256(1)));

        // Check refunded
        assertEq(ipb.credits(buyer), initialCredits + 50e18);
    }

    function testMakeOfferOwnerRevert() public {
        vm.prank(playerOne);
        vm.expectRevert(IPB.Unauthorized.selector);
        ipb.exec(6, abi.encode(uint256(1), uint128(50e18), uint64(block.timestamp + 2 days), uint256(block.timestamp + 1 hours)));
    }

    function testMakeOfferNotAvailableRevert() public {
        // List the parcel
        vm.prank(playerOne);
        ipb.exec(3, abi.encode(uint256(1), uint120(100e18), uint64(30 days), uint256(block.timestamp + 1 hours)));

        vm.prank(buyer);
        vm.expectRevert(IPB.InvalidState.selector);
        ipb.exec(6, abi.encode(uint256(1), uint128(50e18), uint64(block.timestamp + 2 days), uint256(block.timestamp + 1 hours)));
    }

    function testMakeOfferAmountTooHighRevert() public {
        vm.prank(buyer);
        vm.expectRevert(IPB.PriceTooHigh.selector);
        ipb.exec(6, abi.encode(uint256(1), uint128(1_000_001e18), uint64(block.timestamp + 2 days), uint256(block.timestamp + 1 hours)));
    }

    function testMakeOfferExpiryTooSoonRevert() public {
        vm.prank(buyer);
        vm.expectRevert(IPB.InvalidParam.selector);
        ipb.exec(6, abi.encode(uint256(1), uint128(50e18), uint64(block.timestamp + 50), uint256(block.timestamp + 1 hours)));
    }

    function testOutbidTooLowRevert() public {
        // First offer
        vm.prank(buyer);
        ipb.exec(6, abi.encode(uint256(1), uint128(50e18), uint64(block.timestamp + 2 days), uint256(block.timestamp + 1 hours)));

        // Second offer too low
        vm.prank(offerer);
        vm.expectRevert(IPB.OfferTooLow.selector);
        ipb.exec(6, abi.encode(uint256(1), uint128(52e18), uint64(block.timestamp + 2 days), uint256(block.timestamp + 1 hours))); // 52 < 50*1.05 = 52.5
    }

    function testCancelNoOfferRevert() public {
        vm.prank(buyer);
        vm.expectRevert(IPB.NoActiveOffer.selector);
        ipb.exec(7, abi.encode(uint256(1)));
    }

    function testMakeOfferDeadlinePassedRevert() public {
        vm.prank(buyer);
        vm.expectRevert(IPB.TransactionExpired.selector);
        ipb.exec(6, abi.encode(uint256(1), uint128(50e18), uint64(block.timestamp + 2 days), uint256(block.timestamp - 1)));
    }
}