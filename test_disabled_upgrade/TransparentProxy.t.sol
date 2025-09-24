// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";

import {TransparentUpgradeableProxy} from "../contracts/transparentProxy/TransparentProxy.sol";
import {ProxyAdmin} from "../contracts/transparentProxy/ProxyAdmin.sol";
import {ExampleV1Upgradeable} from "../contracts/transparentProxy/examples/ExampleV1Upgradeable.sol";
import {ExampleV2Upgradeable} from "../contracts/transparentProxy/examples/ExampleV2Upgradeable.sol";

contract TransparentProxyTest is Test {
    TransparentUpgradeableProxy proxy;
    ProxyAdmin proxyAdmin;
    ExampleV1Upgradeable v1;

    address adminEOA = address(0xA11CE);
    address guardianEOA = address(0xBEEF);
    address user = address(0xCAFE);

    function setUp() public {
        vm.label(adminEOA, "AdminEOA");
        vm.label(guardianEOA, "GuardianEOA");
        vm.label(user, "User");

        // Deploy admin and implementation
        proxyAdmin = new ProxyAdmin(adminEOA);
        v1 = new ExampleV1Upgradeable();

        // Init data
        bytes memory initData = abi.encodeWithSelector(ExampleV1Upgradeable.initialize.selector, adminEOA, guardianEOA);

        // Deploy proxy
        proxy = new TransparentUpgradeableProxy(address(v1), address(proxyAdmin), initData);
    }

    function _asV1() internal view returns (ExampleV1Upgradeable) {
        return ExampleV1Upgradeable(address(proxy));
    }

    function _asV2() internal view returns (ExampleV2Upgradeable) {
        return ExampleV2Upgradeable(address(proxy));
    }

    function test_user_can_call_implementation() public {
        vm.prank(user);
        _asV1().deposit(100);
        assertEq(_asV1().balanceOf(user), 100);
    }

    function test_admin_cannot_fallback_to_impl() public {
        // Simulate call from the admin contract itself (ProxyAdmin)
        vm.prank(address(proxyAdmin));
        vm.expectRevert(TransparentUpgradeableProxy.ProxyDeniedAdminAccess.selector);
        _asV1().deposit(1);
    }

    function test_pause_guardian_cannot_block_withdraw() public {
        // user deposits first
        vm.prank(user);
        _asV1().deposit(50);
        assertEq(_asV1().balanceOf(user), 50);

        // guardian pauses
        vm.prank(guardianEOA);
        _asV1().pause();
        assertTrue(_asV1().paused());

        // deposit reverts
        vm.prank(user);
        vm.expectRevert("Paused");
        _asV1().deposit(1);

        // withdraw still works
        vm.prank(user);
        _asV1().withdraw(10);
        assertEq(_asV1().balanceOf(user), 40);

        // admin unpauses
        vm.prank(adminEOA);
        _asV1().unpause();
        assertFalse(_asV1().paused());
    }

    function test_upgrade_preserves_storage() public {
        // Set baseline state
        vm.prank(adminEOA);
        _asV1().setValue(777);
        vm.prank(user);
        _asV1().deposit(123);
        assertEq(_asV1().value(), 777);
        assertEq(_asV1().balanceOf(user), 123);

        // Deploy V2 and upgrade with reinitializer
        ExampleV2Upgradeable v2 = new ExampleV2Upgradeable();

        vm.prank(adminEOA);
        proxyAdmin.upgradeAndCall(proxy, address(v2), abi.encodeWithSelector(ExampleV2Upgradeable.initializeV2.selector, uint256(42)));

        // Old state preserved
        assertEq(_asV1().value(), 777);
        assertEq(_asV1().balanceOf(user), 123);

        // New functionality available
        assertEq(_asV2().version(), 2);
        assertEq(_asV2().newFeature(), 42);

        // Admin sets new feature
        vm.prank(adminEOA);
        _asV2().setNewFeature(99);
        assertEq(_asV2().newFeature(), 99);
    }
}
