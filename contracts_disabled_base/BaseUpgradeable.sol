// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {Initializable} from "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import {AccessControlUpgradeable} from "@openzeppelin/contracts-upgradeable/access/AccessControlUpgradeable.sol";
import {PausableUpgradeable} from "@openzeppelin/contracts-upgradeable/utils/PausableUpgradeable.sol";
import {ReentrancyGuardUpgradeable} from "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardUpgradeable.sol";
import {NamespacedStorage} from "./NamespacedStorage.sol";

/**
 * @title BaseUpgradeable
 * @dev Abstract base contract for all upgradeable implementations in the system
 * @notice This contract provides essential security features, access control, and
 *         upgrade mechanisms following OpenZeppelin v5.x patterns and ERC-7201 storage
 * @custom:security-contact security@yourprotocol.com
 * @custom:oz-upgrades-from contracts/base/BaseUpgradeable.sol
 */
abstract contract BaseUpgradeable is
    Initializable,
    AccessControlUpgradeable,
    PausableUpgradeable,
    ReentrancyGuardUpgradeable
{
    using NamespacedStorage for NamespacedStorage.MyProjectStorage;
    using NamespacedStorage for NamespacedStorage.GovernanceStorage;
    using NamespacedStorage for NamespacedStorage.UpgradeStorage;

    // ============ ROLES ============
    
    /// @dev Role for pausing/unpausing the contract (Pause Guardian)
    bytes32 public constant PAUSER_ROLE = keccak256("PAUSER_ROLE");
    
    /// @dev Role for executing upgrades (TimelockController)
    bytes32 public constant UPGRADER_ROLE = keccak256("UPGRADER_ROLE");
    
    /// @dev Role for emergency actions (Emergency Admin)
    bytes32 public constant EMERGENCY_ROLE = keccak256("EMERGENCY_ROLE");
    
    /// @dev Role for managing feature flags and configurations
    bytes32 public constant CONFIG_ROLE = keccak256("CONFIG_ROLE");

    // ============ CONSTANTS ============
    
    /// @dev Maximum time delay for upgrades (7 days)
    uint256 public constant MAX_UPGRADE_DELAY = 7 days;
    
    /// @dev Minimum time delay for upgrades (1 hour)
    uint256 public constant MIN_UPGRADE_DELAY = 1 hours;
    
    /// @dev Contract version namespace for ERC-7201
    bytes32 private constant VERSION_NAMESPACE = keccak256("version.namespace");

    // ============ EVENTS ============
    
    /// @notice Emitted when the contract is initialized
    event ContractInitialized(uint256 version, address initializer);
    
    /// @notice Emitted when an emergency action is executed
    event EmergencyActionExecuted(bytes32 indexed action, address indexed executor, uint256 timestamp);
    
    /// @notice Emitted when a feature flag is updated
    event FeatureFlagUpdated(bytes32 indexed flag, bool enabled, address indexed updater);
    
    /// @notice Emitted when configuration is updated
    event ConfigurationUpdated(bytes32 indexed key, uint256 value, address indexed updater);
    
    /// @notice Emitted when an authorized address is updated
    event AuthorizationUpdated(address indexed account, bool authorized, address indexed updater);

    // ============ ERRORS ============
    
    /// @dev Thrown when trying to initialize with invalid parameters (custom error)
    error InvalidInitializationReason(string reason);
    
    /// @dev Thrown when upgrade delay is invalid
    error InvalidUpgradeDelay(uint256 delay);
    
    /// @dev Thrown when emergency action is invalid
    error InvalidEmergencyAction(bytes32 action);
    
    /// @dev Thrown when feature flag operation is invalid
    error InvalidFeatureFlag(bytes32 flag);

    // ============ MODIFIERS ============
    
    /**
     * @dev Modifier to check if a feature is enabled
     * @param flag The feature flag to check
     */
    modifier whenFeatureEnabled(bytes32 flag) {
        NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();
        require($.featureFlags[flag], "Feature disabled");
        _;
    }

    /**
     * @dev Modifier to check if an address is authorized
     * @param account The address to check
     */
    modifier onlyAuthorized(address account) {
        NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();
        require($.authorized[account], "Unauthorized");
        _;
    }

    /**
     * @dev Modifier to ensure function can only be called during emergency
     */
    modifier onlyInEmergency() {
        NamespacedStorage.GovernanceStorage storage $ = NamespacedStorage.getGovernanceStorage();
        require($.emergencyActions[keccak256("emergency.active")] > 0, "Not in emergency");
        _;
    }

    // ============ INITIALIZATION ============

    /**
     * @dev Initializes the base contract with essential security features
     * @param initialAdmin The initial admin address (should be TimelockController)
     * @param pauseGuardian The pause guardian address
     * @param emergencyAdmin The emergency admin address
     */
    function __BaseUpgradeable_init(
        address initialAdmin,
        address pauseGuardian,
        address emergencyAdmin
    ) internal onlyInitializing {
        __AccessControl_init();
        __Pausable_init();
        __ReentrancyGuard_init();
        
        __BaseUpgradeable_init_unchained(initialAdmin, pauseGuardian, emergencyAdmin);
    }

    /**
     * @dev Internal unchained initialization function
     */
    function __BaseUpgradeable_init_unchained(
        address initialAdmin,
        address pauseGuardian,
        address emergencyAdmin
    ) internal onlyInitializing {
        // Validate initialization parameters
        if (initialAdmin == address(0) || pauseGuardian == address(0) || emergencyAdmin == address(0)) {
            revert InvalidInitializationReason("Zero address provided");
        }

        // Set up access control
        _grantRole(DEFAULT_ADMIN_ROLE, initialAdmin);
        _grantRole(PAUSER_ROLE, pauseGuardian);
        _grantRole(EMERGENCY_ROLE, emergencyAdmin);
        _grantRole(UPGRADER_ROLE, initialAdmin);
        _grantRole(CONFIG_ROLE, initialAdmin);

        // Initialize storage
        NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();
        $.version = 1;
        $.initialized = true;
        $.emergencyAdmin = emergencyAdmin;
        $.paused = false;
        $.lastUpgradeTime = block.timestamp;

        // Initialize governance storage
        NamespacedStorage.GovernanceStorage storage gov = NamespacedStorage.getGovernanceStorage();
        gov.pauseGuardian = pauseGuardian;
        gov.emergencyDelay = MIN_UPGRADE_DELAY;

        // Initialize namespace
        NamespacedStorage.initializeNamespace(VERSION_NAMESPACE);

        emit ContractInitialized(1, msg.sender);
    }

    // ============ PAUSE FUNCTIONALITY ============

    /**
     * @dev Pauses the contract (only PAUSER_ROLE)
     * @notice Can be called immediately by Pause Guardian for emergency response
     */
    function pause() external onlyRole(PAUSER_ROLE) {
        _pause();
    }

    /**
     * @dev Unpauses the contract (only PAUSER_ROLE)
     */
    function unpause() external onlyRole(PAUSER_ROLE) {
        _unpause();
    }

    // ============ EMERGENCY FUNCTIONS ============

    /**
     * @dev Activates emergency mode (only EMERGENCY_ROLE)
     * @param duration Duration of emergency mode in seconds
     */
    function activateEmergency(uint256 duration) external onlyRole(EMERGENCY_ROLE) {
        NamespacedStorage.GovernanceStorage storage $ = NamespacedStorage.getGovernanceStorage();
        bytes32 emergencyKey = keccak256("emergency.active");
        $.emergencyActions[emergencyKey] = block.timestamp + duration;
        
        _pause(); // Automatically pause during emergency
        emit EmergencyActionExecuted(emergencyKey, msg.sender, block.timestamp);
    }

    /**
     * @dev Deactivates emergency mode (only EMERGENCY_ROLE)
     */
    function deactivateEmergency() external onlyRole(EMERGENCY_ROLE) {
        NamespacedStorage.GovernanceStorage storage $ = NamespacedStorage.getGovernanceStorage();
        bytes32 emergencyKey = keccak256("emergency.active");
        delete $.emergencyActions[emergencyKey];
        
        _unpause(); // Resume normal operations
        emit EmergencyActionExecuted(emergencyKey, msg.sender, block.timestamp);
    }

    // ============ FEATURE FLAG MANAGEMENT ============

    /**
     * @dev Enables or disables a feature flag (only CONFIG_ROLE)
     * @param flag The feature flag identifier
     * @param enabled Whether the feature should be enabled
     */
    function setFeatureFlag(bytes32 flag, bool enabled) external onlyRole(CONFIG_ROLE) {
        NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();
        $.featureFlags[flag] = enabled;
        emit FeatureFlagUpdated(flag, enabled, msg.sender);
    }

    /**
     * @dev Checks if a feature flag is enabled
     * @param flag The feature flag identifier
     * @return enabled Whether the feature is enabled
     */
    function isFeatureEnabled(bytes32 flag) external view returns (bool enabled) {
        NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();
        return $.featureFlags[flag];
    }

    // ============ CONFIGURATION MANAGEMENT ============

    /**
     * @dev Sets a configuration parameter (only CONFIG_ROLE)
     * @param key The configuration key
     * @param value The configuration value
     */
    function setConfiguration(bytes32 key, uint256 value) external onlyRole(CONFIG_ROLE) {
        _setConfiguration(key, value);
    }
    
    /**
     * @dev Internal function to set configuration
     * @param key The configuration key
     * @param value The configuration value
     */
    function _setConfiguration(bytes32 key, uint256 value) internal {
        NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();
        $.configurations[key] = value;
        emit ConfigurationUpdated(key, value, msg.sender);
    }

    /**
     * @dev Gets a configuration parameter
     * @param key The configuration key
     * @return value The configuration value
     */
    function getConfiguration(bytes32 key) external view virtual returns (uint256 value) {
        NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();
        return $.configurations[key];
    }

    // ============ AUTHORIZATION MANAGEMENT ============

    /**
     * @dev Sets authorization status for an address (only DEFAULT_ADMIN_ROLE)
     * @param account The address to authorize/deauthorize
     * @param authorized Whether the address should be authorized
     */
    function setAuthorization(address account, bool authorized) external onlyRole(DEFAULT_ADMIN_ROLE) {
        NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();
        $.authorized[account] = authorized;
        emit AuthorizationUpdated(account, authorized, msg.sender);
    }

    /**
     * @dev Checks if an address is authorized
     * @param account The address to check
     * @return authorized Whether the address is authorized
     */
    function isAuthorized(address account) external view returns (bool authorized) {
        NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();
        return $.authorized[account];
    }

    // ============ UPGRADE FUNCTIONALITY ============

    /**
     * @dev Records a valid implementation for future upgrades (only DEFAULT_ADMIN_ROLE)
     * @param implementation The implementation address
     * @param storageHash The storage layout hash for validation
     * @notice In transparent proxy pattern, upgrades are handled by ProxyAdmin
     */
    function recordValidImplementation(
        address implementation,
        bytes32 storageHash
    ) external onlyRole(DEFAULT_ADMIN_ROLE) {
        NamespacedStorage.recordImplementation(implementation, storageHash);
    }

    // ============ VIEW FUNCTIONS ============

    /**
     * @dev Returns the current contract version
     */
    function getVersion() external view virtual returns (uint256) {
        NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();
        return $.version;
    }


    /**
     * @dev Returns the timestamp of the last upgrade
     */
    function getLastUpgradeTime() external view returns (uint256) {
        NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();
        return $.lastUpgradeTime;
    }

    /**
     * @dev Returns whether emergency mode is active
     */
    function isEmergencyActive() external view returns (bool) {
        NamespacedStorage.GovernanceStorage storage $ = NamespacedStorage.getGovernanceStorage();
        uint256 emergencyEnd = $.emergencyActions[keccak256("emergency.active")];
        return emergencyEnd > 0 && block.timestamp < emergencyEnd;
    }

    /**
     * @dev Returns the total token supply
     */
    function totalSupply() external view virtual returns (uint256) {
        NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();
        return $.totalSupply;
    }

    /**
     * @dev Mints tokens to an account (only DEFAULT_ADMIN_ROLE)
     * @param to The address to mint tokens to
     * @param amount The amount of tokens to mint
     */
    function mint(address to, uint256 amount) external onlyRole(DEFAULT_ADMIN_ROLE) {
        NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();
        $.balances[to] += amount;
        $.totalSupply += amount;

        _beforeTokenTransfer(address(0), to, amount);
        _afterTokenTransfer(address(0), to, amount);
    }

    /**
     * @dev Burns tokens from an account
     * @param from The address to burn tokens from
     * @param amount The amount of tokens to burn
     */
    function burn(address from, uint256 amount) external {
        NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();
        require($.balances[from] >= amount, "Insufficient balance");

        $.balances[from] -= amount;
        $.totalSupply -= amount;

        _beforeTokenTransfer(from, address(0), amount);
        _afterTokenTransfer(from, address(0), amount);
    }

    /**
     * @dev Transfers tokens from one address to another
     * @param from The address to transfer from
     * @param to The address to transfer to
     * @param amount The amount of tokens to transfer
     */
    function transfer(address from, address to, uint256 amount) external {
        NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();
        require($.balances[from] >= amount, "Insufficient balance");
        require(to != address(0), "Cannot transfer to zero address");

        $.balances[from] -= amount;
        $.balances[to] += amount;

        _beforeTokenTransfer(from, to, amount);
        _afterTokenTransfer(from, to, amount);
    }

    /**
     * @dev Approves an address to spend tokens on behalf of the caller
     * @param spender The address that will spend the tokens
     * @param amount The amount of tokens to approve
     */
    function approve(address spender, uint256 amount) external {
        NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();
        $.allowances[msg.sender][spender] = amount;
    }

    /**
     * @dev Returns the balance of an account
     * @param account The account address
     * @return The account balance
     */
    function balanceOf(address account) external view virtual returns (uint256) {
        NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();
        return $.balances[account];
    }

    /**
     * @dev Returns the allowance of an owner for a spender
     * @param owner The address that owns the tokens
     * @param spender The address that can spend the tokens
     * @return The allowance amount
     */
    function allowance(address owner, address spender) external view virtual returns (uint256) {
        NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();
        return $.allowances[owner][spender];
    }

    /**
     * @dev Returns the current implementation address
     * @return The implementation address
     */
    function getCurrentImplementation() external view returns (address) {
        return address(this);
    }

    // ============ INTERNAL FUNCTIONS ============

    /**
     * @dev Internal function to increment version during upgrades
     */
    function _incrementVersion() internal {
        NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();
        $.version++;
    }

    /**
     * @dev Hook called before any token transfer (can be overridden by implementations)
     */
    function _beforeTokenTransfer(address from, address to, uint256 amount) internal virtual whenNotPaused {}

    /**
     * @dev Hook called after any token transfer (can be overridden by implementations)
     */
    function _afterTokenTransfer(address from, address to, uint256 amount) internal virtual {}

    // ============ OVERRIDES ============
    
    // Note: For TransparentUpgradeableProxy pattern, upgrades are handled by ProxyAdmin
    // The implementation contract does not control upgrade authorization

    /**
     * @dev This empty reserved space is put in place to allow future versions to add new
     * variables without shifting down storage in the inheritance chain.
     */
    uint256[50] private __gap;
}