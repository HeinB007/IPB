// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {BasePOLTest} from "./BasePOLTest.t.sol";

contract PauseTest is BasePOLTest {
    function test_pause_disallowsPOL_interactions() public {
        vm.prank(admin);
        ipb.setPaused(true);

        uint256 deadline = block.timestamp + 1 hours;

        // Subdivide
        vm.prank(seller);
        vm.expectRevert(bytes4(keccak256("ContractPaused()")));
        ipb.exec(1, abi.encode(1));

        // Buy listed - but need listing first, but since paused, can't list either? Wait, list is op=3, which is not safe.
        // The modifier checks op, and list is op=3, not in safe ops.
        vm.prank(seller);
        vm.expectRevert(bytes4(keccak256("ContractPaused()")));
        ipb.exec(3, abi.encode(1, uint120(100e18), uint64(1 days), deadline));

        // Make offer
        vm.prank(buyer1);
        vm.expectRevert(bytes4(keccak256("ContractPaused()")));
        ipb.exec(6, abi.encode(1, uint128(50e18), uint64(block.timestamp + 1 days), deadline));

        // Propose rent
        vm.prank(buyer1);
        vm.expectRevert(bytes4(keccak256("ContractPaused()")));
        ipb.exec(9, abi.encode(1, uint128(10e18), uint64(5), uint64(block.timestamp + 1 days), deadline));
    }

    function test_pause_allowsPOL_cleanup() public {
        // Set up offer and rent proposal
        uint256 deadline = block.timestamp + 1 hours;
        vm.prank(buyer1);
        ipb.exec(6, abi.encode(1, uint128(50e18), uint64(block.timestamp + 1 days), deadline));

        vm.prank(buyer1);
        ipb.exec(9, abi.encode(1, uint128(10e18), uint64(5), uint64(block.timestamp + 1 days), deadline));

        // Now pause
        vm.prank(admin);
        ipb.setPaused(true);

        // Cancel offer
        uint256 buyer1CreditsBefore = ipb.credits(buyer1);
        vm.prank(buyer1);
        ipb.exec(7, abi.encode(1)); // cancelOffer
        assertEq(ipb.credits(buyer1), buyer1CreditsBefore + 50e18);

        // Cancel rent proposal
        vm.prank(buyer1);
        ipb.exec(10, abi.encode(1)); // cancelRentProposal
        assertEq(ipb.credits(buyer1), buyer1CreditsBefore + 50e18 + 50e18); // 10*5=50

        // Withdraw credits - but need POL in contract, from the escrows
        uint256 polBefore = pol.balanceOf(buyer1);
        vm.prank(buyer1);
        ipb.exec(15, abi.encode(0)); // withdraw full
        assertEq(ipb.credits(buyer1), 0);
        assertEq(pol.balanceOf(buyer1), polBefore + 100e18);
    }
}