// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";

import "../../contracts/IPB_Heavy/IPBMaxV1.sol";
import "../../contracts/IPB_Heavy/IPBMaxV2.sol";
import "../../contracts/IPB_Heavy/IPBMaxTransparentUpgradeableProxy.sol";
import "../../contracts/IPB_Heavy/IPBMaxProxyAdmin.sol";
import "../../contracts/IPB_Heavy/IPBTimelockController.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

interface IIPBCommon {
    function admin() external view returns (address);
    function feeRecipient() external view returns (address);
    function saleFeeBps() external view returns (uint16);
    function rentFeeBps() external view returns (uint16);
    function mediaUpdateFeeNative() external view returns (uint256);
    function minFeeNative() external view returns (uint256);
    function listingFeeNative() external view returns (uint256);
    function rentalProposalFeeNative() external view returns (uint256);
    function offerCreationFeeNative() external view returns (uint256);
    function subdivideFeeNative() external view returns (uint256);
    function mergeFeeNative() external view returns (uint256);
    function paused() external view returns (bool);
    function maxListDuration() external view returns (uint64);
    function maxRentDays() external view returns (uint64);
    function totalOffersEscrowed() external view returns (uint256);
    function totalRentEscrowed() external view returns (uint256);
    function credits(address account) external view returns (uint256);
    function ownerOf(uint256 tokenId) external view returns (address);
    function version() external pure returns (string memory);
    function nextTokenId() external view returns (uint256);
    function totalBurned() external view returns (uint256);
    function currentProposalIdByParcel(uint256 tokenId) external view returns (uint256);
    function exec(uint8 op, bytes calldata data) external payable returns (bytes memory);
    function setFees(
        uint16 _saleFeeBps,
        uint16 _rentFeeBps,
        uint256 _subdivideFeeNative,
        uint256 _mergeFeeNative,
        uint256 _offerCreationFeeNative,
        uint256 _mediaUpdateFeeNative,
        uint256 _minFeeNative,
        uint256 _listingFeeNative,
        uint256 _rentalProposalFeeNative
    ) external;
    function setPaused(bool shouldPause) external;
    function setFeeRecipient(address newRecipient) external;
    function getParcel(uint256 tokenId)
        external
        view
        returns (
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
        );
}

interface IIPBV2Extras {
    function initializeV2(uint256 flag, address collector) external;
    function v2FeatureFlag() external view returns (uint256);
    function v2Collector() external view returns (address);
}

interface IIPBInitializer {
    function initialize(address initialAdmin, address playerOne, address feeRecipient) external;
}

contract UpgradeSafetyTest is Test {
    uint256 private constant GENESIS_TOKEN_ID = 1;
    bytes32 private constant ADMIN_SLOT = bytes32(uint256(keccak256("eip1967.proxy.admin")) - 1);
    bytes32 private constant IMPLEMENTATION_SLOT =
        bytes32(uint256(keccak256("eip1967.proxy.implementation")) - 1);

    uint16 private constant SALE_FEE = 321;
    uint16 private constant RENT_FEE = 654;
    uint256 private constant SUBDIVIDE_FEE = 0.25 ether;
    uint256 private constant MERGE_FEE = 0.125 ether;
    uint256 private constant OFFER_FEE = 0.05 ether;
    uint256 private constant MEDIA_FEE = 0.01 ether;
    uint256 private constant MIN_FEE = 0.02 ether;
    uint256 private constant LISTING_FEE = 0.03 ether;
    uint256 private constant RENTAL_PROPOSAL_FEE = 0.04 ether;
    uint256 private constant V2_FLAG = 777;
    address private constant V2_COLLECTOR = address(0xC011Ec7);
    address private constant BIDDER = address(0xB0B);

    IPBMaxTransparentUpgradeableProxy private proxy;
    IPBMaxProxyAdmin private proxyAdmin;
    address private businessAdmin;
    address private playerOne;
    address private feeRecipient;
    address private latestImplementation;

    struct CoreState {
        address owner;
        uint8 parcelState;
        address tenant;
        uint120 listPrice;
        uint64 listExpiry;
        uint256 offersEscrowed;
        uint256 rentEscrowed;
        uint256 feeCredits;
        uint256 nextTokenId;
        uint256 totalBurned;
        uint256 bidderCredits;
    }

    function setUp() public {
        vm.warp(1_700_000_000);

        businessAdmin = address(0xA11CE);
        playerOne = address(0xBEEF);
        feeRecipient = address(0xFEE1);

        vm.label(businessAdmin, "businessAdmin");
        vm.label(playerOne, "playerOne");
        vm.label(feeRecipient, "feeRecipient");

        vm.deal(playerOne, 100 ether);
        vm.deal(businessAdmin, 10 ether);

        IPB implementationV1 = new IPB();
        bytes memory initData =
            abi.encodeCall(IPB.initialize, (businessAdmin, playerOne, feeRecipient));
        proxy = new IPBMaxTransparentUpgradeableProxy(
            address(implementationV1),
            address(this),
            initData
        );
        proxyAdmin = IPBMaxProxyAdmin(proxy.proxyAdmin());
        vm.label(address(proxy), "IPBProxy");
        vm.label(address(proxyAdmin), "IPBProxyAdmin");
    }

    function _ipb() internal view returns (IIPBCommon) {
        return IIPBCommon(address(proxy));
    }

    function _deployV2() internal returns (IPBMaxV2) {
        IPBMaxV2 implementation = new IPBMaxV2();
        latestImplementation = address(implementation);
        return implementation;
    }

    function _upgradeToV2() internal returns (IIPBV2Extras) {
        IPBMaxV2 implementation = _deployV2();
        proxyAdmin.upgradeAndCall(
            IIPBMaxTransparentUpgradeableProxy(payable(address(proxy))),
            address(implementation),
            ""
        );
        return IIPBV2Extras(address(proxy));
    }

    function _upgradeAndInitV2(uint256 flag, address collector) internal returns (IIPBV2Extras) {
        IIPBV2Extras extras = _upgradeToV2();
        vm.prank(businessAdmin, businessAdmin);
        extras.initializeV2(flag, collector);
        return extras;
    }

    function _applyFeeSchedule() internal {
        vm.prank(businessAdmin, businessAdmin);
        _ipb().setFees(
            SALE_FEE,
            RENT_FEE,
            SUBDIVIDE_FEE,
            MERGE_FEE,
            OFFER_FEE,
            MEDIA_FEE,
            MIN_FEE,
            LISTING_FEE,
            RENTAL_PROPOSAL_FEE
        );
    }

    function _captureCoreState(IIPBCommon ipb, address bidder) internal view returns (CoreState memory state) {
        (
            address owner_,
            ,
            ,
            ,
            ,
            uint8 parcelState,
            address tenant,
            ,
            ,
            uint120 listPrice,
            uint64 listExpiry,
            string memory name_,
            string memory description_,
            string memory url_,
            string memory mediaUrl_
        ) = ipb.getParcel(GENESIS_TOKEN_ID);
        // Silence unused warnings for string fields
        name_;
        description_;
        url_;
        mediaUrl_;

        state.owner = owner_;
        state.parcelState = parcelState;
        state.tenant = tenant;
        state.listPrice = listPrice;
        state.listExpiry = listExpiry;
        state.offersEscrowed = ipb.totalOffersEscrowed();
        state.rentEscrowed = ipb.totalRentEscrowed();
        state.feeCredits = ipb.credits(feeRecipient);
        state.nextTokenId = ipb.nextTokenId();
        state.totalBurned = ipb.totalBurned();
        state.bidderCredits = ipb.credits(bidder);
    }

    function _exerciseCoreFlows(IIPBCommon ipb, address bidder) internal {
        vm.deal(bidder, 20 ether);

        uint256 listingFee = ipb.listingFeeNative();
        vm.prank(playerOne, playerOne);
        ipb.exec{value: listingFee}(
            3,
            abi.encode(
                GENESIS_TOKEN_ID,
                uint120(1.5 ether),
                uint64(1 days),
                block.timestamp + 2 hours
            )
        );

        vm.prank(playerOne, playerOne);
        ipb.exec(4, abi.encode(GENESIS_TOKEN_ID));

        uint120 offerAmount = 1 ether;
        uint256 offerFee = ipb.offerCreationFeeNative();
        vm.prank(bidder, bidder);
        ipb.exec{value: uint256(offerAmount) + offerFee}(
            6,
            abi.encode(
                GENESIS_TOKEN_ID,
                offerAmount,
                uint64(block.timestamp + 1 days),
                block.timestamp + 2 hours
            )
        );

        vm.prank(playerOne, playerOne);
        ipb.exec(7, abi.encode(GENESIS_TOKEN_ID));

        uint128 rentRate = 0.2 ether;
        uint64 rentDays = 3;
        uint64 rentExpiry = uint64(block.timestamp + 3 hours);
        uint256 rentFee = ipb.rentalProposalFeeNative();
        vm.prank(bidder, bidder);
        ipb.exec{value: uint256(rentRate) * rentDays + rentFee}(
            9,
            abi.encode(
                GENESIS_TOKEN_ID,
                rentRate,
                rentDays,
                rentExpiry,
                block.timestamp + 2 hours
            )
        );

        vm.prank(playerOne, playerOne);
        ipb.exec(10, abi.encode(GENESIS_TOKEN_ID));

        vm.prank(bidder, bidder);
        ipb.exec(15, abi.encode(uint256(0)));
    }

    function testStorageLayoutPreservedOnUpgrade() public {
        IIPBCommon ipb = _ipb();
        address bidder = BIDDER;
        vm.deal(bidder, 5 ether);

        _applyFeeSchedule();

        uint120 offerAmountPre = 0.75 ether;
        uint256 offerFeePre = ipb.offerCreationFeeNative();
        vm.prank(bidder, bidder);
        ipb.exec{value: uint256(offerAmountPre) + offerFeePre}(
            6,
            abi.encode(
                GENESIS_TOKEN_ID,
                offerAmountPre,
                uint64(block.timestamp + 2 days),
                block.timestamp + 1 days
            )
        );
        vm.prank(playerOne, playerOne);
        ipb.exec(7, abi.encode(GENESIS_TOKEN_ID));

        vm.prank(businessAdmin, businessAdmin);
        ipb.setPaused(true);

        uint16 saleFeeBefore = ipb.saleFeeBps();
        uint16 rentFeeBefore = ipb.rentFeeBps();
        uint256 subdivideFeeBefore = SUBDIVIDE_FEE;
        uint256 mergeFeeBefore = MERGE_FEE;
        uint256 offerFeeBefore = ipb.offerCreationFeeNative();
        uint256 mediaFeeBefore = ipb.mediaUpdateFeeNative();
        uint256 minFeeBefore = ipb.minFeeNative();
        uint256 listingFeeBefore = ipb.listingFeeNative();
        uint256 rentalFeeBefore = ipb.rentalProposalFeeNative();
        bool pausedBefore = ipb.paused();
        uint64 maxListBefore = ipb.maxListDuration();
        uint64 maxRentBefore = ipb.maxRentDays();
        address feeRecipientBefore = ipb.feeRecipient();
        address adminBefore = ipb.admin();
        bytes32 adminSlotBefore = vm.load(address(proxy), ADMIN_SLOT);
        uint256 bidderCreditsBefore = ipb.credits(bidder);
        uint256 proposalIdBefore = ipb.currentProposalIdByParcel(GENESIS_TOKEN_ID);
        CoreState memory preState = _captureCoreState(ipb, bidder);

        IIPBV2Extras v2 = _upgradeAndInitV2(V2_FLAG, V2_COLLECTOR);

        assertEq(ipb.saleFeeBps(), saleFeeBefore, "sale fee mismatch");
        assertEq(ipb.rentFeeBps(), rentFeeBefore, "rent fee mismatch");
        assertEq(ipb.offerCreationFeeNative(), offerFeeBefore, "offer fee mismatch");
        assertEq(ipb.mediaUpdateFeeNative(), mediaFeeBefore, "media fee mismatch");
        assertEq(ipb.subdivideFeeNative(), subdivideFeeBefore, "subdivide fee mismatch");
        assertEq(ipb.mergeFeeNative(), mergeFeeBefore, "merge fee mismatch");
        assertEq(ipb.minFeeNative(), minFeeBefore, "min fee mismatch");
        assertEq(ipb.listingFeeNative(), listingFeeBefore, "listing fee mismatch");
        assertEq(ipb.rentalProposalFeeNative(), rentalFeeBefore, "rental proposal fee mismatch");
        assertEq(ipb.paused(), pausedBefore, "pause state drifted");
        assertEq(ipb.maxListDuration(), maxListBefore, "max list duration changed");
        assertEq(ipb.maxRentDays(), maxRentBefore, "max rent days changed");
        assertEq(ipb.feeRecipient(), feeRecipientBefore, "fee recipient drifted");
        assertEq(ipb.admin(), adminBefore, "admin drifted");
        assertEq(ipb.currentProposalIdByParcel(GENESIS_TOKEN_ID), proposalIdBefore, "proposal id changed");

        assertEq(vm.load(address(proxy), ADMIN_SLOT), adminSlotBefore, "admin slot mutated");
        address storedImplementation =
            address(uint160(uint256(vm.load(address(proxy), IMPLEMENTATION_SLOT))));
        assertEq(storedImplementation, latestImplementation, "implementation slot incorrect");

        assertEq(ipb.credits(bidder), bidderCreditsBefore, "bidder credits drifted");

        CoreState memory postState = _captureCoreState(ipb, bidder);
        assertEq(postState.owner, preState.owner, "parcel owner drifted");
        assertEq(postState.parcelState, preState.parcelState, "parcel state drifted");
        assertEq(postState.tenant, preState.tenant, "tenant drifted");
        assertEq(postState.listPrice, preState.listPrice, "list price drifted");
        assertEq(postState.listExpiry, preState.listExpiry, "list expiry drifted");
        assertEq(postState.offersEscrowed, preState.offersEscrowed, "offersEscrowed drifted");
        assertEq(postState.rentEscrowed, preState.rentEscrowed, "rentEscrowed drifted");
        assertEq(postState.feeCredits, preState.feeCredits, "fee credits drifted");
        assertEq(postState.nextTokenId, preState.nextTokenId, "nextTokenId drifted");
        assertEq(postState.totalBurned, preState.totalBurned, "totalBurned drifted");
        assertEq(postState.bidderCredits, preState.bidderCredits, "bidder credits snapshot drifted");

        assertEq(ipb.version(), "IPB_v2", "version not upgraded");
        assertEq(v2.v2FeatureFlag(), V2_FLAG, "v2 flag not set");
        assertEq(v2.v2Collector(), V2_COLLECTOR, "v2 collector not set");
    }

    function testProxyAdminCannotCallImplementationDirectly() public {
        IIPBCommon ipb = _ipb();
        vm.expectRevert(IPBMaxTransparentUpgradeableProxy.ProxyDeniedAdminAccess.selector);
        vm.prank(address(proxyAdmin));
        ipb.version();

        _upgradeAndInitV2(V2_FLAG, V2_COLLECTOR);

        vm.expectRevert(IPBMaxTransparentUpgradeableProxy.ProxyDeniedAdminAccess.selector);
        vm.prank(address(proxyAdmin));
        ipb.version();
    }

    function testAdminSlotStableThroughOperations() public {
        IIPBCommon ipb = _ipb();
        bytes32 adminSlotBefore = vm.load(address(proxy), ADMIN_SLOT);
        uint256 listingFee = ipb.listingFeeNative();

        vm.deal(playerOne, 10 ether);
        bytes memory listParams = abi.encode(
            GENESIS_TOKEN_ID,
            uint120(2 ether),
            uint64(1 days),
            block.timestamp + 1 hours
        );

        vm.prank(playerOne, playerOne);
        ipb.exec{value: listingFee}(3, listParams);

        vm.prank(playerOne, playerOne);
        ipb.exec(4, abi.encode(GENESIS_TOKEN_ID));

        assertEq(vm.load(address(proxy), ADMIN_SLOT), adminSlotBefore, "admin slot changed pre-upgrade");

        _upgradeAndInitV2(V2_FLAG, V2_COLLECTOR);

        assertEq(vm.load(address(proxy), ADMIN_SLOT), adminSlotBefore, "admin slot changed on upgrade");

        vm.prank(playerOne, playerOne);
        ipb.exec{value: listingFee}(
            3,
            abi.encode(
                GENESIS_TOKEN_ID,
                uint120(3 ether),
                uint64(2 days),
                block.timestamp + 2 hours
            )
        );

        assertEq(vm.load(address(proxy), ADMIN_SLOT), adminSlotBefore, "admin slot changed post-upgrade");
    }

    function testListingFeeRequirementPersists() public {
        IIPBCommon ipb = _ipb();
        _applyFeeSchedule();
        uint256 listingFee = ipb.listingFeeNative();

        _upgradeAndInitV2(V2_FLAG, V2_COLLECTOR);

        vm.deal(playerOne, 10 ether);
        bytes memory params = abi.encode(
            GENESIS_TOKEN_ID,
            uint120(2 ether),
            uint64(1 days),
            block.timestamp + 1 hours
        );

        vm.expectRevert(IPB.InvalidValue.selector);
        vm.prank(playerOne, playerOne);
        ipb.exec{value: 0}(3, params);

        uint256 creditsBefore = ipb.credits(ipb.feeRecipient());

        vm.prank(playerOne, playerOne);
        ipb.exec{value: listingFee}(3, params);

        assertEq(
            ipb.credits(ipb.feeRecipient()),
            creditsBefore + listingFee,
            "listing fee not credited"
        );

        vm.prank(playerOne, playerOne);
        ipb.exec(4, abi.encode(GENESIS_TOKEN_ID));
    }

    function testRentalProposalFeeEnforced() public {
        IIPBCommon ipb = _ipb();
        _applyFeeSchedule();
        uint256 rentalFee = ipb.rentalProposalFeeNative();

        _upgradeAndInitV2(V2_FLAG, V2_COLLECTOR);

        address renter = address(0xC0FFEE);
        vm.deal(renter, 20 ether);

        uint128 dailyRate = 1 ether;
        uint64 daysCount = 5;
        uint64 expiry = uint64(block.timestamp + 3 hours);
        uint256 deadline = block.timestamp + 2 hours;
        bytes memory params = abi.encode(GENESIS_TOKEN_ID, dailyRate, daysCount, expiry, deadline);

        vm.expectRevert(IPB.InvalidValue.selector);
        vm.prank(renter, renter);
        ipb.exec{value: uint256(dailyRate) * daysCount}(9, params);

        uint256 creditsBefore = ipb.credits(ipb.feeRecipient());
        uint256 rentEscrowBefore = ipb.totalRentEscrowed();

        vm.prank(renter, renter);
        ipb.exec{value: uint256(dailyRate) * daysCount + rentalFee}(9, params);

        assertEq(
            ipb.credits(ipb.feeRecipient()),
            creditsBefore + rentalFee,
            "rental proposal fee not credited"
        );
        assertEq(
            ipb.totalRentEscrowed(),
            rentEscrowBefore + uint256(dailyRate) * daysCount,
            "rent escrow mismatch"
        );
    }

    function testInitializeV2AccessControl() public {
        _applyFeeSchedule();
        IIPBV2Extras v2 = _upgradeToV2();
        IIPBCommon ipb = _ipb();

        vm.expectRevert(IPB.Unauthorized.selector);
        vm.prank(address(0x1234), address(0x1234));
        v2.initializeV2(111, address(0xBEEF));

        vm.expectRevert(IPB.ZeroAddress.selector);
        vm.prank(businessAdmin, businessAdmin);
        v2.initializeV2(V2_FLAG, address(0));

        vm.prank(businessAdmin, businessAdmin);
        v2.initializeV2(V2_FLAG, V2_COLLECTOR);
        assertEq(ipb.admin(), businessAdmin, "admin mutated after initializeV2");
        assertEq(IPBMaxV2(payable(address(proxy))).initializedVersion(), 2, "init version mismatch");

        uint8 versionBefore = IPBMaxV2(payable(address(proxy))).initializedVersion();
        assertEq(versionBefore, 2, "pre-check init version drifted");
        vm.prank(businessAdmin, businessAdmin);
        (bool ok, bytes memory err) = payable(address(proxy)).call(
            abi.encodeWithSelector(IPBMaxV2.initializeV2.selector, uint256(888), address(0xDEAD))
        );
        assertFalse(ok, "reinitializer unexpectedly succeeded");
        assertEq(bytes4(err), IPB.InitVersionTooLow.selector, "expected init version guard");
    }

    function testInitializerReplayProtection() public {
        IIPBInitializer initializer = IIPBInitializer(address(proxy));
        vm.expectRevert(IPB.AlreadyInitialized.selector);
        vm.prank(businessAdmin, businessAdmin);
        initializer.initialize(businessAdmin, playerOne, feeRecipient);
    }

    function testLegacyWorkflowsRemainIntactAfterUpgrade() public {
        IIPBCommon ipb = _ipb();
        _applyFeeSchedule();

        _exerciseCoreFlows(ipb, BIDDER);
        CoreState memory beforeUpgrade = _captureCoreState(ipb, BIDDER);
        uint256 baseFeeCredits = beforeUpgrade.feeCredits;
        uint256 expectedIncrement = ipb.listingFeeNative() + ipb.offerCreationFeeNative() + ipb.rentalProposalFeeNative();

        _upgradeAndInitV2(V2_FLAG, V2_COLLECTOR);

        _exerciseCoreFlows(ipb, BIDDER);
        CoreState memory afterUpgrade = _captureCoreState(ipb, BIDDER);

        assertEq(afterUpgrade.owner, beforeUpgrade.owner, "owner changed after upgrade flows");
        assertEq(afterUpgrade.parcelState, beforeUpgrade.parcelState, "parcel state changed");
        assertEq(afterUpgrade.tenant, address(0), "tenant should be cleared");
        assertEq(afterUpgrade.listPrice, 0, "list price should be zero");
        assertEq(afterUpgrade.listExpiry, 0, "list expiry should be zero");
        assertEq(afterUpgrade.offersEscrowed, 0, "offers escrowed should zero out");
        assertEq(afterUpgrade.rentEscrowed, 0, "rent escrowed should zero out");
        assertEq(afterUpgrade.bidderCredits, 0, "bidder credits should be withdrawn");
        assertEq(ipb.credits(feeRecipient), baseFeeCredits + expectedIncrement, "feeRecipient credits mismatch");
    }

    function testForcedFundsCreditFeeRecipientAcrossUpgrade() public {
        IIPBCommon ipb = _ipb();
        address funder = address(0xF00D);
        vm.deal(funder, 2 ether);

        uint256 creditsBefore = ipb.credits(feeRecipient);
        vm.prank(funder);
        (bool ok,) = payable(address(proxy)).call{value: 0.5 ether}("");
        assertTrue(ok, "pre-upgrade force send failed");
        assertEq(ipb.credits(feeRecipient), creditsBefore + 0.5 ether, "pre-upgrade forced funds credit mismatch");

        _upgradeAndInitV2(V2_FLAG, V2_COLLECTOR);

        vm.deal(funder, 2 ether);
        vm.prank(funder);
        (ok,) = payable(address(proxy)).call{value: 0.25 ether}("");
        assertTrue(ok, "post-upgrade force send failed");
        assertEq(
            ipb.credits(feeRecipient),
            creditsBefore + 0.75 ether,
            "post-upgrade forced funds credit mismatch"
        );
    }

    function testTimelockGovernanceControlsUpgrade() public {
        address governor = address(0xA0B0);
        address executor = address(0xE0E0);
        address[] memory proposers = new address[](1);
        proposers[0] = governor;
        address[] memory executors = new address[](1);
        executors[0] = executor;
        uint256 delay = 2 days;

        TimelockController timelock = new TimelockController(delay, proposers, executors, address(this));

        proxyAdmin.transferOwnership(address(timelock));

        IPBMaxV2 implementation = _deployV2();
        bytes memory initCalldata = "";
        bytes memory upgradePayload = abi.encodeWithSelector(
            IPBMaxProxyAdmin.upgradeAndCall.selector,
            IIPBMaxTransparentUpgradeableProxy(payable(address(proxy))),
            address(implementation),
            initCalldata
        );
        bytes32 salt = keccak256("UPGRADE");
        bytes32 predecessor = bytes32(0);
        bytes32 operationId = timelock.hashOperation(address(proxyAdmin), 0, upgradePayload, predecessor, salt);

        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, governor));
        vm.prank(governor);
        proxyAdmin.upgradeAndCall(
            IIPBMaxTransparentUpgradeableProxy(payable(address(proxy))),
            address(implementation),
            initCalldata
        );

        vm.expectRevert();
        vm.prank(executor);
        timelock.execute(address(proxyAdmin), 0, upgradePayload, predecessor, salt);

        vm.prank(governor);
        timelock.schedule(address(proxyAdmin), 0, upgradePayload, predecessor, salt, delay);

        vm.expectRevert();
        vm.prank(executor);
        timelock.execute(address(proxyAdmin), 0, upgradePayload, predecessor, salt);

        vm.warp(block.timestamp + delay + 1);
        vm.prank(executor);
        timelock.execute(address(proxyAdmin), 0, upgradePayload, predecessor, salt);

        IIPBCommon ipb = _ipb();
        assertEq(ipb.version(), "IPB_v2", "governance upgrade failed");
        vm.expectRevert(IPB.Unauthorized.selector);
        vm.prank(executor);
        IIPBV2Extras(address(proxy)).initializeV2(V2_FLAG, V2_COLLECTOR);
        vm.prank(businessAdmin, businessAdmin);
        IIPBV2Extras(address(proxy)).initializeV2(V2_FLAG, V2_COLLECTOR);
        assertEq(IPBMaxV2(payable(address(proxy))).initializedVersion(), 2, "v2 initializer not executed by admin");
        assertTrue(timelock.isOperationDone(operationId), "operation not marked as done");
    }

    function testNonAdminCannotInvokeUpgradeSelector() public {
        address attacker = address(0xDEAD);
        vm.deal(attacker, 1 ether);
        bytes memory payload = abi.encodeWithSelector(
            IIPBMaxTransparentUpgradeableProxy.upgradeToAndCall.selector,
            address(0x1234),
            bytes("")
        );
        vm.prank(attacker, attacker);
        (bool ok,) = address(proxy).call(payload);
        assertFalse(ok, "non-admin should not be able to invoke upgrade");
    }
}
