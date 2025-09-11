// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {MyProjectV1} from "./MyProjectV1.sol";
import {NamespacedStorage} from "../base/NamespacedStorage.sol";

/**
 * @title MyProjectV2
 * @dev Version 2 implementation extending MyProjectV1 with additional functionality
 * @notice This contract demonstrates proper upgrade patterns with state preservation
 *         and new feature additions using reinitializer patterns
 * @custom:security-contact security@yourprotocol.com
 * @custom:oz-upgrades-from MyProjectV1
 */
contract MyProjectV2 is MyProjectV1 {
    using NamespacedStorage for NamespacedStorage.MyProjectStorage;

    // ============ NEW CONSTANTS ============
    
    /// @dev Version identifier for this implementation
    uint256 public constant V2_VERSION = 2;
    
    /// @dev New feature flags for V2
    bytes32 public constant STAKING_ENABLED = keccak256("feature.staking.enabled");
    bytes32 public constant REWARDS_ENABLED = keccak256("feature.rewards.enabled");
    bytes32 public constant GOVERNANCE_ENABLED = keccak256("feature.governance.enabled");

    /// @dev Staking configuration keys
    bytes32 public constant STAKING_REWARD_RATE = keccak256("config.staking.reward.rate");
    bytes32 public constant STAKING_MIN_PERIOD = keccak256("config.staking.min.period");
    bytes32 public constant STAKING_MAX_PERIOD = keccak256("config.staking.max.period");

    // ============ NEW EVENTS ============
    
    /// @notice Emitted when tokens are staked
    event TokensStaked(address indexed staker, uint256 amount, uint256 duration, uint256 stakingId);
    
    /// @notice Emitted when tokens are unstaked
    event TokensUnstaked(address indexed staker, uint256 stakingId, uint256 amount, uint256 rewards);
    
    /// @notice Emitted when rewards are claimed
    event RewardsClaimed(address indexed staker, uint256 amount);

    /// @notice Emitted when tokens are minted
    event TokensMinted(address indexed to, uint256 amount, address indexed minter);

    /// @notice Emitted when V2 is initialized
    event V2Initialized(address initializer, uint256 timestamp);

    // ============ NEW ERRORS ============
    
    /// @dev Thrown when staking duration is invalid
    error InvalidStakingDuration(uint256 duration, uint256 minPeriod, uint256 maxPeriod);
    
    /// @dev Thrown when trying to unstake before period ends
    error StakingPeriodNotEnded(uint256 stakingId, uint256 endTime);
    
    /// @dev Thrown when staking ID doesn't exist or isn't owned by caller
    error InvalidStakingId(uint256 stakingId, address caller);
    
    /// @dev Thrown when insufficient tokens for staking
    error InsufficientStakingBalance(address staker, uint256 requested, uint256 available);

    // ============ STRUCTS ============
    
    struct StakingInfo {
        address staker;         // Staker address
        uint256 amount;         // Staked amount
        uint256 startTime;      // Staking start timestamp
        uint256 duration;       // Staking duration in seconds
        uint256 rewardRate;     // Reward rate at time of staking
        bool claimed;           // Whether rewards have been claimed
    }

    // ============ STORAGE ============
    
    /// @dev Counter for staking IDs
    uint256 private _stakingIdCounter;
    
    /// @dev Mapping of staking ID to staking info
    mapping(uint256 => StakingInfo) private _stakings;
    
    /// @dev Mapping of user to their staking IDs
    mapping(address => uint256[]) private _userStakings;
    
    /// @dev Total amount currently staked
    uint256 private _totalStaked;

    // ============ CONSTRUCTOR ============
    
    /**
     * @dev Constructor that disables initializers for implementation contract
     */
    constructor() {
        _disableInitializers();
    }

    // ============ V2 INITIALIZATION ============
    
    /**
     * @dev Initializes V2 features while preserving V1 state
     * @notice This function uses reinitializer(2) to upgrade from V1 to V2
     */
    function initializeV2() external reinitializer(2) {
        // Initialize V2 storage
        NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();
        $.version = V2_VERSION;

        // Enable new features
        $.featureFlags[STAKING_ENABLED] = true;
        $.featureFlags[REWARDS_ENABLED] = true;
        $.featureFlags[GOVERNANCE_ENABLED] = false; // Disabled by default

        // Set default staking configurations
        $.configurations[STAKING_REWARD_RATE] = 500; // 5% annual rate (500 basis points)
        $.configurations[STAKING_MIN_PERIOD] = 7 days;
        $.configurations[STAKING_MAX_PERIOD] = 365 days;

        // Initialize staking counter
        _stakingIdCounter = 1;
        _totalStaked = 0;

        // Record this implementation
        NamespacedStorage.recordImplementation(
            address(this),
            keccak256(abi.encodePacked("MyProjectV2.storage.layout"))
        );

        emit V2Initialized(msg.sender, block.timestamp);
    }

    // ============ NEW STAKING FUNCTIONALITY ============
    
    /**
     * @dev Stakes tokens for a specified duration
     * @param amount Amount of tokens to stake
     * @param duration Staking duration in seconds
     * @return stakingId The unique identifier for this staking position
     */
    function stakeTokens(
        uint256 amount,
        uint256 duration
    ) external whenNotPaused nonReentrant whenFeatureEnabled(STAKING_ENABLED) returns (uint256 stakingId) {
        require(amount > 0, "Cannot stake zero tokens");
        
        // Check staking duration bounds
        uint256 minPeriod = this.getConfiguration(STAKING_MIN_PERIOD);
        uint256 maxPeriod = this.getConfiguration(STAKING_MAX_PERIOD);
        
        if (duration < minPeriod || duration > maxPeriod) {
            revert InvalidStakingDuration(duration, minPeriod, maxPeriod);
        }

        // Check user balance
        uint256 userBalance = this.balanceOf(msg.sender);
        if (userBalance < amount) {
            revert InsufficientStakingBalance(msg.sender, amount, userBalance);
        }

        // Generate staking ID
        stakingId = _stakingIdCounter++;

        // Create staking info
        _stakings[stakingId] = StakingInfo({
            staker: msg.sender,
            amount: amount,
            startTime: block.timestamp,
            duration: duration,
            rewardRate: this.getConfiguration(STAKING_REWARD_RATE),
            claimed: false
        });

        // Add to user's staking list
        _userStakings[msg.sender].push(stakingId);

        // Update total staked
        _totalStaked += amount;

        // Transfer tokens from user (burn from circulating supply)
        _burnTokens(msg.sender, amount);

        emit TokensStaked(msg.sender, amount, duration, stakingId);
    }

    /**
     * @dev Unstakes tokens and claims rewards
     * @param stakingId The staking position identifier
     */
    function unstakeTokens(
        uint256 stakingId
    ) external whenNotPaused nonReentrant {
        StakingInfo storage staking = _stakings[stakingId];
        
        // Validate staking ownership
        if (staking.staker != msg.sender) {
            revert InvalidStakingId(stakingId, msg.sender);
        }

        // Check if staking period has ended
        uint256 endTime = staking.startTime + staking.duration;
        if (block.timestamp < endTime) {
            revert StakingPeriodNotEnded(stakingId, endTime);
        }

        // Calculate rewards
        uint256 rewards = _calculateRewards(stakingId);
        uint256 totalReturn = staking.amount + rewards;

        // Update state
        _totalStaked -= staking.amount;
        staking.claimed = true;

        // Mint tokens back to user (including rewards)
        NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();
        $.totalSupply += totalReturn;
        $.balances[msg.sender] += totalReturn;

        emit TokensUnstaked(msg.sender, stakingId, staking.amount, rewards);
        emit TokensMinted(msg.sender, totalReturn, address(this));
    }

    /**
     * @dev Claims rewards without unstaking (if feature is enabled)
     * @param stakingId The staking position identifier
     */
    function claimRewards(
        uint256 stakingId
    ) external whenNotPaused nonReentrant whenFeatureEnabled(REWARDS_ENABLED) {
        StakingInfo storage staking = _stakings[stakingId];
        
        // Validate staking ownership
        if (staking.staker != msg.sender) {
            revert InvalidStakingId(stakingId, msg.sender);
        }

        require(!staking.claimed, "Rewards already claimed");

        // Calculate and mint rewards
        uint256 rewards = _calculateRewards(stakingId);
        if (rewards > 0) {
            // Mint rewards to user
            NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();
            $.totalSupply += rewards;
            $.balances[msg.sender] += rewards;

            emit RewardsClaimed(msg.sender, rewards);
            emit TokensMinted(msg.sender, rewards, address(this));
        }
    }

    // ============ NEW VIEW FUNCTIONS ============
    
    /**
     * @dev Returns staking information for a given ID
     * @param stakingId The staking position identifier
     */
    function getStakingInfo(uint256 stakingId) external view returns (StakingInfo memory) {
        return _stakings[stakingId];
    }

    /**
     * @dev Returns all staking IDs for a user
     * @param user The user address
     */
    function getUserStakings(address user) external view returns (uint256[] memory) {
        return _userStakings[user];
    }

    /**
     * @dev Returns total amount currently staked
     */
    function getTotalStaked() external view returns (uint256) {
        return _totalStaked;
    }

    /**
     * @dev Calculates pending rewards for a staking position
     * @param stakingId The staking position identifier
     */
    function getPendingRewards(uint256 stakingId) external view returns (uint256) {
        return _calculateRewards(stakingId);
    }

    /**
     * @dev Returns the implementation version (V2)
     */
    function getImplementationVersion() external pure override returns (uint256) {
        return V2_VERSION;
    }

    /**
     * @dev Returns whether this is V2 or later
     */
    function isV2OrLater() external pure returns (bool) {
        return true;
    }

    // ============ NEW ADMIN FUNCTIONS ============
    
    /**
     * @dev Updates staking reward rate (only CONFIG_ROLE)
     * @param newRate New reward rate in basis points (e.g., 500 = 5%)
     */
    function updateStakingRewardRate(uint256 newRate) external onlyRole(CONFIG_ROLE) {
        require(newRate <= 10000, "Rate cannot exceed 100%");
        _setConfiguration(STAKING_REWARD_RATE, newRate);
    }

    /**
     * @dev Updates staking period bounds (only CONFIG_ROLE)
     * @param minPeriod Minimum staking period in seconds
     * @param maxPeriod Maximum staking period in seconds
     */
    function updateStakingPeriods(
        uint256 minPeriod,
        uint256 maxPeriod
    ) external onlyRole(CONFIG_ROLE) {
        require(minPeriod > 0, "Min period must be positive");
        require(maxPeriod > minPeriod, "Max period must exceed min period");
        require(maxPeriod <= 3 * 365 days, "Max period cannot exceed 3 years");
        
        _setConfiguration(STAKING_MIN_PERIOD, minPeriod);
        _setConfiguration(STAKING_MAX_PERIOD, maxPeriod);
    }

    /**
     * @dev Emergency unstake function (only EMERGENCY_ROLE, only during emergency)
     * @param stakingId The staking position to emergency unstake
     */
    function emergencyUnstake(
        uint256 stakingId
    ) external onlyRole(EMERGENCY_ROLE) onlyInEmergency {
        StakingInfo storage staking = _stakings[stakingId];
        require(staking.staker != address(0), "Invalid staking ID");
        require(!staking.claimed, "Already unstaked");

        // Return staked tokens without rewards during emergency
        _totalStaked -= staking.amount;
        staking.claimed = true;

        // Mint original staked amount back to user
        NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();
        $.totalSupply += staking.amount;
        $.balances[staking.staker] += staking.amount;

        emit TokensUnstaked(staking.staker, stakingId, staking.amount, 0);
        emit TokensMinted(staking.staker, staking.amount, address(this));
    }

    // ============ INTERNAL FUNCTIONS ============
    
    /**
     * @dev Calculates rewards for a staking position
     * @param stakingId The staking position identifier
     */
    function _calculateRewards(uint256 stakingId) internal view returns (uint256) {
        StakingInfo memory staking = _stakings[stakingId];
        
        if (staking.claimed || staking.amount == 0) {
            return 0;
        }

        // Calculate time-based rewards
        uint256 elapsedTime = block.timestamp - staking.startTime;
        uint256 rewardPeriod = elapsedTime > staking.duration ? staking.duration : elapsedTime;
        
        // Annual reward rate calculation: (amount * rate * time) / (10000 * 365 days)
        uint256 rewards = (staking.amount * staking.rewardRate * rewardPeriod) / (10000 * 365 days);
        
        return rewards;
    }

    /**
     * @dev Override of _beforeUpgrade to validate V2 upgrade conditions
     */
    function _beforeUpgrade() internal virtual override {
        super._beforeUpgrade();
        
        // Additional V2-specific upgrade validations
        require(_totalStaked == 0, "Cannot upgrade with active stakings");
    }

    /**
     * @dev Override of _afterUpgrade for V2 specific post-upgrade logic
     */
    function _afterUpgrade() internal virtual override {
        super._afterUpgrade();
        
        emit ContractInitialized(V2_VERSION, address(this));
    }

    // ============ COMPATIBILITY ============
    
    /**
     * @dev Backwards compatibility: V1 functions still work
     * All V1 functions are inherited and remain functional
     */
    
    /**
     * @dev Override getVersion to return V2 version
     */
    function getVersion() external view override returns (uint256) {
        return V2_VERSION;
    }

    // ============ TOKEN FUNCTIONS ============

    /**
     * @dev Returns the balance of an account
     * @param account The account address
     */
    function balanceOf(address account) external view override returns (uint256) {
        NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();
        return $.balances[account];
    }

    /**
     * @dev Internal function to burn tokens
     * @param account The account to burn from
     * @param amount The amount to burn
     */
    function _burnTokens(address account, uint256 amount) internal {
        NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();
        require($.balances[account] >= amount, "Insufficient balance");

        $.balances[account] -= amount;
        $.totalSupply -= amount;

        _beforeTokenTransfer(account, address(0), amount);
        _afterTokenTransfer(account, address(0), amount);
    }

    /**
     * @dev Internal function to mint tokens
     * @param account The account to mint to
     * @param amount The amount to mint
     */
    function _mintTokens(address account, uint256 amount) internal {
        NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();

        $.balances[account] += amount;
        $.totalSupply += amount;

        _beforeTokenTransfer(address(0), account, amount);
        _afterTokenTransfer(address(0), account, amount);
    }

    /**
     * @dev Gets a configuration parameter
     * @param key The configuration key
     * @return value The configuration value
     */
    function getConfiguration(bytes32 key) external view override returns (uint256 value) {
        NamespacedStorage.MyProjectStorage storage $ = NamespacedStorage.getMyProjectStorage();
        return $.configurations[key];
    }

    // ============ STORAGE GAP ============

    /**
     * @dev Reserved space for future V2 variables
     */
    uint256[45] private __gapV2;
}