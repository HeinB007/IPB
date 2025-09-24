// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "contracts/IPB_Heavy/IPBMax.sol";

/**
 * MediaUpdate.t.sol
 *
 * Comprehensive tests for the media update workflow:
 * - Request submission via exec(op=13) with exact fee and mandatory content hash
 * - Admin approval and rejection
 * - Cancellation by owner/tenant and explicit expiration by anyone
 * - Lock lifecycle on the parcel during pending requests
 * - Fee crediting to feeRecipient using pull-payment accounting
 * - onlyEOA enforcement for admin endpoints
 *
 * The tests are extensively commented to be educational and explain
 * why each assertion matters.
 */
contract MediaUpdateTest is Test {
    IPB ipb;

    // Test actors
    address admin = address(0xA11CE);
    address playerOne = address(0xBEEF);
    address feeRecipient = address(0xFEE);
    address alice = address(0xAAA1);
    address bob = address(0xBBB2);

    // Convenience constants
    uint256 constant GENESIS_ID = 1;
    uint8 constant OP_MEDIA_REQUEST = 13;

    function setUp() public {
        // Fund test EOAs with POL
        vm.deal(admin, 1000 ether);
        vm.deal(playerOne, 1000 ether);
        vm.deal(alice, 1000 ether);
        vm.deal(bob, 1000 ether);
        vm.deal(feeRecipient, 0);

        // Deploy contract; deployer is msg.sender in this context
        vm.prank(admin);
        ipb = new IPB(playerOne, feeRecipient);

        // Sanity: playerOne owns genesis parcel
        assertEq(ipb.ownerOf(GENESIS_ID), playerOne);

        // Set media update admin to alice (an EOA)
        vm.prank(admin);
        ipb.setMediaUpdateAdmin(alice);
    }

    // Utility: compute content hash as the contract expects
    function _hash(
        string memory image,
        string memory site,
        string memory name_,
        string memory desc_
    ) internal pure returns (bytes32) {
        return keccak256(abi.encode(image, site, name_, desc_));
    }

    // Utility: craft calldata for exec(op=13)
    function _encodeRequest(
        uint256 tokenId,
        string memory url_,
        string memory media_,
        string memory name_,
        string memory desc_,
        bytes32 hash_
    ) internal pure returns (bytes memory) {
        return abi.encode(tokenId, url_, media_, name_, desc_, hash_);
    }

    // Utility: generate a string of a given length for boundary tests
    function _genString(uint256 len) internal pure returns (string memory) {
        bytes memory b = new bytes(len);
        for (uint256 i = 0; i < len; i++) {
            b[i] = bytes1(uint8(97 + (i % 26))); // cycle a..z
        }
        return string(b);
    }

    function test_RequestMediaUpdate_OwnerHappyPath_FeeAndEventsAndLock() public {
        // Prepare payload
        string memory url_ = "https://site";
        string memory media_ = "https://image";
        string memory name_ = "Name";
        string memory desc_ = "Description";
        bytes32 ch = _hash(media_, url_, name_, desc_);

        // Confirm default fee is 0.5 POL
        uint256 fee = ipb.mediaUpdateFeeNative();
        assertEq(fee, 0.5 ether);

        // PlayerOne owns parcel; call exec(op=13) with exact fee
        vm.startPrank(playerOne, playerOne);
        vm.expectEmit();
        emit IPB.MediaUpdateRequested(GENESIS_ID, playerOne, media_, url_, fee);
        ipb.exec{value: fee}(OP_MEDIA_REQUEST, _encodeRequest(GENESIS_ID, url_, media_, name_, desc_, ch));
        vm.stopPrank();

        // Check lock is set
        (address holder,, uint8 op) = ipb.assetLocks(GENESIS_ID);
        assertEq(holder, playerOne);
        assertEq(op, OP_MEDIA_REQUEST);

        // Fee should credit feeRecipient
        assertEq(ipb.credits(feeRecipient), fee);
    }

    function test_RequestMediaUpdate_IncorrectFeeReverts() public {
        // Prepare payload
        bytes32 ch = _hash("i","s","n","d");
        uint256 fee = ipb.mediaUpdateFeeNative();

        vm.prank(playerOne, playerOne);
        vm.expectRevert(abi.encodeWithSelector(IPB.IncorrectMediaUpdateFee.selector, fee, fee - 1));
        ipb.exec{value: fee - 1}(OP_MEDIA_REQUEST, _encodeRequest(GENESIS_ID, "s","i","n","d", ch));
    }

    function test_RequestMediaUpdate_ZeroHashReverts() public {
        vm.startPrank(playerOne, playerOne);
        uint256 fee = ipb.mediaUpdateFeeNative();
        vm.expectRevert(IPB.MediaUpdateZeroHash.selector);
        ipb.exec{value: fee}(OP_MEDIA_REQUEST, _encodeRequest(GENESIS_ID, "s","i","n","d", bytes32(0)));
        vm.stopPrank();
    }

    function test_RequestMediaUpdate_LengthChecks() public {
        string memory url256 = _genString(256);
        string memory url257 = _genString(257);
        string memory media256 = _genString(256);
        string memory name128 = _genString(128);
        string memory name129 = _genString(129);
        string memory desc512 = _genString(512);
        string memory desc513 = _genString(513);

        // ok boundary
        bytes32 chOk = _hash(media256, url256, name128, desc512);
        vm.startPrank(playerOne, playerOne);
        ipb.exec{value: ipb.mediaUpdateFeeNative()}(OP_MEDIA_REQUEST, _encodeRequest(GENESIS_ID, url256, media256, name128, desc512, chOk));
        // Expire and clear the pending request to isolate boundary tests
        vm.warp(block.timestamp + 5 minutes + 1);
        ipb.expireMediaUpdate(GENESIS_ID);

        // revert over bounds: url 257
        uint256 fee2 = ipb.mediaUpdateFeeNative();
        vm.expectRevert(IPB.InvalidParam.selector);
        ipb.exec{value: fee2}(OP_MEDIA_REQUEST, _encodeRequest(GENESIS_ID, url257, media256, name128, desc512, chOk));

        // revert over bounds: name 129
        uint256 fee3 = ipb.mediaUpdateFeeNative();
        vm.expectRevert(IPB.InvalidParam.selector);
        ipb.exec{value: fee3}(OP_MEDIA_REQUEST, _encodeRequest(GENESIS_ID, url256, media256, name129, desc512, chOk));

        // revert over bounds: desc 513
        uint256 fee4 = ipb.mediaUpdateFeeNative();
        vm.expectRevert(IPB.InvalidParam.selector);
        ipb.exec{value: fee4}(OP_MEDIA_REQUEST, _encodeRequest(GENESIS_ID, url256, media256, name128, desc513, chOk));
        vm.stopPrank();
    }

    function test_RequestMediaUpdate_AlreadyPendingRevertsUntilExpired() public {
        bytes32 ch = _hash("i","s","n","d");
        uint256 fee = ipb.mediaUpdateFeeNative();
        vm.startPrank(playerOne, playerOne);
        ipb.exec{value: fee}(OP_MEDIA_REQUEST, _encodeRequest(GENESIS_ID, "s","i","n","d", ch));

        // Second request before expiry reverts because a request is already pending
        vm.expectRevert(IPB.MediaUpdateAlreadyPending.selector);
        ipb.exec{value: fee}(OP_MEDIA_REQUEST, _encodeRequest(GENESIS_ID, "s","i","n","d", ch));

        // Warp past 5 minutes
        vm.warp(block.timestamp + 5 minutes + 1);

        // Explicitly expire the old one, then accept new
        vm.expectEmit();
        emit IPB.MediaUpdateRejected(GENESIS_ID, "Expired without approval");
        ipb.expireMediaUpdate(GENESIS_ID);
        ipb.exec{value: fee}(OP_MEDIA_REQUEST, _encodeRequest(GENESIS_ID, "s2","i2","n2","d2", _hash("i2","s2","n2","d2")));
        vm.stopPrank();
    }

    function test_ApproveMediaUpdate_AppliesFields_Emits_ClearsLock() public {
        // Submit request
        string memory url_ = "site://a";
        string memory media_ = "img://b";
        string memory name_ = "N";
        string memory desc_ = "D";
        bytes32 ch = _hash(media_, url_, name_, desc_);
        vm.startPrank(playerOne, playerOne);
        ipb.exec{value: ipb.mediaUpdateFeeNative()}(OP_MEDIA_REQUEST, _encodeRequest(GENESIS_ID, url_, media_, name_, desc_, ch));
        vm.stopPrank();

        // Approve as mediaUpdateAdmin (alice)
        vm.prank(alice, alice);
        vm.expectEmit();
        emit IPB.MediaUpdateApproved(GENESIS_ID, media_, url_);
        vm.expectEmit();
        emit IPB.ParcelMediaUpdated(GENESIS_ID, media_, url_);
        ipb.approveMediaUpdate(GENESIS_ID);

        // Verify storage applied
        (
            ,,,,,,
            ,,,,
            ,,, string memory urlRead, string memory mediaRead
        ) = ipb.getParcel(GENESIS_ID);
        assertEq(urlRead, url_);
        assertEq(mediaRead, media_);
        assertEq(ipb.getContentHash(GENESIS_ID), ch);

        // Lock cleared
        (address holder,,) = ipb.assetLocks(GENESIS_ID);
        assertEq(holder, address(0));

        // Request cleared
        (address requester,, , , , ,) = ipb.mediaRequests(GENESIS_ID);
        assertEq(requester, address(0));
    }

    function test_ApproveMediaUpdate_OnlyAdminAndEOA() public {
        // Submit request
        vm.startPrank(playerOne, playerOne);
        ipb.exec{value: ipb.mediaUpdateFeeNative()}(OP_MEDIA_REQUEST, _encodeRequest(GENESIS_ID, "s","i","n","d", _hash("i","s","n","d")));
        vm.stopPrank();

        // Non-admin cannot approve
        vm.prank(bob, bob);
        vm.expectRevert(abi.encodeWithSelector(IPB.MustHaveMediaUpdateAdminRole.selector, bob));
        ipb.approveMediaUpdate(GENESIS_ID);

        // Contract caller (not EOA) cannot approve
        OnlyContractCaller occ = new OnlyContractCaller();
        vm.expectRevert(IPB.EOAOnly.selector);
        occ.callApprove(address(ipb), GENESIS_ID);
    }

    function test_ApproveMediaUpdate_ExpiredReverts_ThenExpireWorks() public {
        // Submit, then warp to expire
        vm.startPrank(playerOne, playerOne);
        ipb.exec{value: ipb.mediaUpdateFeeNative()}(OP_MEDIA_REQUEST, _encodeRequest(GENESIS_ID, "s","i","n","d", _hash("i","s","n","d")));
        vm.stopPrank();
        vm.warp(block.timestamp + 5 minutes + 1);

        // Admin approval should revert with expired
        vm.prank(alice, alice);
        vm.expectRevert(IPB.MediaUpdateExpired.selector);
        ipb.approveMediaUpdate(GENESIS_ID);

        // Anyone can expire
        vm.prank(alice, alice);
        vm.expectEmit();
        emit IPB.MediaUpdateRejected(GENESIS_ID, "Expired without approval");
        ipb.expireMediaUpdate(GENESIS_ID);

        // Cleared
        (address requester,, , , , ,) = ipb.mediaRequests(GENESIS_ID);
        assertEq(requester, address(0));
        (address holder,,) = ipb.assetLocks(GENESIS_ID);
        assertEq(holder, address(0));
    }

    function test_RejectMediaUpdate_Emits_Clears() public {
        vm.startPrank(playerOne, playerOne);
        ipb.exec{value: ipb.mediaUpdateFeeNative()}(OP_MEDIA_REQUEST, _encodeRequest(GENESIS_ID, "s","i","n","d", _hash("i","s","n","d")));
        vm.stopPrank();

        vm.prank(alice, alice);
        vm.expectEmit();
        emit IPB.MediaUpdateRejected(GENESIS_ID, "Not good");
        ipb.rejectMediaUpdate(GENESIS_ID, "Not good");

        (address requester,, , , , ,) = ipb.mediaRequests(GENESIS_ID);
        assertEq(requester, address(0));
        (address holder,,) = ipb.assetLocks(GENESIS_ID);
        assertEq(holder, address(0));
    }

    function test_CancelMediaUpdateRequest_ByOwner() public {
        vm.startPrank(playerOne, playerOne);
        ipb.exec{value: ipb.mediaUpdateFeeNative()}(OP_MEDIA_REQUEST, _encodeRequest(GENESIS_ID, "s","i","n","d", _hash("i","s","n","d")));
        vm.stopPrank();

        vm.prank(playerOne, playerOne);
        vm.expectEmit();
        emit IPB.MediaUpdateRejected(GENESIS_ID, "Canceled by user");
        ipb.cancelMediaUpdateRequest(GENESIS_ID);

        (address requester,, , , , ,) = ipb.mediaRequests(GENESIS_ID);
        assertEq(requester, address(0));
        (address holder,,) = ipb.assetLocks(GENESIS_ID);
        assertEq(holder, address(0));
    }

    // ========== Tenant path tests ==========
    function _proposeRentAs(address proposer, uint256 tokenId, uint128 dailyRate, uint64 daysCount) internal {
        uint64 proposalExpiry = uint64(block.timestamp + 1 hours);
        uint256 deadline = block.timestamp + 1 hours;
        uint256 total = uint256(dailyRate) * uint256(daysCount);
        vm.startPrank(proposer, proposer);
        ipb.exec{value: total}(9, abi.encode(tokenId, dailyRate, daysCount, proposalExpiry, deadline));
        vm.stopPrank();
    }

    function _acceptRentAsOwner(uint256 tokenId) internal {
        uint256 deadline = block.timestamp + 1 hours;
        vm.prank(playerOne, playerOne);
        ipb.exec(11, abi.encode(tokenId, deadline));
    }

    function test_TenantCanRequestDuringRental_AndCancel() public {
        // Bob proposes rent for the genesis parcel owned by playerOne
        _proposeRentAs(bob, GENESIS_ID, 1 ether, 1);
        // Owner accepts; bob becomes tenant
        _acceptRentAsOwner(GENESIS_ID);

        // Tenant can submit media update request (owner cannot; see next test)
        string memory url_ = "site://tenant";
        string memory media_ = "img://tenant";
        string memory name_ = "TN";
        string memory desc_ = "Tenant update";
        bytes32 ch = _hash(media_, url_, name_, desc_);
        uint256 fee = ipb.mediaUpdateFeeNative();

        vm.startPrank(bob, bob);
        vm.expectEmit();
        emit IPB.MediaUpdateRequested(GENESIS_ID, bob, media_, url_, fee);
        ipb.exec{value: fee}(OP_MEDIA_REQUEST, _encodeRequest(GENESIS_ID, url_, media_, name_, desc_, ch));
        vm.stopPrank();

        // Tenant can cancel their own request
        vm.prank(bob, bob);
        vm.expectEmit();
        emit IPB.MediaUpdateRejected(GENESIS_ID, "Canceled by user");
        ipb.cancelMediaUpdateRequest(GENESIS_ID);

        (address requester,, , , , ,) = ipb.mediaRequests(GENESIS_ID);
        assertEq(requester, address(0));
    }

    function test_OwnerCannotRequestDuringActiveRental() public {
        // Bob proposes and becomes tenant
        _proposeRentAs(bob, GENESIS_ID, 1 ether, 1);
        _acceptRentAsOwner(GENESIS_ID);

        // Owner tries to submit media update during active rental → Unauthorized
        bytes32 ch = _hash("i","s","n","d");
        uint256 fee = ipb.mediaUpdateFeeNative();
        vm.prank(playerOne, playerOne);
        vm.expectRevert(IPB.Unauthorized.selector);
        ipb.exec{value: fee}(OP_MEDIA_REQUEST, _encodeRequest(GENESIS_ID, "s","i","n","d", ch));
    }

    function test_TenantRequest_Approved_DoesNotAffectRentalState() public {
        // Set up rental
        _proposeRentAs(bob, GENESIS_ID, 1 ether, 2); // 2 days
        _acceptRentAsOwner(GENESIS_ID);

        // Snapshot rental state
        (, , , , , uint8 stateBefore, address tenantBefore, uint64 expiryBefore, , , , , , ,) = ipb.getParcel(GENESIS_ID);
        assertEq(stateBefore, uint8(IPB.State.ACTIVE_RENTED));
        assertEq(tenantBefore, bob);
        assertGt(expiryBefore, uint64(block.timestamp));

        // Tenant submits request
        string memory url_ = "site://t-approve";
        string memory media_ = "img://t-approve";
        string memory name_ = "N";
        string memory desc_ = "D";
        bytes32 ch = _hash(media_, url_, name_, desc_);
        uint256 fee = ipb.mediaUpdateFeeNative();
        vm.prank(bob, bob);
        ipb.exec{value: fee}(OP_MEDIA_REQUEST, _encodeRequest(GENESIS_ID, url_, media_, name_, desc_, ch));

        // Admin approves during rental
        vm.prank(alice, alice);
        ipb.approveMediaUpdate(GENESIS_ID);

        // Rental state should remain unchanged
        (, , , , , uint8 stateAfter, address tenantAfter, uint64 expiryAfter, , , , , , string memory urlRead, string memory mediaRead) = ipb.getParcel(GENESIS_ID);
        assertEq(stateAfter, uint8(IPB.State.ACTIVE_RENTED));
        assertEq(tenantAfter, bob);
        assertEq(expiryAfter, expiryBefore);
        assertEq(urlRead, url_);
        assertEq(mediaRead, media_);
        assertEq(ipb.getContentHash(GENESIS_ID), ch);
    }

    function test_EndRentalThenOwnerRequest_PostExpiry() public {
        // Rent for 1 day
        _proposeRentAs(bob, GENESIS_ID, 1 ether, 1);
        _acceptRentAsOwner(GENESIS_ID);
        // Warp past rental expiry and end rental (anyone can)
        (, , , , , , , uint64 expiry, , , , , , ,) = ipb.getParcel(GENESIS_ID);
        vm.warp(uint256(expiry) + 1);
        vm.prank(alice, alice);
        ipb.exec(12, abi.encode(GENESIS_ID));

        // Owner can now request
        string memory url_ = "site://owner-after";
        string memory media_ = "img://owner-after";
        string memory name_ = "N2";
        string memory desc_ = "D2";
        bytes32 ch = _hash(media_, url_, name_, desc_);
        uint256 fee = ipb.mediaUpdateFeeNative();
        vm.prank(playerOne, playerOne);
        vm.expectEmit();
        emit IPB.MediaUpdateRequested(GENESIS_ID, playerOne, media_, url_, fee);
        ipb.exec{value: fee}(OP_MEDIA_REQUEST, _encodeRequest(GENESIS_ID, url_, media_, name_, desc_, ch));
    }

    function test_FeeAccounting_MultipleRequestsIncreaseCredits() public {
        uint256 startCredits = ipb.credits(feeRecipient);
        uint256 fee = ipb.mediaUpdateFeeNative();

        // First request by owner then cancel
        vm.startPrank(playerOne, playerOne);
        ipb.exec{value: fee}(OP_MEDIA_REQUEST, _encodeRequest(GENESIS_ID, "u1","m1","n1","d1", _hash("m1","u1","n1","d1")));
        ipb.cancelMediaUpdateRequest(GENESIS_ID);
        vm.stopPrank();

        // Second request by owner then expire
        vm.startPrank(playerOne, playerOne);
        ipb.exec{value: fee}(OP_MEDIA_REQUEST, _encodeRequest(GENESIS_ID, "u2","m2","n2","d2", _hash("m2","u2","n2","d2")));
        vm.stopPrank();
        vm.warp(block.timestamp + 5 minutes + 1);
        vm.prank(alice, alice);
        ipb.expireMediaUpdate(GENESIS_ID);

        // Credits to feeRecipient increased by 2*fee
        assertEq(ipb.credits(feeRecipient), startCredits + (2 * fee));
    }
}

// Helper to verify onlyEOA on admin functions (contract calls should revert EOAOnly)
interface IApproveOnly {
    function approveMediaUpdate(uint256 tokenId) external;
}

contract OnlyContractCaller {
    function callApprove(address ipb, uint256 tokenId) external {
        IApproveOnly(ipb).approveMediaUpdate(tokenId);
    }
}
