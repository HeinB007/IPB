// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {Script, console} from "forge-std/Script.sol";
import {TimelockController} from "@openzeppelin/contracts/governance/TimelockController.sol";
import {ProxyAdmin} from "@openzeppelin/contracts/proxy/transparent/ProxyAdmin.sol";
import {ITransparentUpgradeableProxy} from "@openzeppelin/contracts/proxy/transparent/TransparentUpgradeableProxy.sol";

/**
 * @title ProposeUpgrade
 * @dev Script to propose contract upgrades through the governance timelock
 * @notice This script generates the necessary calldata for upgrading implementations
 *         and queues the proposal in the TimelockController with proper delay
 * @custom:security-contact security@yourprotocol.com
 */
contract ProposeUpgrade is Script {
    // ============ UPGRADE CONFIGURATION ============
    
    struct UpgradeConfig {
        address timelock;           // TimelockController address
        address proxyAdmin;         // ProxyAdmin address  
        address proxy;              // TransparentUpgradeableProxy address
        address newImplementation;  // New implementation address
        bytes upgradeCalldata;      // Optional calldata for upgradeToAndCall
        uint256 value;              // ETH value to send (usually 0)
        bytes32 salt;               // Salt for proposal (optional)
        string description;         // Upgrade description
    }

    struct ProposalInfo {
        bytes32 id;                 // Proposal ID
        address target;             // Target contract (ProxyAdmin)
        uint256 value;              // ETH value
        bytes data;                 // Encoded function call
        bytes32 predecessor;        // Previous proposal dependency
        bytes32 salt;               // Proposal salt
        uint256 delay;              // Execution delay
        uint256 executionTime;      // Earliest execution time
    }

    // ============ STATE VARIABLES ============
    
    UpgradeConfig private config;
    ProposalInfo private proposal;

    // ============ EVENTS ============
    
    event UpgradeProposed(
        bytes32 indexed proposalId,
        address indexed proxy,
        address indexed newImplementation,
        uint256 executionTime
    );

    event ProposalGenerated(
        bytes32 indexed proposalId,
        address target,
        bytes data,
        string description
    );

    // ============ MAIN FUNCTION ============
    
    /**
     * @dev Main function to propose an upgrade
     */
    function run() external {
        // Load configuration
        _loadConfiguration();
        
        // Validate configuration  
        _validateConfiguration();
        
        // Generate proposal data
        _generateProposal();
        
        // Execute proposal (queue in timelock)
        uint256 proposerPrivateKey = vm.envUint("PROPOSER_PRIVATE_KEY");
        vm.startBroadcast(proposerPrivateKey);
        
        _submitProposal();
        
        vm.stopBroadcast();
        
        // Output proposal summary
        _outputProposalSummary();
    }

    // ============ CONFIGURATION ============
    
    /**
     * @dev Loads upgrade configuration from environment variables
     */
    function _loadConfiguration() internal {
        config.timelock = vm.envAddress("TIMELOCK_ADDRESS");
        config.proxyAdmin = vm.envAddress("PROXY_ADMIN_ADDRESS");
        config.proxy = vm.envAddress("PROXY_ADDRESS");
        config.newImplementation = vm.envAddress("NEW_IMPLEMENTATION_ADDRESS");
        
        // Optional parameters
        string memory callDataHex = vm.envOr("UPGRADE_CALLDATA", string(""));
        config.upgradeCalldata = bytes(callDataHex);
        config.value = vm.envOr("UPGRADE_VALUE", uint256(0));
        
        // Generate salt from timestamp if not provided
        string memory saltStr = vm.envOr("PROPOSAL_SALT", string(""));
        if (bytes(saltStr).length == 0) {
            config.salt = keccak256(abi.encodePacked(block.timestamp, msg.sender));
        } else {
            config.salt = keccak256(bytes(saltStr));
        }
        
        config.description = vm.envOr("UPGRADE_DESCRIPTION", string("Contract upgrade"));
    }

    /**
     * @dev Validates the upgrade configuration
     */
    function _validateConfiguration() internal view {
        require(config.timelock != address(0), "Timelock address required");
        require(config.proxyAdmin != address(0), "ProxyAdmin address required");
        require(config.proxy != address(0), "Proxy address required");
        require(config.newImplementation != address(0), "New implementation address required");
        
        // Verify ProxyAdmin ownership
        ProxyAdmin proxyAdmin = ProxyAdmin(config.proxyAdmin);
        require(proxyAdmin.owner() == config.timelock, "ProxyAdmin not owned by timelock");
        
        // Verify timelock delay
        TimelockController timelock = TimelockController(payable(config.timelock));
        require(timelock.getMinDelay() > 0, "Invalid timelock delay");

        console.log("Upgrade configuration validated");
        console.log("Timelock:", config.timelock);
        console.log("ProxyAdmin:", config.proxyAdmin);
        console.log("Proxy:", config.proxy);
        console.log("New Implementation:", config.newImplementation);
    }

    // ============ PROPOSAL GENERATION ============
    
    /**
     * @dev Generates the upgrade proposal data
     */
    function _generateProposal() internal {
        console.log("Generating upgrade proposal...");
        
        // Determine upgrade method based on calldata
        bytes memory upgradeCall;
        if (config.upgradeCalldata.length > 0) {
            // Use upgradeToAndCall if additional calldata provided
            upgradeCall = abi.encodeWithSelector(
                ProxyAdmin.upgradeAndCall.selector,
                ITransparentUpgradeableProxy(config.proxy),
                config.newImplementation,
                config.upgradeCalldata
            );
        } else {
            // Use simple upgrade (OpenZeppelin v5 uses upgradeAndCall)
            upgradeCall = abi.encodeWithSelector(
                ProxyAdmin.upgradeAndCall.selector,
                ITransparentUpgradeableProxy(config.proxy),
                config.newImplementation,
                bytes("") // Empty data for simple upgrade
            );
        }

        // Set up proposal info
        proposal.target = config.proxyAdmin;
        proposal.value = config.value;
        proposal.data = upgradeCall;
        proposal.predecessor = bytes32(0); // No predecessor by default
        proposal.salt = config.salt;
        
        // Get timelock delay
        TimelockController timelock = TimelockController(payable(config.timelock));
        proposal.delay = timelock.getMinDelay();
        proposal.executionTime = block.timestamp + proposal.delay;
        
        // Calculate proposal ID
        proposal.id = timelock.hashOperation(
            proposal.target,
            proposal.value,
            proposal.data,
            proposal.predecessor,
            proposal.salt
        );

        console.log("Proposal generated:");
        console.log("ID:", vm.toString(proposal.id));
        console.log("Execution time:", proposal.executionTime);
        
        emit ProposalGenerated(proposal.id, proposal.target, proposal.data, config.description);
    }

    // ============ PROPOSAL SUBMISSION ============
    
    /**
     * @dev Submits the proposal to the timelock
     */
    function _submitProposal() internal {
        console.log("Submitting proposal to timelock...");
        
        TimelockController timelock = TimelockController(payable(config.timelock));
        
        // Check if proposal already exists
        if (timelock.isOperationPending(proposal.id)) {
            console.log("Proposal already exists and is pending");
            return;
        }
        
        if (timelock.isOperationDone(proposal.id)) {
            console.log("Proposal already executed");
            return;
        }

        // Schedule the operation
        timelock.schedule(
            proposal.target,
            proposal.value,
            proposal.data,
            proposal.predecessor,
            proposal.salt,
            proposal.delay
        );

        console.log("Proposal submitted successfully");
        console.log("Proposal ID:", vm.toString(proposal.id));
        console.log("Ready for execution at:", proposal.executionTime);
        
        emit UpgradeProposed(
            proposal.id,
            config.proxy,
            config.newImplementation,
            proposal.executionTime
        );
    }

    // ============ OUTPUT FUNCTIONS ============
    
    /**
     * @dev Outputs comprehensive proposal summary
     */
    function _outputProposalSummary() internal view {
        console.log("\n=== UPGRADE PROPOSAL SUMMARY ===");
        console.log("Network:", block.chainid);
        console.log("Proposer:", msg.sender);
        console.log("Timestamp:", block.timestamp);
        
        console.log("\n--- Proposal Details ---");
        console.log("Proposal ID:", vm.toString(proposal.id));
        console.log("Target (ProxyAdmin):", proposal.target);
        console.log("Proxy Contract:", config.proxy);
        console.log("Current Implementation:", _getCurrentImplementation());
        console.log("New Implementation:", config.newImplementation);
        
        console.log("\n--- Timing ---");
        console.log("Delay Period:", proposal.delay, "seconds");
        console.log("Execution Time:", proposal.executionTime);
        console.log("Time Until Execution:", proposal.executionTime - block.timestamp, "seconds");
        
        console.log("\n--- Upgrade Details ---");
        console.log("Description:", config.description);
        console.log("Has Additional Calldata:", config.upgradeCalldata.length > 0 ? "Yes" : "No");
        console.log("ETH Value:", config.value);
        
        console.log("\n--- Execution Data ---");
        console.log("Salt:", vm.toString(proposal.salt));
        console.log("Calldata Length:", proposal.data.length, "bytes");
        
        console.log("\n--- Next Steps ---");
        console.log("1. Wait for delay period to expire");
        console.log("2. Execute proposal using ExecuteUpgrade.s.sol");
        console.log("3. Verify upgrade was successful");
        console.log("4. Run post-upgrade tests");
        
        console.log("\n--- Monitoring ---");
        console.log("Track proposal status at timelock address:", config.timelock);
        console.log("Monitor for CallScheduled and CallExecuted events");
    }

    // ============ UTILITY FUNCTIONS ============
    
    /**
     * @dev Gets the current implementation address
     */
    function _getCurrentImplementation() internal view returns (address) {
        // OpenZeppelin v5 removed getProxyImplementation, use low-level staticcall
        (bool success, bytes memory data) = config.proxy.staticcall(
            abi.encodeWithSignature("implementation()")
        );
        if (success && data.length >= 32) {
            return abi.decode(data, (address));
        }
        return address(0);
    }

    /**
     * @dev Generates upgrade calldata for upgradeToAndCall
     * @param selector Function selector to call on new implementation
     * @param params ABI-encoded parameters
     */
    function generateUpgradeCalldata(
        bytes4 selector,
        bytes memory params
    ) external pure returns (bytes memory) {
        return abi.encodePacked(selector, params);
    }

    /**
     * @dev Calculates proposal ID for given parameters
     */
    function calculateProposalId(
        address target,
        uint256 value,
        bytes calldata data,
        bytes32 predecessor,
        bytes32 salt
    ) external pure returns (bytes32) {
        return keccak256(abi.encode(target, value, data, predecessor, salt));
    }

    /**
     * @dev Returns current proposal info (for testing)
     */
    function getProposalInfo() external view returns (ProposalInfo memory) {
        return proposal;
    }

    /**
     * @dev Returns current upgrade config (for testing)
     */
    function getUpgradeConfig() external view returns (UpgradeConfig memory) {
        return config;
    }

    /**
     * @dev Checks if a proposal is ready for execution
     */
    function isProposalReady(bytes32 proposalId) external view returns (bool) {
        TimelockController timelock = TimelockController(payable(config.timelock));
        return timelock.isOperationReady(proposalId);
    }

    /**
     * @dev Gets the timestamp when a proposal can be executed
     */
    function getProposalTimestamp(bytes32 proposalId) external view returns (uint256) {
        TimelockController timelock = TimelockController(payable(config.timelock));
        return timelock.getTimestamp(proposalId);
    }
}