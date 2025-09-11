// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {Script, console} from "forge-std/Script.sol";
import {TimelockController} from "@openzeppelin/contracts/governance/TimelockController.sol";
import {MyProjectV1} from "../contracts/implementation/MyProjectV1.sol";
import {MyProjectProxy} from "../contracts/proxy/MyProjectProxy.sol";
import {MyProjectProxyAdmin} from "../contracts/proxy/MyProjectProxyAdmin.sol";

/**
 * @title Deploy
 * @dev Comprehensive deployment script for the transparent proxy governance stack
 * @notice This script deploys the complete four-layer governance architecture:
 *         1. Gnosis Safe Multisig (external - must be created separately)
 *         2. TimelockController 
 *         3. ProxyAdmin
 *         4. TransparentUpgradeableProxy + Implementation
 * @custom:security-contact security@yourprotocol.com
 */
contract Deploy is Script {
    // ============ DEPLOYMENT CONFIGURATION ============
    
    struct DeploymentConfig {
        // Governance addresses
        address gnosisSafe;           // Gnosis Safe multisig address
        address pauseGuardian;        // Pause Guardian address  
        address emergencyAdmin;       // Emergency Admin address
        
        // Timelock configuration
        uint256 timelockDelay;        // Timelock delay in seconds (48 hours recommended)
        address[] timelockProposers;  // Addresses that can propose (should be Gnosis Safe)
        address[] timelockExecutors;  // Addresses that can execute (0x0 = anyone)
        
        // Initial token parameters
        uint256 initialSupply;        // Initial token supply
        string tokenName;            // Token name for display
        string tokenSymbol;          // Token symbol for display
    }

    struct DeploymentResult {
        address implementation;       // MyProjectV1 implementation
        address proxyAdmin;          // ProxyAdmin contract
        address timelock;            // TimelockController contract  
        address proxy;               // TransparentUpgradeableProxy contract
        bytes32 salt;                // Deployment salt used
    }

    // ============ CONSTANTS ============
    
    /// @dev Default timelock delay (48 hours)
    uint256 public constant DEFAULT_TIMELOCK_DELAY = 48 hours;
    
    /// @dev Minimum timelock delay (1 hour) 
    uint256 public constant MIN_TIMELOCK_DELAY = 1 hours;
    
    /// @dev Maximum timelock delay (30 days)
    uint256 public constant MAX_TIMELOCK_DELAY = 30 days;

    // ============ STATE VARIABLES ============
    
    DeploymentConfig private config;
    DeploymentResult private result;

    // ============ EVENTS ============
    
    event GovernanceStackDeployed(
        address indexed proxy,
        address indexed implementation, 
        address indexed timelock,
        address proxyAdmin,
        uint256 timelockDelay
    );

    event ContractDeployed(string name, address addr);

    // ============ MAIN DEPLOYMENT FUNCTION ============
    
    /**
     * @dev Main deployment function - deploys entire governance stack
     */
    function run() external {
        // Load configuration
        _loadConfiguration();
        
        // Validate configuration
        _validateConfiguration();

        // Start deployment
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        // Deploy governance stack
        _deployGovernanceStack();

        // Initialize contracts
        _initializeContracts();

        // Verify deployment
        _verifyDeployment();

        vm.stopBroadcast();

        // Output deployment summary
        _outputDeploymentSummary();
    }

    // ============ CONFIGURATION ============
    
    /**
     * @dev Loads deployment configuration from environment variables
     */
    function _loadConfiguration() internal {
        config.gnosisSafe = vm.envAddress("GNOSIS_SAFE_ADDRESS");
        config.pauseGuardian = vm.envOr("PAUSE_GUARDIAN_ADDRESS", address(0));
        config.emergencyAdmin = vm.envOr("EMERGENCY_ADMIN_ADDRESS", address(0));
        
        config.timelockDelay = vm.envOr("TIMELOCK_DELAY", DEFAULT_TIMELOCK_DELAY);
        config.initialSupply = vm.envOr("INITIAL_SUPPLY", uint256(0));
        config.tokenName = vm.envOr("TOKEN_NAME", string("MyProject Token"));
        config.tokenSymbol = vm.envOr("TOKEN_SYMBOL", string("MPT"));

        // Set up timelock roles
        config.timelockProposers = new address[](1);
        config.timelockProposers[0] = config.gnosisSafe;
        
        config.timelockExecutors = new address[](1);
        config.timelockExecutors[0] = address(0); // Anyone can execute after delay

        // Use pause guardian as emergency admin if not specified
        if (config.emergencyAdmin == address(0)) {
            config.emergencyAdmin = config.pauseGuardian;
        }
    }

    /**
     * @dev Validates deployment configuration
     */
    function _validateConfiguration() internal view {
        require(config.gnosisSafe != address(0), "Gnosis Safe address required");
        require(config.pauseGuardian != address(0), "Pause Guardian address required"); 
        require(config.emergencyAdmin != address(0), "Emergency Admin address required");
        
        require(
            config.timelockDelay >= MIN_TIMELOCK_DELAY && 
            config.timelockDelay <= MAX_TIMELOCK_DELAY,
            "Invalid timelock delay"
        );

        console.log("Configuration validated successfully");
        console.log("Gnosis Safe:", config.gnosisSafe);
        console.log("Pause Guardian:", config.pauseGuardian);
        console.log("Emergency Admin:", config.emergencyAdmin);
        console.log("Timelock Delay:", config.timelockDelay);
    }

    // ============ DEPLOYMENT FUNCTIONS ============
    
    /**
     * @dev Deploys the complete governance stack
     */
    function _deployGovernanceStack() internal {
        console.log("Deploying governance stack...");
        
        // Generate deployment salt for deterministic addresses
        result.salt = keccak256(abi.encodePacked(block.timestamp, msg.sender));

        // 1. Deploy TimelockController
        result.timelock = _deployTimelockController();
        
        // 2. Deploy ProxyAdmin (owned by TimelockController)
        result.proxyAdmin = _deployProxyAdmin();
        
        // 3. Deploy Implementation
        result.implementation = _deployImplementation();
        
        // 4. Deploy TransparentUpgradeableProxy
        result.proxy = _deployProxy();

        console.log("Governance stack deployed successfully");
    }

    /**
     * @dev Deploys the TimelockController contract
     */
    function _deployTimelockController() internal returns (address) {
        console.log("Deploying TimelockController...");
        
        TimelockController timelock = new TimelockController(
            config.timelockDelay,
            config.timelockProposers,
            config.timelockExecutors,
            config.gnosisSafe // admin
        );

        emit ContractDeployed("TimelockController", address(timelock));
        console.log("TimelockController deployed at:", address(timelock));
        
        return address(timelock);
    }

    /**
     * @dev Deploys the MyProjectProxyAdmin contract
     */
    function _deployProxyAdmin() internal returns (address) {
        console.log("Deploying MyProjectProxyAdmin...");

        MyProjectProxyAdmin proxyAdmin = new MyProjectProxyAdmin(result.timelock);

        emit ContractDeployed("MyProjectProxyAdmin", address(proxyAdmin));
        console.log("MyProjectProxyAdmin deployed at:", address(proxyAdmin));
        console.log("MyProjectProxyAdmin owner:", proxyAdmin.owner());

        return address(proxyAdmin);
    }

    /**
     * @dev Deploys the implementation contract
     */
    function _deployImplementation() internal returns (address) {
        console.log("Deploying MyProjectV1 implementation...");
        
        MyProjectV1 implementation = new MyProjectV1();
        
        emit ContractDeployed("MyProjectV1", address(implementation));
        console.log("Implementation deployed at:", address(implementation));
        
        return address(implementation);
    }

    /**
     * @dev Deploys the MyProjectProxy
     */
    function _deployProxy() internal returns (address) {
        console.log("Deploying MyProjectProxy...");

        // Prepare initialization data
        bytes memory initData = abi.encodeWithSelector(
            MyProjectV1.initialize.selector,
            result.timelock,      // initialAdmin (TimelockController)
            config.pauseGuardian, // pauseGuardian
            config.emergencyAdmin // emergencyAdmin
        );

        MyProjectProxy proxy = new MyProjectProxy(
            result.implementation,
            result.proxyAdmin,
            initData
        );

        emit ContractDeployed("MyProjectProxy", address(proxy));
        console.log("Proxy deployed at:", address(proxy));

        return address(proxy);
    }

    // ============ INITIALIZATION ============
    
    /**
     * @dev Initializes all deployed contracts
     */
    function _initializeContracts() internal {
        console.log("Initializing contracts...");

        // Proxy is automatically initialized during deployment
        // Additional initialization steps can be added here if needed
        
        console.log("Contracts initialized successfully");
    }

    // ============ VERIFICATION ============
    
    /**
     * @dev Verifies the deployment was successful
     */
    function _verifyDeployment() internal view {
        console.log("Verifying deployment...");
        
        // Verify TimelockController
        TimelockController timelock = TimelockController(payable(result.timelock));
        require(timelock.getMinDelay() == config.timelockDelay, "Timelock delay mismatch");
        require(timelock.hasRole(timelock.PROPOSER_ROLE(), config.gnosisSafe), "Gnosis Safe not proposer");
        
        // Verify MyProjectProxyAdmin
        MyProjectProxyAdmin proxyAdmin = MyProjectProxyAdmin(result.proxyAdmin);
        require(proxyAdmin.owner() == result.timelock, "MyProjectProxyAdmin owner mismatch");
        
        // Verify Proxy setup - Note: admin() and implementation() are only accessible via ProxyAdmin
        
        // Verify implementation initialization
        MyProjectV1 proxyContract = MyProjectV1(result.proxy);
        require(proxyContract.getImplementationVersion() == 1, "Implementation version mismatch");
        require(proxyContract.hasRole(proxyContract.DEFAULT_ADMIN_ROLE(), result.timelock), "Admin role not set");
        require(proxyContract.hasRole(proxyContract.PAUSER_ROLE(), config.pauseGuardian), "Pauser role not set");

        console.log("Deployment verification completed successfully");
    }

    // ============ UTILITY FUNCTIONS ============
    
    /**
     * @dev Outputs comprehensive deployment summary
     */
    function _outputDeploymentSummary() internal view {
        console.log("\n=== DEPLOYMENT SUMMARY ===");
        console.log("Network:", block.chainid);
        console.log("Deployer:", msg.sender);
        console.log("Deployment Salt:", vm.toString(result.salt));
        
        console.log("\n--- Governance Stack ---");
        console.log("1. Gnosis Safe (external):", config.gnosisSafe);
        console.log("2. TimelockController:", result.timelock);  
        console.log("3. ProxyAdmin:", result.proxyAdmin);
        console.log("4. TransparentUpgradeableProxy:", result.proxy);
        
        console.log("\n--- Implementation ---");
        console.log("MyProjectV1:", result.implementation);
        
        console.log("\n--- Key Addresses ---");
        console.log("Pause Guardian:", config.pauseGuardian);
        console.log("Emergency Admin:", config.emergencyAdmin);
        
        console.log("\n--- Configuration ---");
        console.log("Timelock Delay:", config.timelockDelay, "seconds");
        console.log("Initial Supply:", config.initialSupply);
        
        console.log("\n--- Next Steps ---");
        console.log("1. Verify contracts on block explorer");
        console.log("2. Test pause/unpause functionality");
        console.log("3. Rehearse upgrade process on testnet");
        console.log("4. Set up monitoring and alerts");
        console.log("5. Update documentation with addresses");
        
        // Log successful deployment for monitoring
        console.log("Governance stack deployed successfully!");
        console.log("Proxy:", result.proxy);
        console.log("Implementation:", result.implementation);
        console.log("Timelock:", result.timelock);
        console.log("ProxyAdmin:", result.proxyAdmin);
    }

    // ============ HELPER FUNCTIONS FOR TESTING ============
    
    /**
     * @dev Returns deployment results (for testing)
     */
    function getDeploymentResult() external view returns (DeploymentResult memory) {
        return result;
    }

    /**
     * @dev Returns deployment configuration (for testing)
     */
    function getDeploymentConfig() external view returns (DeploymentConfig memory) {
        return config;
    }

    /**
     * @dev Calculates CREATE2 address for deterministic deployment (if needed)
     */
    function calculateCreate2Address(
        bytes32 salt,
        bytes32 initCodeHash,
        address deployer
    ) external pure returns (address) {
        return address(uint160(uint256(keccak256(abi.encodePacked(
            bytes1(0xff),
            deployer,
            salt,
            initCodeHash
        )))));
    }
}