// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../contracts/IPB_Heavy/IPBMaxV1.sol";
import "../contracts/IPB_Heavy/IPBMaxTransparentUpgradeableProxy.sol";

contract MergeOptimizationTest is Test {
    IPB public ipb;

    // CRITICAL FIX: Separate proxy admin from implementation admin
    address constant proxyOwner = address(0xAA11CE);  // Controls proxy upgrades
    address constant appAdmin = address(0x3);         // Controls implementation logic
    address constant playerOne = address(0x1);
    address constant bob = address(0x2);
    address constant feeRecipient = address(0x4);

    // Events to match contract
    event ListingCancelled(uint256 indexed tokenId, address indexed seller);
    event MediaUpdateRejected(uint256 indexed tokenId, string reason);
    event ParcelsMerged(uint256[4] mergedParcelIds, address indexed owner, uint256 indexed newParcelId);

    function setUp() public {
        // Deploy implementation
        IPB impl = new IPB();

        // Initialize data for proxy
        bytes memory initData = abi.encodeWithSelector(
            IPB.initialize.selector,
            appAdmin,     // Implementation admin (NOT proxy admin)
            playerOne,    // Genesis owner
            feeRecipient  // Fee recipient EOA
        );

        // Deploy proxy with SEPARATE proxy admin
        IPBMaxTransparentUpgradeableProxy proxy = new IPBMaxTransparentUpgradeableProxy(
            address(impl),
            proxyOwner,   // Proxy admin owner (different from appAdmin)
            initData
        );

        ipb = IPB(payable(address(proxy)));

        // Fund test accounts
        vm.deal(playerOne, 1000e18);
        vm.deal(bob, 1000e18);
    }

    // Test 1: Block merge on persistent lock
    function test_MergeBlockedByPersistentMediaLock() public {
        uint256[4] memory ids = _createMergeableParcels();

        // Create media update request on parcel b (sets persistent lock)
        bytes memory mediaData = abi.encode(
            ids[1],
            "siteUrl",
            "imageUrl",
            "name",
            "desc",
            keccak256(abi.encode("siteUrl", "imageUrl", "name", "desc"))
        );

        uint256 fee = ipb.mediaUpdateFeeNative(); // defaults to 1e18
        vm.prank(playerOne);
        ipb.exec{value: fee}(13, mediaData);

        // Verify lock exists (AssetLock: holder, expiry, op)
        (address holder,,) = ipb.assetLocks(ids[1]);
        assertEq(holder, playerOne, "Lock should be held by requester");

        // Attempt merge - expect AssetLocked
        vm.prank(playerOne);
        bytes memory mergeData = abi.encode(ids[0], ids[1], ids[2], ids[3]);
        vm.expectRevert(IPB.AssetLocked.selector);
        ipb.exec(21, mergeData);
    }

    // Test 2: No stale artifacts after merge
    function test_MergeCleansUpAllArtifacts() public {
        uint256[4] memory ids = _createMergeableParcels();

        // Pre-check: no locks or media requests
        for (uint256 i = 0; i < 4; i++) {
            (address holder,,) = ipb.assetLocks(ids[i]);
            assertEq(holder, address(0), "No lock before merge");

            // MediaUpdateRequest: 7 fields
            (address requester,,,,,,) = ipb.mediaRequests(ids[i]);
            assertEq(requester, address(0), "No media request before merge");
        }

        // Execute merge
        vm.prank(playerOne);
        bytes memory mergeData = abi.encode(ids[0], ids[1], ids[2], ids[3]);
        ipb.exec(21, mergeData);

        // Verify children burned and clean
        for (uint256 i = 0; i < 4; i++) {
            (address holder,,) = ipb.assetLocks(ids[i]);
            assertEq(holder, address(0), "Lock cleared after merge");

            (address requester,,,,,,) = ipb.mediaRequests(ids[i]);
            assertEq(requester, address(0), "Media request cleared");

            vm.expectRevert(IPB.NotMinted.selector);
            ipb.ownerOf(ids[i]);
        }

        // Verify parent exists and is clean
        uint256 parentId = ipb.nextTokenId() - 1;
        assertEq(ipb.ownerOf(parentId), playerOne);
        (address parentHolder,,) = ipb.assetLocks(parentId);
        assertEq(parentHolder, address(0), "Parent has no lock");
    }

    // Test 3: Merge respects pause (FIXED: uses appAdmin, not proxyOwner)
    function test_MergeRespectsPause() public {
        uint256[4] memory ids = _createMergeableParcels();

        // appAdmin pauses contract (this now works correctly)
        vm.prank(appAdmin);
        ipb.setPaused(true);

        // Attempt merge - expect ContractPaused
        vm.prank(playerOne);
        bytes memory mergeData = abi.encode(ids[0], ids[1], ids[2], ids[3]);
        vm.expectRevert(IPB.ContractPaused.selector);
        ipb.exec(21, mergeData);
    }

    // Test 4: Offer refund during merge
    function test_MergeRefundsOffers() public {
        uint256[4] memory ids = _createMergeableParcels();

        // Bob makes offer on ids[2]
        uint128 offerAmount = 50e18;
        vm.prank(bob);
        bytes memory offerData = abi.encode(
            ids[2],
            offerAmount,
            uint64(block.timestamp + 3600),
            block.timestamp + 1
        );

        uint256 offerFee = ipb.offerCreationFeeNative();
        ipb.exec{value: uint256(offerAmount) + offerFee}(6, offerData);

        // Check escrow before merge
        (uint256 offerEscrow,) = ipb.totalEscrowed();
        assertEq(offerEscrow, offerAmount, "Offer escrowed");

        uint256 bobCreditsBefore = ipb.credits(bob);

        // Execute merge
        vm.prank(playerOne);
        bytes memory mergeData = abi.encode(ids[0], ids[1], ids[2], ids[3]);
        ipb.exec(21, mergeData);

        // Verify offer cleared and refunded
        (address buyer,,) = ipb.offers(ids[2]);
        assertEq(buyer, address(0), "Offer cleared");

        (uint256 offerEscrowAfter,) = ipb.totalEscrowed();
        assertEq(offerEscrowAfter, 0, "Escrow cleared");

        assertEq(ipb.credits(bob) - bobCreditsBefore, offerAmount, "Bob refunded");
    }

    // Test 5: Rent proposal refund during merge
    function test_MergeRefundsRentProposals() public {
        uint256[4] memory ids = _createMergeableParcels();

        // Bob proposes rent on ids[3]
        uint128 dailyRate = 10e18;
        uint64 rentDays = 7;
        uint128 totalRent = dailyRate * rentDays;

        vm.prank(bob);
        bytes memory rentData = abi.encode(
            ids[3],
            dailyRate,
            rentDays,
            uint64(block.timestamp + 3600),
            block.timestamp + 1
        );
        ipb.exec{value: totalRent}(9, rentData);

        // Check escrow before merge
        (, uint256 rentEscrow) = ipb.totalEscrowed();
        assertEq(rentEscrow, totalRent, "Rent escrowed");

        uint256 bobCreditsBefore = ipb.credits(bob);

        // Execute merge
        vm.prank(playerOne);
        bytes memory mergeData = abi.encode(ids[0], ids[1], ids[2], ids[3]);
        ipb.exec(21, mergeData);

        // Verify rent proposal cleared
        (address proposer,,,,) = ipb.rentProposals(ids[3]);
        assertEq(proposer, address(0), "Rent proposal cleared");

        (, uint256 rentEscrowAfter) = ipb.totalEscrowed();
        assertEq(rentEscrowAfter, 0, "Rent escrow cleared");

        assertEq(ipb.credits(bob) - bobCreditsBefore, totalRent, "Bob refunded");
    }

    // Test 6: Expired listing auto-clear
    function test_MergeAutoClearsExpiredListings() public {
        uint256[4] memory ids = _createMergeableParcels();

        // List ids[0] with short duration
        vm.prank(playerOne);
        bytes memory listData = abi.encode(
            ids[0],
            uint120(100e18),
            uint64(1), // 1 second duration
            block.timestamp + 1
        );
        ipb.exec(3, listData);

        // Advance time past expiry
        vm.warp(block.timestamp + 2);

        // Track ListingCancelled event
        vm.expectEmit(true, true, false, false);
        emit ListingCancelled(ids[0], playerOne);

        // Execute merge - should auto-clear expired listing
        vm.prank(playerOne);
        bytes memory mergeData = abi.encode(ids[0], ids[1], ids[2], ids[3]);
        ipb.exec(21, mergeData);

        // Verify merge succeeded
        vm.expectRevert(IPB.NotMinted.selector);
        ipb.ownerOf(ids[0]);
    }

    // Test 7: Active listing blocks merge
    function test_ActiveListingBlocksMerge() public {
        uint256[4] memory ids = _createMergeableParcels();

        // List ids[1] with long duration (active)
        vm.prank(playerOne);
        bytes memory listData = abi.encode(
            ids[1],
            uint120(100e18),
            uint64(86400), // 1 day
            block.timestamp + 1
        );
        ipb.exec(3, listData);

        // Attempt merge - should fail with InvalidState
        vm.prank(playerOne);
        bytes memory mergeData = abi.encode(ids[0], ids[1], ids[2], ids[3]);
        vm.expectRevert(IPB.InvalidState.selector);
        ipb.exec(21, mergeData);
    }

    // Test 8: Supply math check
    function test_MergeReducesTotalSupply() public {
        uint256[4] memory ids = _createMergeableParcels();

        uint256 supplyBefore = ipb.totalSupply();

        // Execute merge
        vm.prank(playerOne);
        bytes memory mergeData = abi.encode(ids[0], ids[1], ids[2], ids[3]);
        ipb.exec(21, mergeData);

        uint256 supplyAfter = ipb.totalSupply();

        // 4 burned, 1 minted = net -3
        assertEq(supplyBefore - supplyAfter, 3, "Supply reduced by 3");
    }

    // Helper function
    function _createMergeableParcels() internal returns (uint256[4] memory) {
        // Subdivide genesis to create 4 parcels
        vm.prank(playerOne);
        ipb.exec(1, abi.encode(1));

        uint256 start = ipb.GENESIS_TOKEN_ID() + 1;
        return [start, start+1, start+2, start+3];
    }
}