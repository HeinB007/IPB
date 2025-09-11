// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {Script, console} from "forge-std/Script.sol";
import {TimelockController} from "@openzeppelin/contracts/governance/TimelockController.sol";
import {ProxyAdmin} from "@openzeppelin/contracts/proxy/transparent/ProxyAdmin.sol";
import {ITransparentUpgradeableProxy} from "@openzeppelin/contracts/proxy/transparent/TransparentUpgradeableProxy.sol";

/**
 * @title ExecuteUpgrade
 * @dev Script to execute previously proposed and queued upgrades
 * @notice This script executes upgrade proposals after the timelock delay has passed
 *         and performs comprehensive post-upgrade verification
 * @custom:security-contact security@yourprotocol.com
 */
contract ExecuteUpgrade is Script {
    // ============ EXECUTION CONFIGURATION ============
    
    struct ExecutionConfig {
        address timelock;           // TimelockController address
        address proxyAdmin;         // ProxyAdmin address
        address proxy;              // TransparentUpgradeableProxy address
        bytes32 proposalId;         // Proposal ID to execute
        address target;             // Target contract (ProxyAdmin)
        uint256 value;              // ETH value
        bytes data;                 // Function calldata
        bytes32 predecessor;        // Previous proposal dependency
        bytes32 salt;               // Proposal salt
    }

    struct UpgradeResult {
        bool success;               // Execution success
        address oldImplementation;  // Previous implementation
        address newImplementation;  // New implementation
        uint256 executionTime;      // Actual execution timestamp
        bytes returnData;           // Execution return data
        uint256 gasUsed;            // Gas consumed
    }

    // ============ STATE VARIABLES ============
    
    ExecutionConfig private config;
    UpgradeResult private result;

    // ============ EVENTS ============
    
    event UpgradeExecuted(
        bytes32 indexed proposalId,
        address indexed proxy,
        address oldImplementation,
        address newImplementation,
        uint256 executionTime
    );

    event UpgradeVerified(
        address indexed proxy,
        address indexed implementation,
        uint256 version
    );

    // ============ MAIN FUNCTION ============
    
    /**
     * @dev Main function to execute an upgrade
     */
    function run() external {
        // Load configuration
        _loadConfiguration();
        
        // Validate execution readiness
        _validateExecution();
        
        // Record pre-execution state
        _recordPreExecutionState();
        
        // Execute upgrade
        uint256 executorPrivateKey = vm.envUint("EXECUTOR_PRIVATE_KEY");
        vm.startBroadcast(executorPrivateKey);
        
        _executeUpgrade();
        
        vm.stopBroadcast();
        
        // Verify upgrade success
        _verifyUpgrade();
        
        // Output execution summary
        _outputExecutionSummary();
    }

    // ============ CONFIGURATION ============
    
    /**
     * @dev Loads execution configuration from environment variables
     */
    function _loadConfiguration() internal {
        config.timelock = vm.envAddress("TIMELOCK_ADDRESS");
        config.proxyAdmin = vm.envAddress("PROXY_ADMIN_ADDRESS");
        config.proxy = vm.envAddress("PROXY_ADDRESS");
        
        // Proposal identification
        string memory proposalIdStr = vm.envString("PROPOSAL_ID");
        config.proposalId = bytes32(vm.parseBytes(proposalIdStr));
        
        // Execution parameters (must match proposal)
        config.target = vm.envAddress("PROPOSAL_TARGET");
        config.value = vm.envOr("PROPOSAL_VALUE", uint256(0));
        
        string memory dataStr = vm.envString("PROPOSAL_DATA");
        config.data = vm.parseBytes(dataStr);
        
        string memory predecessorStr = vm.envOr("PROPOSAL_PREDECESSOR", string("0x0000000000000000000000000000000000000000000000000000000000000000"));
        config.predecessor = bytes32(vm.parseBytes(predecessorStr));
        
        string memory saltStr = vm.envString("PROPOSAL_SALT");
        config.salt = bytes32(vm.parseBytes(saltStr));
    }

    /**
     * @dev Validates that the upgrade is ready for execution
     */
    function _validateExecution() internal view {
        require(config.timelock != address(0), "Timelock address required");
        require(config.proposalId != bytes32(0), "Proposal ID required");
        
        TimelockController timelock = TimelockController(payable(config.timelock));
        
        // Verify proposal exists and is ready
        require(timelock.isOperationPending(config.proposalId), "Proposal not pending");
        require(timelock.isOperationReady(config.proposalId), "Proposal not ready for execution");
        require(!timelock.isOperationDone(config.proposalId), "Proposal already executed");
        
        // Verify proposal parameters match
        bytes32 computedId = timelock.hashOperation(
            config.target,
            config.value,
            config.data,
            config.predecessor,
            config.salt
        );
        require(computedId == config.proposalId, "Proposal parameters mismatch");
        
        console.log("Execution validation passed");
        console.log("Proposal ID:", vm.toString(config.proposalId));
        console.log("Ready for execution at:", timelock.getTimestamp(config.proposalId));
    }

    // ============ EXECUTION FUNCTIONS ============
    
    /**
     * @dev Records the state before upgrade execution
     */
    function _recordPreExecutionState() internal {
        console.log("Recording pre-execution state...");
        
        // Get current implementation
        // Get current implementation using low-level call since getProxyImplementation may not be available
        (bool success, bytes memory data) = config.proxy.staticcall(
            abi.encodeWithSignature("implementation()")
        );
        if (success && data.length >= 32) {
            result.oldImplementation = abi.decode(data, (address));
        } else {
            // Fallback: assume we can get it another way or set to zero
            result.oldImplementation = address(0);
        }
        
        console.log("Current implementation:", result.oldImplementation);
    }

    /**
     * @dev Executes the upgrade through the timelock
     */
    function _executeUpgrade() internal {
        console.log("Executing upgrade...");
        
        uint256 gasBefore = gasleft();
        
        TimelockController timelock = TimelockController(payable(config.timelock));
        
        try timelock.execute(
            config.target,
            config.value,
            config.data,
            config.predecessor,
            config.salt
        ) {
            result.success = true;
            result.executionTime = block.timestamp;
            result.gasUsed = gasBefore - gasleft();
            
            console.log("Upgrade executed successfully");
        } catch Error(string memory reason) {
            result.success = false;
            console.log("Upgrade execution failed:", reason);
            revert(string(abi.encodePacked("Execution failed: ", reason)));
        } catch (bytes memory lowLevelData) {
            result.success = false;
            result.returnData = lowLevelData;
            console.log("Upgrade execution failed with low-level error");
            revert("Execution failed with low-level error");
        }
    }

    // ============ VERIFICATION ============
    
    /**
     * @dev Verifies the upgrade was successful
     */
    function _verifyUpgrade() internal {
        console.log("Verifying upgrade...");
        
        // Get new implementation using low-level call
        (bool success, bytes memory data) = config.proxy.staticcall(
            abi.encodeWithSignature("implementation()")
        );
        if (success && data.length >= 32) {
            result.newImplementation = abi.decode(data, (address));
        } else {
            result.newImplementation = address(0);
        }
        
        // Verify implementation changed
        require(
            result.newImplementation != result.oldImplementation,
            "Implementation not updated"
        );
        
        // Verify new implementation is not zero address
        require(result.newImplementation != address(0), "Invalid new implementation");
        
        // Verify proxy is still functional (basic call test)
        (bool versionSuccess,) = config.proxy.call(abi.encodeWithSignature("getVersion()"));
        require(versionSuccess, "Proxy functionality test failed");
        
        console.log("Upgrade verification passed");
        console.log("New implementation:", result.newImplementation);
        
        emit UpgradeExecuted(
            config.proposalId,
            config.proxy,
            result.oldImplementation,
            result.newImplementation,
            result.executionTime
        );
        
        emit UpgradeVerified(
            config.proxy,
            result.newImplementation,
            _getImplementationVersion()
        );
    }

    /**
     * @dev Gets the implementation version from the proxy
     */
    function _getImplementationVersion() internal view returns (uint256) {
        try this.getVersionExternal(config.proxy) returns (uint256 version) {
            return version;
        } catch {
            return 0;
        }
    }

    /**
     * @dev External call to get version (for try/catch)
     */
    function getVersionExternal(address proxy) external view returns (uint256) {
        (bool success, bytes memory data) = proxy.staticcall(
            abi.encodeWithSignature("getImplementationVersion()")
        );
        require(success, "Version call failed");
        return abi.decode(data, (uint256));
    }

    // ============ OUTPUT FUNCTIONS ============
    
    /**
     * @dev Outputs comprehensive execution summary
     */
    function _outputExecutionSummary() internal view {
        console.log("\n=== UPGRADE EXECUTION SUMMARY ===");
        console.log("Network:", block.chainid);
        console.log("Executor:", msg.sender);
        console.log("Execution Time:", result.executionTime);
        
        console.log("\n--- Execution Details ---");
        console.log("Proposal ID:", vm.toString(config.proposalId));
        console.log("Success:", result.success ? "Yes" : "No");
        console.log("Gas Used:", result.gasUsed);
        
        console.log("\n--- Implementation Changes ---");
        console.log("Proxy Contract:", config.proxy);
        console.log("Old Implementation:", result.oldImplementation);
        console.log("New Implementation:", result.newImplementation);
        console.log("Version:", _getImplementationVersion());
        
        console.log("\n--- Verification Status ---");
        console.log("Implementation Updated:", result.newImplementation != result.oldImplementation ? "Yes" : "No");
        console.log("Proxy Functional:", "Yes"); // If we reach here, verification passed
        
        console.log("\n--- Next Steps ---");
        console.log("1. Run comprehensive post-upgrade tests");
        console.log("2. Verify all functionality works as expected");
        console.log("3. Monitor system for any issues");
        console.log("4. Update documentation with new implementation");
        console.log("5. Notify stakeholders of successful upgrade");
        
        if (result.returnData.length > 0) {
            console.log("\n--- Return Data ---");
            console.logBytes(result.returnData);
        }
    }

    // ============ UTILITY FUNCTIONS ============
    
    /**
     * @dev Returns execution result (for testing)
     */
    function getExecutionResult() external view returns (UpgradeResult memory) {
        return result;
    }

    /**
     * @dev Returns execution config (for testing)
     */
    function getExecutionConfig() external view returns (ExecutionConfig memory) {
        return config;
    }

    /**
     * @dev Checks if a proposal exists and is ready for execution
     */
    function checkProposalStatus(
        address timelockAddr,
        bytes32 proposalId
    ) external view returns (string memory status) {
        TimelockController timelock = TimelockController(payable(timelockAddr));
        
        if (!timelock.isOperation(proposalId)) {
            return "NOT_FOUND";
        }
        if (timelock.isOperationDone(proposalId)) {
            return "EXECUTED";
        }
        if (timelock.isOperationReady(proposalId)) {
            return "READY";
        }
        if (timelock.isOperationPending(proposalId)) {
            return "PENDING";
        }
        return "UNKNOWN";
    }

    /**
     * @dev Gets the execution timestamp for a proposal
     */
    function getExecutionTimestamp(
        address timelockAddr,
        bytes32 proposalId
    ) external view returns (uint256) {
        TimelockController timelock = TimelockController(payable(timelockAddr));
        return timelock.getTimestamp(proposalId);
    }

    /**
     * @dev Calculates time remaining until proposal can be executed
     */
    function getTimeUntilExecution(
        address timelockAddr,
        bytes32 proposalId
    ) external view returns (uint256) {
        TimelockController timelock = TimelockController(payable(timelockAddr));
        uint256 executionTime = timelock.getTimestamp(proposalId);
        
        if (executionTime == 0) {
            return type(uint256).max; // Proposal doesn't exist
        }
        
        if (block.timestamp >= executionTime) {
            return 0; // Ready for execution
        }
        
        return executionTime - block.timestamp;
    }

    /**
     * @dev Simulates upgrade execution without actually executing
     */
    function simulateExecution() external view returns (bool success, bytes memory returnData) {
        TimelockController timelock = TimelockController(payable(config.timelock));
        
        // This would require a fork test environment to properly simulate
        // For now, we just verify the proposal is ready
        require(timelock.isOperationReady(config.proposalId), "Proposal not ready");
        
        return (true, "");
    }
}