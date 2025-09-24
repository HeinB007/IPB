// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "forge-std/console.sol";

import {TransparentUpgradeableProxy} from "../../contracts/transparentProxy/TransparentProxy.sol";
import {TimelockedProxyAdmin} from "../../contracts/transparentProxy/TimelockedProxyAdmin.sol";
import {ExampleV1Upgradeable} from "../../contracts/transparentProxy/examples/ExampleV1Upgradeable.sol";
import {ExampleV2Upgradeable} from "../../contracts/transparentProxy/examples/ExampleV2Upgradeable.sol";

/// TimelockAdmin.t.sol
/// Tests for TimelockedProxyAdmin: propose/execute/cancel and pre-check enforcement
contract TimelockedProxyAdminTest is Test {
    // Actors
    address internal owner = address(0xA11CE); // owner of timelocked admin
    address internal guardian = address(0xBEEF);

    // System
    TimelockedProxyAdmin internal tla;
    TransparentUpgradeableProxy internal proxy;
    ExampleV1Upgradeable internal v1;

    uint48 internal constant DELAY = 1 days; // use short delay in tests with vm.warp

    // Events mirrored to expectEmit
    event UpgradeProposed(address indexed proxy, address indexed implementation, uint48 eta);
    event UpgradeExecuted(address indexed proxy, address indexed implementation);
    event UpgradeCancelled(address indexed proxy);

    function setUp() public {
        vm.label(owner, "Owner");
        vm.label(guardian, "Guardian");

        // Deploy timelocked admin (owner controls it)
        tla = new TimelockedProxyAdmin(owner, DELAY);
        vm.label(address(tla), "TimelockedAdmin");

        // Deploy V1 and proxy using the timelocked admin as proxy admin
        v1 = new ExampleV1Upgradeable();
        bytes memory initData = abi.encodeWithSelector(ExampleV1Upgradeable.initialize.selector, owner, guardian);
        proxy = new TransparentUpgradeableProxy(address(v1), address(tla), initData);
        vm.label(address(proxy), "TransparentProxy");
    }

    // Helper to propose an upgrade with precheck parameters
    function _propose(address impl, bytes memory data, bytes32 expCodehash, bytes32 expConstHash, uint256 minVersion) internal {
        vm.prank(owner);
        tla.proposeUpgrade(proxy, impl, data, expCodehash, expConstHash, minVersion);
    }

    function test_propose_and_execute_after_delay() public {
        // Deploy V2 and compute expected prechecks
        ExampleV2Upgradeable v2 = new ExampleV2Upgradeable();
        bytes32 codehashV2 = _codehash(address(v2));
        (bool okC, bytes memory outC) = address(v2).staticcall(abi.encodeWithSignature("constantHash()"));
        bytes32 constHashV2 = okC ? abi.decode(outC, (bytes32)) : bytes32(0);

        bytes memory initV2 = abi.encodeWithSelector(ExampleV2Upgradeable.initializeV2.selector, uint256(42));

        // Expect event on propose
        vm.expectEmit(true, true, false, false, address(tla));
        emit UpgradeProposed(address(proxy), address(v2), uint48(block.timestamp + DELAY));

        _propose(address(v2), initV2, codehashV2, constHashV2, 2);

        // Before eta: should revert
        vm.prank(owner);
        vm.expectRevert(bytes("Too early"));
        tla.executeUpgrade{value: 0}(proxy);

        // After eta: warp and execute
        vm.warp(block.timestamp + DELAY + 1);
        vm.prank(owner);
        vm.expectEmit(true, true, false, false, address(tla));
        emit UpgradeExecuted(address(proxy), address(v2));
        tla.executeUpgrade(proxy);

        // Verify implementation slot updated
        address implAfter = _readImpl(address(proxy));
        assertEq(implAfter, address(v2), "impl not updated");
    }

    function test_cancel_prevents_execution() public {
        ExampleV2Upgradeable v2 = new ExampleV2Upgradeable();
        bytes memory initV2 = abi.encodeWithSelector(ExampleV2Upgradeable.initializeV2.selector, uint256(1));

        _propose(address(v2), initV2, bytes32(0), bytes32(0), 0);

        // Cancel
        vm.prank(owner);
        vm.expectEmit(true, false, false, false, address(tla));
        emit UpgradeCancelled(address(proxy));
        tla.cancelUpgrade(proxy);

        // Try to execute after delay should revert as pending cleared
        vm.warp(block.timestamp + DELAY + 1);
        vm.prank(owner);
        vm.expectRevert();
        tla.executeUpgrade(proxy);
    }

    function test_precheck_codehash_mismatch_reverts() public {
        ExampleV2Upgradeable v2 = new ExampleV2Upgradeable();
        bytes memory data = abi.encodeWithSelector(ExampleV2Upgradeable.initializeV2.selector, uint256(1));
        bytes32 wrongCodehash = keccak256(abi.encode(address(v2), "wrong"));

        _propose(address(v2), data, wrongCodehash, bytes32(0), 0);
        vm.warp(block.timestamp + DELAY + 1);
        vm.prank(owner);
        vm.expectRevert(bytes("codehash mismatch"));
        tla.executeUpgrade(proxy);
    }

    function test_precheck_consthash_mismatch_reverts() public {
        ExampleV2Upgradeable v2 = new ExampleV2Upgradeable();
        bytes memory data = abi.encodeWithSelector(ExampleV2Upgradeable.initializeV2.selector, uint256(1));
        // Intentionally wrong expected const hash
        bytes32 expConstHash = keccak256("WRONG");

        _propose(address(v2), data, bytes32(0), expConstHash, 0);
        vm.warp(block.timestamp + DELAY + 1);
        vm.prank(owner);
        vm.expectRevert(bytes("constant mismatch"));
        tla.executeUpgrade(proxy);
    }

    function test_precheck_minVersion_reverts_when_too_low() public {
        ExampleV2Upgradeable v2 = new ExampleV2Upgradeable();
        bytes memory data = abi.encodeWithSelector(ExampleV2Upgradeable.initializeV2.selector, uint256(1));

        // Require version >= 3, but V2 returns 2
        _propose(address(v2), data, bytes32(0), bytes32(0), 3);
        vm.warp(block.timestamp + DELAY + 1);
        vm.prank(owner);
        vm.expectRevert(bytes("version too low"));
        tla.executeUpgrade(proxy);
    }

    function testFuzz_timelock_respects_delay(uint256 warpBefore) public {
        ExampleV2Upgradeable v2 = new ExampleV2Upgradeable();
        bytes memory data = abi.encodeWithSelector(ExampleV2Upgradeable.initializeV2.selector, uint256(1));

        _propose(address(v2), data, bytes32(0), bytes32(0), 0);

        // Bound warpBefore to [0, DELAY-1] to ensure pre-eta
        if (DELAY > 0) {
            uint256 boundBefore = bound(warpBefore, 0, uint256(DELAY - 1));
            vm.warp(block.timestamp + boundBefore);
            vm.prank(owner);
            vm.expectRevert();
            tla.executeUpgrade(proxy);
        }

        // Warp to after eta and succeed
        vm.warp(block.timestamp + DELAY + 1);
        vm.prank(owner);
        tla.executeUpgrade(proxy);
        assertEq(_readImpl(address(proxy)), address(v2));
    }

    // --- helpers
    function _readImpl(address p) internal view returns (address impl) {
        bytes32 slot = 0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc;
        impl = address(uint160(uint256(vm.load(p, slot))));
    }

    function _codehash(address a) internal view returns (bytes32 h) { assembly { h := extcodehash(a) } }
}

