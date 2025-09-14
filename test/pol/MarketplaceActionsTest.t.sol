// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {BasePOLTest} from "./BasePOLTest.t.sol";

contract MarketplaceActionsTest is BasePOLTest {
    uint256 public tokenId = 1; // genesis

    function test_buyListed_success() public {
        uint256 price = 100e18;
        uint256 maxPrice = price;
        uint64 duration = 1 days;
        uint256 deadline = block.timestamp + 1 hours;

        // Seller lists
        vm.prank(seller);
        ipb.exec(3, abi.encode(tokenId, uint120(price), duration, deadline));

        uint256 initialBuyerBalance = pol.balanceOf(buyer1);
        uint256 initialSellerCredits = ipb.credits(seller);
        uint256 initialFeeRecipientCredits = ipb.credits(feeRecipient);

        // Buyer buys
        vm.prank(buyer1);
        ipb.exec(5, abi.encode(tokenId, uint120(maxPrice), deadline));

        uint256 fee = (price * 500) / 10000; // 5%
        uint256 toSeller = price - fee;

        assertEq(pol.balanceOf(buyer1), initialBuyerBalance - price);
        assertEq(ipb.credits(seller), initialSellerCredits + toSeller);
        assertEq(ipb.credits(feeRecipient), initialFeeRecipientCredits + fee);
        assertEq(pol.balanceOf(address(ipb)), 0);
        assertEq(ipb.ownerOf(tokenId), buyer1);
    }

    function test_makeOffer_success() public {
        uint128 amount = 50e18;
        uint64 expiry = uint64(block.timestamp + 1 days);
        uint256 deadline = block.timestamp + 1 hours;

        uint256 initialBuyerBalance = pol.balanceOf(buyer1);
        uint256 initialContractBalance = pol.balanceOf(address(ipb));

        vm.prank(buyer1);
        ipb.exec(6, abi.encode(tokenId, amount, expiry, deadline));

        assertEq(pol.balanceOf(buyer1), initialBuyerBalance - amount);
        assertEq(pol.balanceOf(address(ipb)), initialContractBalance + amount);
        (address buyer,,) = ipb.offers(tokenId);
        assertEq(buyer, buyer1);
    }

    function test_acceptOffer_success() public {
        // Make offer first
        uint128 amount = 50e18;
        uint64 expiry = uint64(block.timestamp + 1 days);
        uint256 deadline = block.timestamp + 1 hours;
        vm.prank(buyer1);
        ipb.exec(6, abi.encode(tokenId, amount, expiry, deadline));

        uint256 initialContractBalance = pol.balanceOf(address(ipb));
        uint256 initialSellerCredits = ipb.credits(seller);
        uint256 initialFeeRecipientCredits = ipb.credits(feeRecipient);

        // Seller accepts
        vm.prank(seller);
        ipb.exec(8, abi.encode(tokenId, deadline));

        uint256 fee = (uint256(amount) * 500) / 10000;
        uint256 toSeller = uint256(amount) - fee;

        assertEq(pol.balanceOf(address(ipb)), initialContractBalance); // unchanged
        assertEq(ipb.credits(seller), initialSellerCredits + toSeller);
        assertEq(ipb.credits(feeRecipient), initialFeeRecipientCredits + fee);
        assertEq(ipb.ownerOf(tokenId), buyer1);
        (address buyer,,) = ipb.offers(tokenId);
        assertEq(buyer, address(0)); // cleared
    }

    function test_outbidOffer_success() public {
        // Buyer1 offers 50
        uint128 amount1 = 50e18;
        uint64 expiry = uint64(block.timestamp + 1 days);
        uint256 deadline = block.timestamp + 1 hours;
        vm.prank(buyer1);
        ipb.exec(6, abi.encode(tokenId, amount1, expiry, deadline));

        uint256 initialBuyer1Credits = ipb.credits(buyer1);
        uint256 initialBuyer2Balance = pol.balanceOf(buyer2);
        uint256 initialContractBalance = pol.balanceOf(address(ipb));

        // Buyer2 outbids with 60
        uint128 amount2 = 60e18;
        vm.prank(buyer2);
        ipb.exec(6, abi.encode(tokenId, amount2, expiry, deadline));

        assertEq(pol.balanceOf(buyer2), initialBuyer2Balance - amount2);
        assertEq(ipb.credits(buyer1), initialBuyer1Credits + amount1); // refunded
        assertEq(pol.balanceOf(address(ipb)), initialContractBalance - amount1 + amount2); // 50 refunded, 60 added
        (address buyer,,) = ipb.offers(tokenId);
        assertEq(buyer, buyer2);
    }

    function test_cancelOffer_success() public {
        // Make offer
        uint128 amount = 50e18;
        uint64 expiry = uint64(block.timestamp + 1 days);
        uint256 deadline = block.timestamp + 1 hours;
        vm.prank(buyer1);
        ipb.exec(6, abi.encode(tokenId, amount, expiry, deadline));

        uint256 initialBuyerCredits = ipb.credits(buyer1);
        uint256 initialContractBalance = pol.balanceOf(address(ipb));

        // Cancel
        vm.prank(buyer1);
        ipb.exec(7, abi.encode(tokenId));

        assertEq(ipb.credits(buyer1), initialBuyerCredits + amount);
        assertEq(pol.balanceOf(address(ipb)), initialContractBalance); // unchanged
        (address buyer,,) = ipb.offers(tokenId);
        assertEq(buyer, address(0));
    }

    function test_proposeRent_and_acceptRent_and_cancelRent() public {
        uint128 dailyRate = 10e18;
        uint64 daysCount = 5;
        uint256 total = uint256(dailyRate) * daysCount; // 50e18
        uint64 expiry = uint64(block.timestamp + 1 days);
        uint256 deadline = block.timestamp + 1 hours;

        // Propose rent
        vm.prank(buyer1);
        ipb.exec(9, abi.encode(tokenId, dailyRate, daysCount, expiry, deadline));

        uint256 initialContractBalance = pol.balanceOf(address(ipb));
        assertEq(pol.balanceOf(address(ipb)), initialContractBalance + total);

        // Accept rent
        uint256 initialSellerCredits = ipb.credits(seller);
        uint256 initialFeeRecipientCredits = ipb.credits(feeRecipient);
        vm.prank(seller);
        ipb.exec(11, abi.encode(tokenId, deadline));

        uint256 fee = (total * 500) / 10000;
        uint256 toSeller = total - fee;
        assertEq(ipb.credits(seller), initialSellerCredits + toSeller);
        assertEq(ipb.credits(feeRecipient), initialFeeRecipientCredits + fee);
        assertEq(pol.balanceOf(address(ipb)), initialContractBalance); // unchanged after accept

        // Now cancel would be after accept, but cancel is before accept.
        // For cancel, need separate test.
    }

    function test_cancelRentProposal_success() public {
        uint128 dailyRate = 10e18;
        uint64 daysCount = 5;
        uint256 total = uint256(dailyRate) * daysCount;
        uint64 expiry = uint64(block.timestamp + 1 days);
        uint256 deadline = block.timestamp + 1 hours;

        vm.prank(buyer1);
        ipb.exec(9, abi.encode(tokenId, dailyRate, daysCount, expiry, deadline));

        uint256 initialBuyerCredits = ipb.credits(buyer1);
        uint256 initialContractBalance = pol.balanceOf(address(ipb));

        vm.prank(buyer1);
        ipb.exec(10, abi.encode(tokenId));

        assertEq(ipb.credits(buyer1), initialBuyerCredits + total);
        assertEq(pol.balanceOf(address(ipb)), initialContractBalance);
        (address proposer,,,,) = ipb.rentProposals(tokenId);
        assertEq(proposer, address(0));
    }
}