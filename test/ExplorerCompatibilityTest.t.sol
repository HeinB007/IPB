// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../contracts/IPB_Heavy/IPBMaxV2.sol";

contract ExplorerCompatibilityTest is Test {
    IPBMaxV2 public ipb;
    address public playerOne = address(0x1);
    address public feeRecipient = address(0x2);

    function setUp() public {
        ipb = new IPBMaxV2();
        ipb.initialize(address(this), playerOne, feeRecipient);
    }

    function test_supportsInterface() public view {
        // ERC165
        assertTrue(ipb.supportsInterface(0x01ffc9a7), "Should support ERC165");

        // ERC721
        assertTrue(ipb.supportsInterface(0x80ac58cd), "Should support ERC721");

        // ERC721Metadata
        assertTrue(ipb.supportsInterface(0x5b5e139f), "Should support ERC721Metadata");

        // Random interface (should be false)
        assertFalse(ipb.supportsInterface(0x12345678), "Should not support random interface");
    }

    function test_totalSupply() public view {
        // Initially, we have the genesis token (ID 1)
        assertEq(ipb.totalSupply(), 1, "Should have 1 token initially");
    }

    function test_maxPossibleParcels() public view {
        // (8192 / 8) ^ 2 = 1024 ^ 2 = 1,048,576
        assertEq(ipb.maxPossibleParcels(), 1048576, "Max possible parcels should be 1,048,576");
    }

    function test_minParcelSize() public view {
        assertEq(ipb.minParcelSize(), 8, "Min parcel size should be 8");
    }

    function test_totalSupplyAfterSubdivide() public {
        vm.startPrank(playerOne, playerOne); // Second param sets tx.origin

        // Initial supply
        assertEq(ipb.totalSupply(), 1, "Should have 1 token initially");

        // Subdivide the genesis token
        bytes memory subdivideData = abi.encode(1); // tokenId 1
        ipb.exec{value: 0}(1, subdivideData); // op 1 = subdivide

        // After subdividing: 1 burned, 4 new created
        // nextTokenId goes from 2 to 6 (4 new tokens)
        // totalBurned = 1
        // totalSupply = (6 - 1) - 1 = 4
        assertEq(ipb.totalSupply(), 4, "Should have 4 tokens after subdividing");
        assertEq(ipb.totalBurned(), 1, "Should have 1 burned token");

        vm.stopPrank();
    }

    function test_totalSupplyAfterMerge() public {
        vm.startPrank(playerOne, playerOne); // Second param sets tx.origin

        // First subdivide to get 4 parcels
        bytes memory subdivideData = abi.encode(1);
        ipb.exec{value: 0}(1, subdivideData);

        uint256 supplyAfterSubdivide = ipb.totalSupply();
        assertEq(supplyAfterSubdivide, 4, "Should have 4 tokens after subdividing");

        // Now merge them back
        bytes memory mergeData = abi.encode(2, 3, 4, 5); // The 4 new token IDs
        ipb.exec{value: 0}(21, mergeData); // op 21 = merge

        // After merging: 4 more burned, 1 new created
        // nextTokenId goes from 6 to 7 (1 new token)
        // totalBurned = 1 + 4 = 5
        // totalSupply = (7 - 1) - 5 = 1
        assertEq(ipb.totalSupply(), 1, "Should have 1 token after merging");
        assertEq(ipb.totalBurned(), 5, "Should have 5 burned tokens total");

        vm.stopPrank();
    }
}