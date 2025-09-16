// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "forge-std/Test.sol";
import {IPB} from "../../contracts/IPB_Heavy/IPBMax.sol";

contract ConcurrencyTest is Test {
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

    function testUserLockedRevert() public {
        // Manually set userActiveOp to non-zero
        vm.store(address(ipb), keccak256(abi.encode(playerOne, uint256(20))), bytes32(uint256(1)));

        // Try to start a new operation
        vm.prank(playerOne);
        vm.expectRevert(IPB.UserLocked.selector);
        ipb.exec(3, abi.encode(uint256(1), uint120(100e18), uint64(1 days), uint256(block.timestamp + 1 hours)));
    }

    function testAssetLockedRevert() public {
        // Manually set assetLocks[1].holder to buyer
        vm.store(address(ipb), keccak256(abi.encode(uint256(1), uint256(19))), bytes32(uint256(uint160(buyer))));

        // Try to operate on the parcel
        vm.prank(playerOne);
        vm.expectRevert(IPB.AssetLocked.selector);
        ipb.exec(3, abi.encode(uint256(1), uint120(100e18), uint64(1 days), uint256(block.timestamp + 1 hours)));
    }

    function testLockAcquisitionAndRelease() public {
        // Before operation
        assertEq(ipb.userActiveOp(playerOne), 0);
        (address holder,,) = ipb.assetLocks(1);
        assertEq(holder, address(0));

        // Perform operation
        vm.prank(playerOne);
        ipb.exec(3, abi.encode(uint256(1), uint120(100e18), uint64(1 days), uint256(block.timestamp + 1 hours)));

        // After operation, locks should be released
        assertEq(ipb.userActiveOp(playerOne), 0);
        (holder,,) = ipb.assetLocks(1);
        assertEq(holder, address(0));
    }

    function testLockReleaseOnRevert() public {
        // To test release on revert, perhaps call an operation that reverts internally
        // For example, invalid param
        vm.prank(playerOne);
        vm.expectRevert(IPB.InvalidParam.selector);
        ipb.exec(3, abi.encode(uint256(1), uint120(100e18), uint64(0), uint256(block.timestamp + 1 hours))); // duration 0 invalid

        // Locks should still be released
        assertEq(ipb.userActiveOp(playerOne), 0);
        (address holder,,) = ipb.assetLocks(1);
        assertEq(holder, address(0));
    }
}