// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "forge-std/console.sol";

import {TransparentUpgradeableProxy} from "../../contracts/transparentProxy/TransparentProxy.sol";
import {ProxyAdmin} from "../../contracts/transparentProxy/ProxyAdmin.sol";
import {ExampleV1Upgradeable} from "../../contracts/transparentProxy/examples/ExampleV1Upgradeable.sol";
import {ExampleV2Upgradeable} from "../../contracts/transparentProxy/examples/ExampleV2Upgradeable.sol";

/// UpgradeFlow.t.sol
/// Thoroughly commented tests covering upgrade happy path and storage preservation
contract UpgradeFlowTest is Test {
    // Actors
    address internal adminEOA   = address(0xA11CE);
    address internal guardianEOA= address(0xBEEF);
    address internal user       = address(0xCAFE);

    // System
    ProxyAdmin internal proxyAdmin;
    TransparentUpgradeableProxy internal proxy;
    ExampleV1Upgradeable internal v1;

    function setUp() public {
        vm.label(adminEOA, "AdminEOA");
        vm.label(guardianEOA, "GuardianEOA");
        vm.label(user, "User");

        proxyAdmin = new ProxyAdmin(adminEOA);
        v1 = new ExampleV1Upgradeable();

        bytes memory initData = abi.encodeWithSelector(ExampleV1Upgradeable.initialize.selector, adminEOA, guardianEOA);
        proxy = new TransparentUpgradeableProxy(address(v1), address(proxyAdmin), initData);

        vm.deal(user, 10 ether);
    }

    // Helpers to view proxy as V1/V2
    function P_asV1() internal view returns (ExampleV1Upgradeable) { return ExampleV1Upgradeable(address(proxy)); }
    function P_asV2() internal view returns (ExampleV2Upgradeable) { return ExampleV2Upgradeable(address(proxy)); }

    /// Happy path: V1 → V2 with reinitializer, storage preserved and new features enabled
    function test_upgrade_preserves_state_and_enables_new_features() public {
        // Pre-state: set a governance value and a user balance in V1
        vm.prank(adminEOA);
        P_asV1().setValue(777);
        vm.prank(user);
        P_asV1().deposit(123);
        assertEq(P_asV1().value(), 777);
        assertEq(P_asV1().balanceOf(user), 123);

        // Deploy V2 and prepare reinitializer data
        ExampleV2Upgradeable v2 = new ExampleV2Upgradeable();
        bytes memory initV2 = abi.encodeWithSelector(ExampleV2Upgradeable.initializeV2.selector, uint256(42));

        // Execute upgrade via ProxyAdmin owner
        vm.prank(adminEOA);
        proxyAdmin.upgradeAndCall(proxy, address(v2), initV2);

        // Old state must be preserved
        assertEq(P_asV1().value(), 777, "governance value changed");
        assertEq(P_asV1().balanceOf(user), 123, "user balance changed");

        // New functionality available
        assertEq(P_asV2().version(), 2, "version not upgraded");
        assertEq(P_asV2().newFeature(), 42, "reinitializer not applied");

        // Admin can set new feature; users cannot
        vm.prank(adminEOA);
        P_asV2().setNewFeature(99);
        assertEq(P_asV2().newFeature(), 99);

        vm.prank(user);
        vm.expectRevert();
        P_asV2().setNewFeature(1);
    }

    /// The reinitializer should only run once; second call should revert
    function test_reinitializer_only_once() public {
        ExampleV2Upgradeable v2 = new ExampleV2Upgradeable();
        bytes memory initV2 = abi.encodeWithSelector(ExampleV2Upgradeable.initializeV2.selector, uint256(42));

        vm.prank(adminEOA);
        proxyAdmin.upgradeAndCall(proxy, address(v2), initV2);

        // Attempt to call initializeV2 again after upgrade should revert via version guard
        vm.expectRevert();
        P_asV2().initializeV2(7);
    }

    /// Pause should never block withdrawals (guardian can pause, unpause requires admin)
    function test_pause_does_not_block_withdrawals() public {
        // Deposit
        vm.prank(user);
        P_asV1().deposit(50);
        assertEq(P_asV1().balanceOf(user), 50);

        // Guardian pauses; deposits should revert
        vm.prank(guardianEOA);
        P_asV1().pause();

        vm.prank(user);
        vm.expectRevert("Paused");
        P_asV1().deposit(1);

        // Withdraw must still succeed
        vm.prank(user);
        P_asV1().withdraw(10);
        assertEq(P_asV1().balanceOf(user), 40);

        // Admin unpauses
        vm.prank(adminEOA);
        P_asV1().unpause();
    }
}

