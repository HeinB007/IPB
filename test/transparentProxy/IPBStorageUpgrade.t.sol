// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "forge-std/console.sol";

import {DeployIPBProxy} from "../../script/DeployIPBProxy.s.sol";
import {IPB} from "../../contracts/IPB_Heavy/IPBMaxV1.sol";
import {IPBMaxV2} from "../../contracts/IPB_Heavy/IPBMaxV2.sol";
import {IPBMaxProxyAdmin} from "../../contracts/IPB_Heavy/IPBMaxProxyAdmin.sol";
import {IIPBMaxTransparentUpgradeableProxy} from "../../contracts/IPB_Heavy/IPBMaxTransparentUpgradeableProxy.sol";
import {TimelockController} from "../../contracts/IPB_Heavy/IPBTimelockController.sol";

contract IPBStorageUpgradeTest is Test {

    DeployIPBProxy private deployScript;

    address private proxy;
    address private proxyAdminAddr;
    address private implementationV1;
    TimelockController private timelock;
    IPB private ipb;

    address private proposer;
    address private appAdmin;
    address private playerOne;
    address private feeRecipient;

    function setUp() public {
        deployScript = new DeployIPBProxy();

        proposer = vm.addr(1001);
        appAdmin = vm.addr(1002);
        playerOne = vm.addr(1003);
        feeRecipient = vm.addr(1004);

        DeployIPBProxy.DeployConfig memory cfg = DeployIPBProxy.DeployConfig({
            legacyProxyAdminOwner: proposer,
            appOwner: appAdmin,
            playerOne: playerOne,
            feeRecipient: feeRecipient,
            timelockMinDelay: 2 days,
            timelockProposer: proposer,
            timelockExecutor: proposer,
            timelockAdmin: address(0),
            allowZeroDelay: false
        });

        (address p, address pa, address implV1, address tl) = deployScript.simulateDeploy(cfg);
        proxy = p; proxyAdminAddr = pa; implementationV1 = implV1; timelock = TimelockController(payable(tl));
        ipb = IPB(payable(proxy));

        // Ensure base timestamp differs from `_DONE_TIMESTAMP` (1) so freshly scheduled operations go
        // through the usual Waiting → Ready → Done lifecycle.
        vm.warp(1000);

        console.log("[SETUP] proxy", proxy);
        console.log("[SETUP] proxyAdmin", proxyAdminAddr);
        console.log("[SETUP] implementationV1", implementationV1);
        console.log("[SETUP] timelock", address(timelock));

        // quick sanity
        assertEq(IPBMaxProxyAdmin(proxyAdminAddr).owner(), address(timelock), "proxy admin not timelock-owned");
        assertEq(ipb.admin(), appAdmin, "admin mismatch");
        assertEq(ipb.ownerOf(ipb.GENESIS_TOKEN_ID()), playerOne, "genesis owner mismatch");
    }

    function testUpgradeToV2_noStorageCollisions() public {
        // snapshot V1 core state
        address adminBefore = ipb.admin();
        address feeRecipientBefore = ipb.feeRecipient();
        uint256 nextIdBefore = ipb.nextTokenId();
        uint256 burnedBefore = ipb.totalBurned();
        address ownerGenesisBefore = ipb.ownerOf(ipb.GENESIS_TOKEN_ID());

        console.log("[V1] admin", adminBefore);
        console.log("[V1] feeRecipient", feeRecipientBefore);
        console.log("[V1] nextTokenId", nextIdBefore);
        console.log("[V1] totalBurned", burnedBefore);
        console.log("[V1] genesis owner", ownerGenesisBefore);

        // Deploy V2 logic
        IPBMaxV2 v2 = new IPBMaxV2();
        console.log("[UPGRADE] deployed V2 implementation", address(v2));

        // Prepare upgrade + initializeV2
        uint256 v2Flag = 12345;
        address v2Collector = address(0xBEEF);
        bytes memory initV2 = abi.encodeWithSelector(IPBMaxV2.initializeV2.selector, v2Flag, v2Collector);
        console.log("[UPGRADE] encoded initializeV2 data length", initV2.length);

        // Schedule & execute via timelock -> ProxyAdmin.upgradeAndCall(proxy, v2, initV2)
        bytes32 predecessor = bytes32(0);
        bytes32 salt = keccak256("ipb-v2-storage-check");
        address target = proxyAdminAddr;
        bytes memory callData = abi.encodeWithSelector(
            IPBMaxProxyAdmin.upgradeAndCall.selector,
            IIPBMaxTransparentUpgradeableProxy(payable(proxy)),
            address(v2),
            initV2
        );

        vm.prank(proposer, proposer);
        timelock.schedule(target, 0, callData, predecessor, salt, 2 days);
        bytes32 opId = timelock.hashOperation(target, 0, callData, predecessor, salt);
        uint256 minDelay = timelock.getMinDelay();
        vm.warp(block.timestamp + minDelay + 1);
        vm.roll(block.number + 1);
        vm.prank(proposer, proposer);
        timelock.execute(target, 0, callData, predecessor, salt);
        console.log("[UPGRADE] timelock execute completed");

        // Cast proxy to V2 interface and verify new vars are set
        IPBMaxV2 v2Proxy = IPBMaxV2(payable(proxy));
        assertEq(v2Proxy.v2FeatureFlag(), v2Flag, "v2 flag not set");
        assertEq(v2Proxy.v2Collector(), v2Collector, "v2 collector not set");

        // Verify core V1 state is unchanged
        assertEq(ipb.admin(), adminBefore, "admin changed");
        assertEq(ipb.feeRecipient(), feeRecipientBefore, "feeRecipient changed");
        assertEq(ipb.nextTokenId(), nextIdBefore, "nextTokenId changed");
        assertEq(ipb.totalBurned(), burnedBefore, "totalBurned changed");
        assertEq(ipb.ownerOf(ipb.GENESIS_TOKEN_ID()), ownerGenesisBefore, "genesis owner changed");

        // Initializer guards hold: initialize reverts; initializeV2 cannot run twice
        vm.expectRevert(IPB.AlreadyInitialized.selector);
        ipb.initialize(adminBefore, playerOne, feeRecipientBefore);

        vm.expectRevert(IPB.InitVersionTooLow.selector);
        v2Proxy.initializeV2(1, address(1));

        // Observability helpers expose upgrade authority and implementation slots
        assertEq(v2Proxy.proxyAdmin(), address(timelock), "proxyAdmin mismatch");
        assertEq(v2Proxy.proxyImplementation(), address(v2), "implementation slot mismatch");
        assertEq(v2Proxy.initializedVersion(), 2, "initialized version incorrect");

        // Two-step admin transfer: request and cancel path
        address candidate = address(0xB0B);
        vm.prank(appAdmin);
        v2Proxy.transferAdmin(candidate);
        assertEq(v2Proxy.pendingAdmin(), candidate, "pending admin not recorded");
        assertEq(v2Proxy.admin(), appAdmin, "admin should remain unchanged");

        vm.prank(appAdmin);
        v2Proxy.cancelAdminTransfer();
        assertEq(v2Proxy.pendingAdmin(), address(0), "pending admin not cleared after cancel");
        assertEq(v2Proxy.admin(), appAdmin, "admin changed on cancel");

        vm.expectRevert(IPB.InvalidState.selector);
        vm.prank(appAdmin);
        v2Proxy.cancelAdminTransfer();

        // Two-step admin transfer: happy path with accept
        address finalAdmin = address(0xC0C);
        vm.prank(appAdmin);
        v2Proxy.transferAdmin(finalAdmin);
        assertEq(v2Proxy.pendingAdmin(), finalAdmin, "pending admin incorrect");

        vm.expectRevert(IPB.Unauthorized.selector);
        vm.prank(playerOne);
        v2Proxy.acceptAdmin();

        vm.prank(finalAdmin);
        v2Proxy.acceptAdmin();
        assertEq(v2Proxy.pendingAdmin(), address(0), "pending admin not cleared after accept");
        assertEq(v2Proxy.admin(), finalAdmin, "admin not updated after accept");
        assertEq(v2Proxy.initializedVersion(), 2, "version changed after admin transfer");
    }
}
