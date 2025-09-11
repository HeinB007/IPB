// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {Script, console} from "forge-std/Script.sol";
import {TimelockController} from "@openzeppelin/contracts/governance/TimelockController.sol";
import {MyProjectV1} from "../contracts/implementation/MyProjectV1.sol";
import {MyProjectProxy} from "../contracts/proxy/MyProjectProxy.sol";
import {MyProjectProxyAdmin} from "../contracts/proxy/MyProjectProxyAdmin.sol";

/**
 * @title DeployLocal
 * @dev Local testing deployment script for the transparent proxy setup
 * @notice This script deploys a simplified version for local development and testing:
 *         1. Mock deployer as admin (no Gnosis Safe required)
 *         2. Short timelock delay for faster testing
 *         3. Simplified governance setup
 * @custom:security-contact security@yourprotocol.com
 */
contract DeployLocal is Script {
    // ============ DEPLOYMENT CONFIGURATION ============

    struct DeploymentConfig {
        address deployer;           // Deployer address (used as admin)
        address pauseGuardian;      // Pause Guardian address
        address emergencyAdmin;     // Emergency Admin address
        uint256 timelockDelay;      // Short delay for testing
        address[] timelockProposers;
        address[] timelockExecutors;
    }

    struct DeploymentResult {
        address implementation;
        address proxyAdmin;
        address timelock;
        address proxy;
    }

    // ============ CONSTANTS ============

    /// @dev Short timelock delay for local testing (5 minutes)
    uint256 public constant LOCAL_TIMELOCK_DELAY = 5 minutes;

    // ============ STATE VARIABLES ============

    DeploymentConfig private config;
    DeploymentResult private result;

    // ============ EVENTS ============

    event LocalDeploymentCompleted(
        address indexed proxy,
        address indexed implementation,
        address indexed timelock,
        address proxyAdmin
    );

    // ============ MAIN DEPLOYMENT FUNCTION ============

    /**
     * @dev Main deployment function for local testing
     */
    function run() external {
        // Setup local configuration
        _setupLocalConfig();

        // Validate configuration
        _validateLocalConfig();

        // Start deployment
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        // Deploy contracts
        _deployContracts();

        // Initialize proxy
        _initializeProxy();

        // Verify deployment
        _verifyLocalDeployment();

        vm.stopBroadcast();

        // Output results
        _outputLocalSummary();
    }

    // ============ LOCAL CONFIGURATION ============

    /**
     * @dev Sets up configuration for local testing
     */
    function _setupLocalConfig() internal {
        address deployer = vm.envAddress("DEPLOYER_ADDRESS");

        // Use deployer as default for all roles if not specified
        config.deployer = deployer;
        config.pauseGuardian = vm.envOr("PAUSE_GUARDIAN_ADDRESS", deployer);
        config.emergencyAdmin = vm.envOr("EMERGENCY_ADMIN_ADDRESS", deployer);
        config.timelockDelay = vm.envOr("TIMELOCK_DELAY", LOCAL_TIMELOCK_DELAY);

        // Set up timelock roles - deployer can propose and execute
        config.timelockProposers = new address[](1);
        config.timelockProposers[0] = deployer;

        config.timelockExecutors = new address[](1);
        config.timelockExecutors[0] = deployer; // Deployer can execute for testing

        console.log("Local configuration set up:");
        console.log("- Deployer/Admin:", deployer);
        console.log("- Pause Guardian:", config.pauseGuardian);
        console.log("- Emergency Admin:", config.emergencyAdmin);
        console.log("- Timelock Delay:", config.timelockDelay, "seconds");
    }

    /**
     * @dev Validates local configuration
     */
    function _validateLocalConfig() internal view {
        require(config.deployer != address(0), "Deployer address required");
        require(config.pauseGuardian != address(0), "Pause Guardian address required");
        require(config.emergencyAdmin != address(0), "Emergency Admin address required");
        require(config.timelockDelay > 0, "Timelock delay must be > 0");

        console.log("Local configuration validated successfully");
    }

    // ============ DEPLOYMENT FUNCTIONS ============

    /**
     * @dev Deploys all contracts for local testing
     */
    function _deployContracts() internal {
        console.log("Deploying contracts for local testing...");

        // 1. Deploy TimelockController
        result.timelock = _deployTimelock();

        // 2. Deploy ProxyAdmin
        result.proxyAdmin = _deployProxyAdmin();

        // 3. Deploy Implementation
        result.implementation = _deployImplementation();

        // 4. Deploy Proxy
        result.proxy = _deployProxy();

        console.log("All contracts deployed successfully");
    }

    /**
     * @dev Deploys TimelockController with short delay for testing
     */
    function _deployTimelock() internal returns (address) {
        console.log("Deploying TimelockController...");

        TimelockController timelock = new TimelockController(
            config.timelockDelay,
            config.timelockProposers,
            config.timelockExecutors,
            config.deployer // initial admin
        );

        console.log("TimelockController deployed at:", address(timelock));
        return address(timelock);
    }

    /**
     * @dev Deploys MyProjectProxyAdmin
     */
    function _deployProxyAdmin() internal returns (address) {
        console.log("Deploying MyProjectProxyAdmin...");

        MyProjectProxyAdmin proxyAdmin = new MyProjectProxyAdmin(result.timelock);

        console.log("MyProjectProxyAdmin deployed at:", address(proxyAdmin));
        console.log("MyProjectProxyAdmin owner:", proxyAdmin.owner());

        return address(proxyAdmin);
    }

    /**
     * @dev Deploys MyProjectV1 implementation
     */
    function _deployImplementation() internal returns (address) {
        console.log("Deploying MyProjectV1 implementation...");

        MyProjectV1 implementation = new MyProjectV1();

        console.log("Implementation deployed at:", address(implementation));
        return address(implementation);
    }

    /**
     * @dev Deploys MyProjectProxy
     */
    function _deployProxy() internal returns (address) {
        console.log("Deploying MyProjectProxy...");

        MyProjectProxy proxy = new MyProjectProxy(
            result.implementation,
            result.proxyAdmin,
            "" // No initialization data - we'll initialize separately
        );

        console.log("Proxy deployed at:", address(proxy));
        return address(proxy);
    }

    // ============ INITIALIZATION ============

    /**
     * @dev Initializes the proxy contract
     */
    function _initializeProxy() internal {
        console.log("Initializing proxy...");

        // Initialize through the proxy
        MyProjectV1 proxyContract = MyProjectV1(result.proxy);

        proxyContract.initialize(
            result.timelock,      // initialAdmin
            config.pauseGuardian, // pauseGuardian
            config.emergencyAdmin, // emergencyAdmin
            1000000 * 10**18     // initialSupply (1M tokens)
        );

        console.log("Proxy initialized successfully");
    }

    // ============ VERIFICATION ============

    /**
     * @dev Verifies local deployment
     */
    function _verifyLocalDeployment() internal view {
        console.log("Verifying local deployment...");

        // Verify TimelockController
        TimelockController timelock = TimelockController(payable(result.timelock));
        require(timelock.getMinDelay() == config.timelockDelay, "Timelock delay mismatch");
        require(timelock.hasRole(timelock.PROPOSER_ROLE(), config.deployer), "Deployer not proposer");

        // Verify ProxyAdmin
        MyProjectProxyAdmin proxyAdmin = MyProjectProxyAdmin(result.proxyAdmin);
        require(proxyAdmin.owner() == result.timelock, "ProxyAdmin owner mismatch");

        // Verify proxy contract
        MyProjectV1 proxyContract = MyProjectV1(result.proxy);
        require(proxyContract.getImplementationVersion() == 1, "Implementation version mismatch");
        require(proxyContract.hasRole(proxyContract.DEFAULT_ADMIN_ROLE(), result.timelock), "Admin role not set");
        require(proxyContract.hasRole(proxyContract.PAUSER_ROLE(), config.pauseGuardian), "Pauser role not set");

        console.log("Local deployment verification completed successfully");
    }

    // ============ OUTPUT FUNCTIONS ============

    /**
     * @dev Outputs deployment summary for local testing
     */
    function _outputLocalSummary() internal view {
        console.log("\n=== LOCAL DEPLOYMENT SUMMARY ===");
        console.log("Network:", block.chainid);
        console.log("Deployer:", config.deployer);

        console.log("\n--- Deployed Contracts ---");
        console.log("1. TimelockController:", result.timelock);
        console.log("2. MyProjectProxyAdmin:", result.proxyAdmin);
        console.log("3. MyProjectV1 Implementation:", result.implementation);
        console.log("4. MyProjectProxy:", result.proxy);

        console.log("\n--- Roles ---");
        console.log("Admin/Deployer:", config.deployer);
        console.log("Pause Guardian:", config.pauseGuardian);
        console.log("Emergency Admin:", config.emergencyAdmin);

        console.log("\n--- Configuration ---");
        console.log("Timelock Delay:", config.timelockDelay, "seconds");

        console.log("\n--- Testing Commands ---");
        console.log("# Test basic functionality:");
        console.log("cast call", result.proxy, "getImplementationVersion()(uint256)");
        console.log("");
        console.log("# Test pause functionality:");
        console.log("cast send", result.proxy, "pause() --private-key $PRIVATE_KEY");
        console.log("");
        console.log("# Test upgrade (after deploying V2):");
        console.log("cast send", result.proxyAdmin, "upgradeAndCall(address,address,bytes) --private-key $PRIVATE_KEY");

        console.log("\n=== Local deployment completed successfully! ===");
    }

    // ============ HELPER FUNCTIONS ============

    /**
     * @dev Returns deployment results for testing
     */
    function getDeploymentResult() external view returns (DeploymentResult memory) {
        return result;
    }

    /**
     * @dev Returns deployment configuration for testing
     */
    function getDeploymentConfig() external view returns (DeploymentConfig memory) {
        return config;
    }
}