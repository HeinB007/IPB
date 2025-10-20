// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";

import "../../contracts/IPB_Heavy/IPBMaxV1.sol";
import "../../contracts/IPB_Heavy/IPBMaxV2.sol";
import "../../contracts/IPB_Heavy/IPBMaxTransparentUpgradeableProxy.sol";
import "../../contracts/IPB_Heavy/IPBMaxProxyAdmin.sol";

interface IIPBMinimal {
    function admin() external view returns (address);
    function feeRecipient() external view returns (address);
    function subdivideFeeNative() external view returns (uint256);
    function mergeFeeNative() external view returns (uint256);
    function offerCreationFeeNative() external view returns (uint256);
    function rentalProposalFeeNative() external view returns (uint256);
    function nextTokenId() external view returns (uint256);
    function totalBurned() external view returns (uint256);
    function credits(address account) external view returns (uint256);
    function totalOffersEscrowed() external view returns (uint256);
    function totalRentEscrowed() external view returns (uint256);
    function currentProposalIdByParcel(uint256 tokenId) external view returns (uint256);
    function exec(uint8 op, bytes calldata data) external payable returns (bytes memory);
    function ownerOf(uint256 tokenId) external view returns (address);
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
}

interface IIPBV2Init {
    function initializeV2(uint256 flag, address collector) external;
    function v2FeatureFlag() external view returns (uint256);
    function v2Collector() external view returns (address);
    function initializedVersion() external view returns (uint8);
}

contract ComplexUpgradeTest is Test {
    uint256 private constant GENESIS_TOKEN_ID = 1;
    uint256 private constant V2_FLAG = 42;
    address private constant V2_COLLECTOR = address(0xC011Ec7);

    IPBMaxTransparentUpgradeableProxy private proxy;
    IPBMaxProxyAdmin private proxyAdmin;
    address private businessAdmin;
    address private playerOne;
    address private feeRecipient;
    address private latestImplementation;

    function setUp() public {
        vm.warp(1_700_000_000);

        businessAdmin = address(0xA11CE);
        playerOne = address(0xBEEF);
        feeRecipient = address(0xFEE1);

        vm.deal(playerOne, 1_000 ether);
        vm.deal(businessAdmin, 200 ether);

        IPB implementationV1 = new IPB();
        bytes memory initData = abi.encodeCall(IPB.initialize, (businessAdmin, playerOne, feeRecipient));
        proxy = new IPBMaxTransparentUpgradeableProxy(address(implementationV1), address(this), initData);
        proxyAdmin = IPBMaxProxyAdmin(proxy.proxyAdmin());
    }

    function _ipb() internal view returns (IIPBMinimal) {
        return IIPBMinimal(address(proxy));
    }

    function _deployV2() internal returns (IPBMaxV2) {
        IPBMaxV2 implementation = new IPBMaxV2();
        latestImplementation = address(implementation);
        return implementation;
    }

    function _upgradeToV2() internal returns (IIPBV2Init) {
        IPBMaxV2 implementation = _deployV2();
        proxyAdmin.upgradeAndCall(
            IIPBMaxTransparentUpgradeableProxy(payable(address(proxy))),
            address(implementation),
            ""
        );
        return IIPBV2Init(address(proxy));
    }

    function _upgradeAndInitV2() internal returns (IIPBV2Init) {
        IIPBV2Init v2 = _upgradeToV2();
        vm.prank(businessAdmin, businessAdmin);
        v2.initializeV2(V2_FLAG, V2_COLLECTOR);
        return v2;
    }

    function _applyFeeSchedule() internal {
        vm.prank(businessAdmin, businessAdmin);
        _ipb().setFees(
            200,
            200,
            0,
            0,
            0,
            0,
            0,
            0,
            0
        );
    }

    function _expectNotMinted(uint256 tokenId) internal {
        vm.expectRevert(IPB.NotMinted.selector);
        _ipb().ownerOf(tokenId);
    }

    function testComplexSubdivisionMergeUpgradePath() public {
        IIPBMinimal ipb = _ipb();
        _applyFeeSchedule();

        // First subdivision of genesis parcel.
        uint256 firstChildStart = ipb.nextTokenId();
        assertEq(firstChildStart, 2, "unexpected initial nextTokenId");

        vm.prank(playerOne, playerOne);
        ipb.exec(1, abi.encode(GENESIS_TOKEN_ID));

        uint256 afterFirstSubdivision = ipb.nextTokenId();
        assertEq(afterFirstSubdivision, firstChildStart + 4, "nextTokenId drift after first subdivision");

        uint256[4] memory firstGenChildren = [
            firstChildStart,
            firstChildStart + 1,
            firstChildStart + 2,
            firstChildStart + 3
        ];
        for (uint256 i = 0; i < 4; i++) {
            assertEq(ipb.ownerOf(firstGenChildren[i]), playerOne, "child ownership incorrect");
        }
        _expectNotMinted(GENESIS_TOKEN_ID);

        // Subdivide the first child to produce grandchildren.
        uint256 grandChildStart = ipb.nextTokenId();
        vm.prank(playerOne, playerOne);
        ipb.exec(1, abi.encode(firstGenChildren[0]));
        uint256 afterSecondSubdivision = ipb.nextTokenId();
        assertEq(afterSecondSubdivision, grandChildStart + 4, "nextTokenId drift after second subdivision");

        uint256[4] memory grandChildren = [
            grandChildStart,
            grandChildStart + 1,
            grandChildStart + 2,
            grandChildStart + 3
        ];
        for (uint256 i = 0; i < 4; i++) {
            assertEq(ipb.ownerOf(grandChildren[i]), playerOne, "grandchild ownership incorrect");
        }
        _expectNotMinted(firstGenChildren[0]);

        // Merge the grandchildren back into a parent.
        uint256 nextBeforeMerge = ipb.nextTokenId();
        vm.prank(playerOne, playerOne);
        ipb.exec(21, abi.encode(grandChildren[0], grandChildren[1], grandChildren[2], grandChildren[3]));
        uint256 nextAfterMerge = ipb.nextTokenId();
        assertEq(nextAfterMerge, nextBeforeMerge + 1, "nextTokenId not incremented by merge");

        uint256 mergedId = nextAfterMerge - 1;
        assertEq(ipb.ownerOf(mergedId), playerOne, "merged parcel ownership incorrect");
        for (uint256 i = 0; i < 4; i++) {
            _expectNotMinted(grandChildren[i]);
        }

        // Capture state before upgrade.
        uint256 offersBefore = ipb.totalOffersEscrowed();
        uint256 rentBefore = ipb.totalRentEscrowed();
        uint256 creditsBefore = ipb.credits(feeRecipient);
        uint256 totalBurnedBefore = ipb.totalBurned();
        uint256 nextTokenBeforeUpgrade = ipb.nextTokenId();
        uint256 proposalIdBefore = ipb.currentProposalIdByParcel(mergedId);

        // Perform upgrade and initialize V2 metadata.
        IIPBV2Init v2 = _upgradeAndInitV2();
        assertEq(ipb.nextTokenId(), nextTokenBeforeUpgrade, "nextTokenId changed during upgrade");
        assertEq(ipb.totalBurned(), totalBurnedBefore, "totalBurned changed during upgrade");
        assertEq(ipb.totalOffersEscrowed(), offersBefore, "offers escrow drifted");
        assertEq(ipb.totalRentEscrowed(), rentBefore, "rent escrow drifted");
        assertEq(ipb.credits(feeRecipient), creditsBefore, "feeRecipient credits drifted");
        assertEq(ipb.currentProposalIdByParcel(mergedId), proposalIdBefore, "proposal id drifted");
        assertEq(ipb.ownerOf(mergedId), playerOne, "merged parcel ownership changed after upgrade");
        assertEq(v2.v2FeatureFlag(), V2_FLAG, "feature flag mismatch");
        assertEq(v2.v2Collector(), V2_COLLECTOR, "collector mismatch");

        // Subdivide the merged parcel under V2 to ensure functionality persists.
        uint256 postUpgradeChildStart = ipb.nextTokenId();
        vm.prank(playerOne, playerOne);
        ipb.exec(1, abi.encode(mergedId));

        uint256 postUpgradeNext = ipb.nextTokenId();
        assertEq(postUpgradeNext, postUpgradeChildStart + 4, "nextTokenId drift after post-upgrade subdivision");

        for (uint256 i = 0; i < 4; i++) {
            assertEq(ipb.ownerOf(postUpgradeChildStart + i), playerOne, "post-upgrade child ownership incorrect");
        }
        _expectNotMinted(mergedId);

        assertEq(
            IPBMaxV2(payable(address(proxy))).initializedVersion(),
            2,
            "reinitializer version not set"
        );
    }
}
