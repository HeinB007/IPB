// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

/**
 * @title NamespacedStorage
 * @dev Library implementing ERC-7201 namespaced storage for upgradeable contracts
 * @notice This library provides secure storage patterns that prevent storage collisions
 *         during contract upgrades by using deterministic storage slots based on
 *         namespace identifiers.
 * @custom:security-contact security@yourprotocol.com
 */
library NamespacedStorage {
    /// @notice Emitted when a storage namespace is initialized
    event NamespaceInitialized(bytes32 indexed namespace, address indexed initializer);

    /// @notice Emitted when storage data is updated
    event StorageUpdated(bytes32 indexed namespace, bytes32 indexed key, bytes32 value);

    /// @dev Custom errors for gas-efficient error handling
    error NamespaceAlreadyInitialized(bytes32 namespace);
    error NamespaceNotInitialized(bytes32 namespace);
    error UnauthorizedStorageAccess(address caller);

    /**
     * @dev Core storage structure for the main contract logic
     * @custom:storage-location erc7201:example.storage.MyProject
     */
    struct MyProjectStorage {
        // Core contract state
        uint256 version;                    // Current contract version
        bool initialized;                   // Initialization status
        mapping(address => bool) authorized; // Authorized addresses
        
        // Business logic state
        uint256 totalSupply;               // Example: token total supply
        mapping(address => uint256) balances; // Example: user balances
        mapping(address => mapping(address => uint256)) allowances; // Example: approvals
        
        // Feature flags and configurations
        mapping(bytes32 => bool) featureFlags;     // Feature toggle system
        mapping(bytes32 => uint256) configurations; // Configuration parameters
        
        // Emergency and governance state
        address emergencyAdmin;            // Emergency pause authority
        bool paused;                      // Global pause state
        uint256 lastUpgradeTime;          // Timestamp of last upgrade
        
        // Reserved slots for future use
        mapping(bytes32 => bytes32) reserved; // Reserved for future expansion
    }

    /**
     * @dev Governance-related storage structure
     * @custom:storage-location erc7201:example.storage.Governance
     */
    struct GovernanceStorage {
        // Timelock and proposal management
        mapping(bytes32 => uint256) proposalExecutionTimes; // Proposal execution timestamps
        mapping(bytes32 => bool) executedProposals;        // Executed proposal tracking
        mapping(address => uint256) votingPower;           // Voting power per address
        
        // Multisig and admin management
        address[] signers;                 // Current multisig signers
        uint256 requiredSignatures;       // Required signature threshold
        mapping(bytes32 => mapping(address => bool)) signatures; // Proposal signatures
        
        // Emergency governance
        address pauseGuardian;             // Emergency pause guardian
        uint256 emergencyDelay;            // Emergency action delay
        mapping(bytes32 => uint256) emergencyActions; // Emergency action timestamps
    }

    /**
     * @dev Upgrade-specific storage structure
     * @custom:storage-location erc7201:example.storage.Upgrades
     */
    struct UpgradeStorage {
        // Implementation management
        address currentImplementation;      // Current implementation address
        address pendingImplementation;     // Pending implementation (if any)
        mapping(address => bytes32) implementationHashes; // Implementation code hashes
        
        // Upgrade history and validation
        uint256[] upgradeTimestamps;       // Historical upgrade timestamps
        mapping(uint256 => address) upgradeHistory; // Version -> implementation mapping
        mapping(address => bool) validImplementations; // Whitelist of valid implementations
        
        // Storage layout validation
        bytes32 currentStorageHash;        // Hash of current storage layout
        mapping(uint256 => bytes32) storageHashes; // Version -> storage layout hash
    }

    // ERC-7201 storage slot calculation constants
    // Precomputed ERC-7201 storage slots based on namespace strings
    bytes32 private constant MY_PROJECT_STORAGE_LOCATION = 
        keccak256(abi.encode(uint256(keccak256("example.storage.MyProject")) - 1)) & ~bytes32(uint256(0xff));

    bytes32 private constant GOVERNANCE_STORAGE_LOCATION =
        keccak256(abi.encode(uint256(keccak256("example.storage.Governance")) - 1)) & ~bytes32(uint256(0xff));

    bytes32 private constant UPGRADES_STORAGE_LOCATION =
        keccak256(abi.encode(uint256(keccak256("example.storage.Upgrades")) - 1)) & ~bytes32(uint256(0xff));

    /**
     * @dev Returns the MyProject storage struct from its ERC-7201 storage slot
     * @return $ The storage struct reference
     */
    function getMyProjectStorage() internal pure returns (MyProjectStorage storage $) {
        bytes32 slot = MY_PROJECT_STORAGE_LOCATION;
        assembly {
            $.slot := slot
        }
    }

    /**
     * @dev Returns the Governance storage struct from its ERC-7201 storage slot
     * @return $ The storage struct reference
     */
    function getGovernanceStorage() internal pure returns (GovernanceStorage storage $) {
        bytes32 slot = GOVERNANCE_STORAGE_LOCATION;
        assembly {
            $.slot := slot
        }
    }

    /**
     * @dev Returns the Upgrades storage struct from its ERC-7201 storage slot
     * @return $ The storage struct reference
     */
    function getUpgradeStorage() internal pure returns (UpgradeStorage storage $) {
        bytes32 slot = UPGRADES_STORAGE_LOCATION;
        assembly {
            $.slot := slot
        }
    }

    /**
     * @dev Initializes a storage namespace to prevent accidental reinitializations
     * @param namespace The namespace identifier
     */
    function initializeNamespace(bytes32 namespace) internal {
        MyProjectStorage storage $ = getMyProjectStorage();
        if ($.reserved[namespace] != 0) {
            revert NamespaceAlreadyInitialized(namespace);
        }
        $.reserved[namespace] = bytes32(uint256(1)); // Mark as initialized
        emit NamespaceInitialized(namespace, msg.sender);
    }

    /**
     * @dev Checks if a namespace has been initialized
     * @param namespace The namespace identifier
     * @return initialized True if the namespace is initialized
     */
    function isNamespaceInitialized(bytes32 namespace) internal view returns (bool initialized) {
        MyProjectStorage storage $ = getMyProjectStorage();
        return $.reserved[namespace] != 0;
    }

    /**
     * @dev Validates storage layout hash for upgrade safety
     * @param newImplementation The new implementation address
     * @param expectedHash The expected storage layout hash
     * @return valid True if the storage layout is compatible
     */
    function validateStorageLayout(
        address newImplementation,
        bytes32 expectedHash
    ) internal view returns (bool valid) {
        UpgradeStorage storage $ = getUpgradeStorage();
        return $.implementationHashes[newImplementation] == expectedHash;
    }

    /**
     * @dev Records an implementation with its storage layout hash
     * @param implementation The implementation address
     * @param storageHash The storage layout hash
     */
    function recordImplementation(address implementation, bytes32 storageHash) internal {
        UpgradeStorage storage $ = getUpgradeStorage();
        $.implementationHashes[implementation] = storageHash;
        $.validImplementations[implementation] = true;
        emit StorageUpdated(UPGRADES_STORAGE_LOCATION, bytes32(uint256(uint160(implementation))), storageHash);
    }

    /**
     * @dev Calculates ERC-7201 storage slot for a given namespace
     * @param namespace The namespace string
     * @return slot The calculated storage slot
     */
    function calculateStorageSlot(string memory namespace) internal pure returns (bytes32 slot) {
        return keccak256(abi.encode(uint256(keccak256(bytes(namespace))) - 1)) & ~bytes32(uint256(0xff));
    }

    /**
     * @dev Generic setter for reserved storage slots (admin only)
     * @param key The storage key
     * @param value The storage value
     */
    function setReservedStorage(bytes32 key, bytes32 value) internal {
        MyProjectStorage storage $ = getMyProjectStorage();
        $.reserved[key] = value;
        emit StorageUpdated(MY_PROJECT_STORAGE_LOCATION, key, value);
    }

    /**
     * @dev Generic getter for reserved storage slots
     * @param key The storage key
     * @return value The storage value
     */
    function getReservedStorage(bytes32 key) internal view returns (bytes32 value) {
        MyProjectStorage storage $ = getMyProjectStorage();
        return $.reserved[key];
    }
}