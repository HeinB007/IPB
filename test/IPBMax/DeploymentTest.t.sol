// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "forge-std/Test.sol";
import {IPB} from "../../contracts/IPB_Heavy/IPBMax.sol";

contract DeploymentTest is Test {
    IPB public ipb;
    address admin = address(1);
    address playerOne = address(2);
    address feeRecipient = address(4);

    function setUp() public {
        // Give native POL to users
        vm.deal(playerOne, 1000e18);

        // Deploy IPB
        ipb = new IPB(playerOne, feeRecipient);
    }

    function testDeploySuccess() public {
        // Check initial admin
        assertEq(ipb.admin(), address(this)); // Constructor sets admin to msg.sender

        // Check fee recipient
        assertEq(ipb.feeRecipient(), feeRecipient);

        // Check minFeeNative
        assertEq(ipb.minFeeNative(), 20e18);

        // Check maxListDuration
        assertEq(ipb.maxListDuration(), 90 days);

        // Check maxRentDays
        assertEq(ipb.maxRentDays(), 365);

        // Check paused
        assertFalse(ipb.paused());
    }

    function testGenesisParcelMinted() public {
        uint256 genesisId = 1;

        // Check owner
        assertEq(ipb.ownerOf(genesisId), playerOne);

        // Check coordinates
        (
            address owner_,
            uint32 x1,
            uint32 y1,
            uint32 x2,
            uint32 y2,
            uint8 state,
            address tenant,
            uint64 rentalExpiry,
            uint64 lastUpdated,
            uint120 listPrice,
            uint64 listExpiry,
            string memory name_,
            string memory description_,
            string memory url_,
            string memory mediaUrl_
        ) = ipb.getParcel(genesisId);

        assertEq(owner_, playerOne);
        assertEq(x1, 0);
        assertEq(y1, 0);
        assertEq(x2, 8192);
        assertEq(y2, 8192);
        assertEq(state, uint8(IPB.State.ACTIVE_AVAILABLE));
        assertEq(tenant, address(0));
        assertEq(rentalExpiry, 0);
        assertEq(listPrice, 0);
        assertEq(listExpiry, 0);
        assertEq(name_, "Genesis Parcel");
        assertEq(description_, "The original 8192x8192 parcel.");
        assertEq(url_, "");
        assertEq(mediaUrl_, "");
    }

    function testNextTokenIdSet() public {
        assertEq(ipb.nextTokenId(), 2);
    }

    function testRevertZeroPlayerOne() public {
        vm.expectRevert(IPB.ZeroAddress.selector);
        new IPB(address(0), feeRecipient);
    }

    function testRevertZeroFeeRecipient() public {
        vm.expectRevert(IPB.ZeroAddress.selector);
        new IPB(playerOne, address(0));
    }
}