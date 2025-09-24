// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {BaseUpgradeable} from "../contracts_disabled_base/BaseUpgradeable.sol";
import {NamespacedStorage} from "../contracts_disabled_base/NamespacedStorage.sol";

/**
 * @title MyProjectV1
 * @dev Version 1 implementation template for the upgradeable contract system
 * @notice This contract serves as a minimal template demonstrating
 *         proper initialization patterns and upgrade safety
 * @custom:security-contact security@yourprotocol.com
 * @custom:oz-upgrades-from BaseUpgradeable
 */
contract MyProjectV1 is BaseUpgradeable {
    using NamespacedStorage for NamespacedStorage.MyProjectStorage;

    // ============ CONSTANTS ============

    /// @dev Version identifier for this implementation
    uint256 public constant VERSION = 1;


    // ============ CONSTRUCTOR ============

    /**
     * @dev Constructor that disables initializers for implementation contract
     * @notice This prevents the implementation contract from being initialized directly
     */
    constructor() {
        _disableInitializers();
    }

    // ============ INITIALIZATION ============

    /**
     * @dev Initializes the V1 contract with essential parameters
     * @param initialAdmin The initial admin address (TimelockController)
     * @param pauseGuardian The pause guardian address
     * @param emergencyAdmin The emergency admin address
     * @param initialSupply The initial token supply to mint
     * @notice This function can only be called once during proxy deployment
     */
    function initialize(
        address initialAdmin,
        address pauseGuardian,
        address emergencyAdmin,
        uint256 initialSupply
    ) external initializer {
        // Validate initialization parameters
        require(initialAdmin != address(0), "Invalid admin");
        require(pauseGuardian != address(0), "Invalid pause guardian");
        require(emergencyAdmin != address(0), "Invalid emergency admin");

        // Initialize base contract
        __BaseUpgradeable_init(initialAdmin, pauseGuardian, emergencyAdmin);

        // Initialize V1 specific storage
        NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();
        $.version = VERSION;

        // Mint initial supply to admin
        if (initialSupply > 0) {
            $.balances[initialAdmin] = initialSupply;
            $.totalSupply = initialSupply;
        }

        // Record this implementation
        NamespacedStorage.recordImplementation(
            address(this),
            keccak256(abi.encodePacked("MyProjectV1.storage.layout"))
        );

        emit ContractInitialized(VERSION, msg.sender);
    }

    // ============ VIEW FUNCTIONS ============

    /**
     * @dev Returns the implementation version
     */
    function getImplementationVersion() external pure virtual returns (uint256) {
        return VERSION;
    }

    // ============ UPGRADE HOOKS ============

    /**
     * @dev Hook called before contract upgrade
     * @notice Override in child contracts for custom upgrade logic
     */
    function _beforeUpgrade() internal virtual {
        // Implementation-specific pre-upgrade logic
    }

    /**
     * @dev Hook called after contract upgrade
     * @notice Override in child contracts for custom upgrade logic
     */
    function _afterUpgrade() internal virtual {
        // Implementation-specific post-upgrade logic
        emit ContractInitialized(VERSION, msg.sender);
    }
}