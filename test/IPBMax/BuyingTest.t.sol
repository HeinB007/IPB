// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "forge-std/Test.sol";
import {IPB} from "../../contracts/IPB_Heavy/IPBMax.sol";

contract BuyingTest is Test {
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

        // List the parcel (use startPrank with tx.origin as playerOne for EOA check)
        vm.startPrank(playerOne, playerOne);
        ipb.exec(3, abi.encode(uint256(1), uint120(100e18), uint64(30 days), uint256(block.timestamp + 1 hours)));
        vm.stopPrank();
    }

    function testBuySuccess() public {
        uint256 tokenId = 1;
        uint120 maxPrice = 100e18;
        uint256 initialSellerCredits = ipb.credits(playerOne);
        uint256 initialFeeRecipientCredits = ipb.credits(feeRecipient);

        vm.expectEmit(true, true, false, false);
        emit IPB.Purchased(tokenId, playerOne, buyer, 100e18, 20e18); // fee = minFeePOL =20e18

        vm.prank(buyer, buyer);
        ipb.exec{value: 100e18}(5, abi.encode(tokenId, maxPrice, uint256(block.timestamp + 1 hours)));

        // Check ownership
        assertEq(ipb.ownerOf(tokenId), buyer);

        // Check credits
        assertEq(ipb.credits(playerOne), initialSellerCredits + 80e18); // 100 - 20
        assertEq(ipb.credits(feeRecipient), initialFeeRecipientCredits + 20e18);

        // Check state
        (, , , , , uint8 state, , , , uint120 listPrice, uint64 listExpiry, , , , ) = ipb.getParcel(tokenId);
        assertEq(state, uint8(IPB.State.ACTIVE_AVAILABLE));
        assertEq(listPrice, 0);
        assertEq(listExpiry, 0);
    }

    function testBuySellerRevert() public {
        vm.prank(playerOne, playerOne);
        vm.expectRevert(IPB.Unauthorized.selector);
        ipb.exec{value: 100e18}(5, abi.encode(uint256(1), uint120(100e18), uint256(block.timestamp + 1 hours)));
    }

    function testBuyExpiredRevert() public {
        // Expire the listing
        vm.warp(block.timestamp + 31 days);

        vm.prank(buyer, buyer);
        vm.expectRevert(IPB.ListingExpired.selector);
        ipb.exec{value: 100e18}(5, abi.encode(uint256(1), uint120(100e18), uint256(block.timestamp + 1 hours)));
    }

    function testBuyNotListedRevert() public {
        // Cancel the listing
        vm.prank(playerOne, playerOne);
        ipb.exec(4, abi.encode(uint256(1)));

        vm.prank(buyer, buyer);
        vm.expectRevert(IPB.NotListed.selector);
        ipb.exec{value: 100e18}(5, abi.encode(uint256(1), uint120(100e18), uint256(block.timestamp + 1 hours)));
    }

    function testBuyMaxPriceTooLowRevert() public {
        vm.prank(buyer, buyer);
        vm.expectRevert(IPB.PriceTooHigh.selector);
        ipb.exec{value: 100e18}(5, abi.encode(uint256(1), uint120(99e18), uint256(block.timestamp + 1 hours)));
    }

    function testBuyInvalidValueRevert() public {
        // Send incorrect value (99e18 instead of 100e18)
        vm.prank(buyer, buyer);
        vm.expectRevert(IPB.InvalidValue.selector);
        ipb.exec{value: 99e18}(5, abi.encode(uint256(1), uint120(100e18), uint256(block.timestamp + 1 hours)));
    }

    function testBuyDeadlinePassedRevert() public {
        vm.prank(buyer, buyer);
        vm.expectRevert(IPB.TransactionExpired.selector);
        ipb.exec{value: 100e18}(5, abi.encode(uint256(1), uint120(100e18), uint256(block.timestamp - 1)));
    }
}