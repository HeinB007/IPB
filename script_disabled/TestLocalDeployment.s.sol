// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {Script, console} from "forge-std/Script.sol";
import {MyProjectV1} from "../contracts/implementation/MyProjectV1.sol";
import {MyProjectProxyAdmin} from "../contracts/proxy/MyProjectProxyAdmin.sol";

/**
 * @title TestLocalDeployment
 * @dev Script to test the local deployment setup
 * @notice This script verifies that the deployed contracts work correctly
 */
contract TestLocalDeployment is Script {
    // Contract addresses (update these after deployment)
    address constant PROXY_ADDRESS = 0x1234567890123456789012345678901234567890; // Update after deployment
    address constant PROXY_ADMIN_ADDRESS = 0x1234567890123456789012345678901234567890; // Update after deployment
    address constant TIMELOCK_ADDRESS = 0x1234567890123456789012345678901234567890; // Update after deployment

    function run() external {
        console.log("Testing local deployment...");

        // Test 1: Basic proxy functionality
        testProxyFunctionality();

        // Test 2: Access control
        testAccessControl();

        // Test 3: Pause functionality
        testPauseFunctionality();

        console.log("All tests passed!");
    }

    function testProxyFunctionality() internal {
        console.log("Testing proxy functionality...");

        MyProjectV1 proxy = MyProjectV1(PROXY_ADDRESS);

        // Test implementation version
        uint256 version = proxy.getImplementationVersion();
        require(version == 1, "Wrong implementation version");
        console.log("Implementation version:", version);

        // Test that proxy delegates calls correctly
        require(proxy.hasRole(proxy.DEFAULT_ADMIN_ROLE(), TIMELOCK_ADDRESS), "Admin role not set correctly");
        console.log("Proxy delegation working correctly");
    }

    function testAccessControl() internal {
        console.log("Testing access control...");

        MyProjectV1 proxy = MyProjectV1(PROXY_ADDRESS);

        // Check roles are set correctly
        require(proxy.hasRole(proxy.DEFAULT_ADMIN_ROLE(), TIMELOCK_ADDRESS), "DEFAULT_ADMIN_ROLE not set");
        console.log("DEFAULT_ADMIN_ROLE set correctly");

        // Test that non-admin cannot call admin functions
        vm.expectRevert(); // Should revert because caller is not admin
        proxy.pause();

        console.log("Access control working correctly");
    }

    function testPauseFunctionality() internal {
        console.log("Testing pause functionality...");

        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        MyProjectV1 proxy = MyProjectV1(PROXY_ADDRESS);

        // Should be unpaused initially
        require(!proxy.paused(), "Contract should not be paused initially");
        console.log("Contract initially unpaused");

        // Pause the contract (this should work if deployer has PAUSER_ROLE)
        proxy.pause();
        require(proxy.paused(), "Contract should be paused after pause()");
        console.log("Pause functionality working");

        // Unpause the contract
        proxy.unpause();
        require(!proxy.paused(), "Contract should be unpaused after unpause()");
        console.log("Unpause functionality working");

        vm.stopBroadcast();
    }

    // Helper function to update contract addresses
    function setContractAddresses(
        address proxy,
        address proxyAdmin,
        address timelock
    ) external {
        console.log("Contract addresses updated:");
        console.log("- Proxy:", proxy);
        console.log("- ProxyAdmin:", proxyAdmin);
        console.log("- Timelock:", timelock);
        console.log("Please update the constants in this script");
    }
}