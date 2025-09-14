// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {BasePOLTest} from "./BasePOLTest.t.sol";

contract CoreActionsTest is BasePOLTest {
    uint256 public genesisTokenId = 1;

    function test_subdivide_success() public {
        uint256 fee = 10e18; // subdivideFeePOL
        uint256 initialSellerBalance = pol.balanceOf(seller);
        uint256 initialFeeRecipientCredits = ipb.credits(feeRecipient);

        vm.prank(seller);
        ipb.exec(1, abi.encode(genesisTokenId));

        // Assert POL balance decreased
        assertEq(pol.balanceOf(seller), initialSellerBalance - fee);
        // Assert credits increased
        assertEq(ipb.credits(feeRecipient), initialFeeRecipientCredits + fee);
        // Assert contract POL balance unchanged (fees go to credits)
        assertEq(pol.balanceOf(address(ipb)), 0);
        // Assert original NFT burned
        vm.expectRevert(bytes4(keccak256("NotMinted()")));
        ipb.ownerOf(genesisTokenId);
        // Assert 4 new NFTs minted to seller
        uint256 firstNew = genesisTokenId + 1;
        for (uint256 i = 0; i < 4; i++) {
            assertEq(ipb.ownerOf(firstNew + i), seller);
        }
    }

    function test_subdivide_fail_insufficientAllowance() public {
        // Revoke allowance
        vm.prank(seller);
        pol.approve(address(ipb), 0);

        vm.prank(seller);
        vm.expectRevert(); // POL_TransferFail or from transferFrom
        ipb.exec(1, abi.encode(genesisTokenId));
    }

    function test_subdivide_fail_insufficientBalance() public {
        // Set balance to less than fee
        deal(address(pol), seller, 5e18);

        vm.prank(seller);
        vm.expectRevert(); // POL_TransferFail
        ipb.exec(1, abi.encode(genesisTokenId));
    }

    function test_merge_success() public {
        // First subdivide
        vm.prank(seller);
        ipb.exec(1, abi.encode(genesisTokenId));

        uint256 a = genesisTokenId + 1;
        uint256 b = a + 1;
        uint256 c = b + 1;
        uint256 d = c + 1;

        uint256 fee = 10e18; // mergeFeePOL
        uint256 initialSellerBalance = pol.balanceOf(seller);
        uint256 initialFeeRecipientCredits = ipb.credits(feeRecipient);

        vm.prank(seller);
        ipb.exec(21, abi.encode(a, b, c, d));

        // Assert POL balance decreased
        assertEq(pol.balanceOf(seller), initialSellerBalance - fee);
        // Assert credits increased
        assertEq(ipb.credits(feeRecipient), initialFeeRecipientCredits + fee);
        // Assert 4 NFTs burned
        for (uint256 i = 0; i < 4; i++) {
            vm.expectRevert(bytes4(keccak256("NotMinted()")));
            ipb.ownerOf(a + i);
        }
        // Assert new parent minted
        uint256 parentId = d + 1;
        assertEq(ipb.ownerOf(parentId), seller);
    }

    function test_merge_fail_insufficientAllowance() public {
        // First subdivide
        vm.prank(seller);
        ipb.exec(1, abi.encode(genesisTokenId));

        uint256 a = genesisTokenId + 1;
        uint256 b = a + 1;
        uint256 c = b + 1;
        uint256 d = c + 1;

        // Revoke allowance
        vm.prank(seller);
        pol.approve(address(ipb), 0);

        vm.prank(seller);
        vm.expectRevert();
        ipb.exec(21, abi.encode(a, b, c, d));
    }
}