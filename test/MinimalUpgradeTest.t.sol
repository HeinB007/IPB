// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../contracts/IPB_Heavy/IPBMaxV2.sol";

/**
 * @title MinimalUpgradeTest
 * @notice Minimal test to verify our security fixes work
 */
contract MinimalUpgradeTest is Test {
    IPBMaxV2 ipb;
    address admin = makeAddr("admin");
    address user = makeAddr("user");

    function setUp() public {
        ipb = new IPBMaxV2();

        // Initialize the contract
        vm.prank(admin);
        ipb.initialize(admin, admin, admin);
    }

    function test_initializeV2_RequiresAdmin() public {
        // Test that initializeV2 requires admin
        vm.prank(user);
        vm.expectRevert("Unauthorized");
        ipb.initializeV2(123, user);

        // Test that admin can call it
        vm.prank(admin);
        ipb.initializeV2(123, user);

        assertEq(ipb.v2FeatureFlag(), 123);
        assertEq(ipb.v2Collector(), user);
    }

    function test_sweepCredits_OnlyAdmin() public {
        // Give some credits to admin
        vm.prank(admin);
        ipb.setCredits(admin, 1000);

        // User tries to sweep (should fail)
        vm.prank(user);
        vm.expectRevert("Unauthorized");
        ipb.sweepCredits(admin, user, 100);

        // Admin can sweep
        vm.prank(admin);
        ipb.sweepCredits(admin, user, 100);

        assertEq(ipb.credits(admin), 900);
        assertEq(ipb.credits(user), 100);
    }

    function test_observabilityFunctions() public {
        // These should not revert and return valid data
        ipb.initializedVersion();
        ipb.proxyAdmin();
        ipb.proxyImplementation();
    }
}