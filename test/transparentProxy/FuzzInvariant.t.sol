// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";

import {TransparentUpgradeableProxy} from "../../contracts/transparentProxy/TransparentProxy.sol";
import {ProxyAdmin} from "../../contracts/transparentProxy/ProxyAdmin.sol";
import {ExampleV1Upgradeable} from "../../contracts/transparentProxy/examples/ExampleV1Upgradeable.sol";

/// FuzzInvariant.t.sol
/// Property-based tests for pause/withdraw behavior and upgrade timing assists
contract FuzzInvariantTest is Test {
    address internal adminEOA   = address(0xA11CE);
    address internal guardianEOA= address(0xBEEF);
    address internal user       = address(0xCAFE);

    ProxyAdmin internal proxyAdmin;
    TransparentUpgradeableProxy internal proxy;
    ExampleV1Upgradeable internal v1;

    function setUp() public {
        proxyAdmin = new ProxyAdmin(adminEOA);
        v1 = new ExampleV1Upgradeable();
        bytes memory initData = abi.encodeWithSelector(ExampleV1Upgradeable.initialize.selector, adminEOA, guardianEOA);
        proxy = new TransparentUpgradeableProxy(address(v1), address(proxyAdmin), initData);
        vm.deal(user, 100 ether);
    }

    function P_asV1() internal view returns (ExampleV1Upgradeable) { return ExampleV1Upgradeable(address(proxy)); }

    /// Fuzz: After pausing, deposits revert but withdrawals still succeed up to current balance
    function testFuzz_pause_blocks_deposits_but_not_withdrawals(uint256 dep, uint256 w) public {
        // Bound deposit and withdraw to safe ranges
        dep = bound(dep, 1, 1e24);
        w = bound(w, 0, dep);

        // user deposits
        vm.prank(user);
        P_asV1().deposit(dep);
        assertEq(P_asV1().balanceOf(user), dep);

        // guardian pauses
        vm.prank(guardianEOA);
        P_asV1().pause();

        // deposits should revert when paused
        vm.prank(user);
        vm.expectRevert("Paused");
        P_asV1().deposit(1);

        // withdraw should still work for any w <= balance
        vm.prank(user);
        P_asV1().withdraw(w);
        assertEq(P_asV1().balanceOf(user), dep - w);
    }
}

