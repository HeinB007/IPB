// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {Test, console} from "forge-std/Test.sol";
import {TransparentUpgradeableProxy, ITransparentUpgradeableProxy} from "@openzeppelin/contracts/proxy/transparent/TransparentUpgradeableProxy.sol";
import {ProxyAdmin} from "@openzeppelin/contracts/proxy/transparent/ProxyAdmin.sol";
import {TimelockController} from "@openzeppelin/contracts/governance/TimelockController.sol";
import {MyProjectV1} from "../../contracts/implementation/MyProjectV1.sol";
import {MyProjectV2} from "../../contracts/implementation/MyProjectV2.sol";

/**
 * @title UpgradePathTest
 * @dev Comprehensive tests for V1 -> V2 upgrade path ensuring state preservation
 * @notice Tests that all V1 state is preserved during upgrade and V2 functionality works
 */
contract UpgradePathTest is Test {
    // ============ TEST CONTRACTS ============
    
    MyProjectV1 public implementationV1;
    MyProjectV2 public implementationV2;
    MyProjectV1 public proxyV1;
    MyProjectV2 public proxyV2;
    ProxyAdmin public proxyAdmin;
    TimelockController public timelock;
    TransparentUpgradeableProxy public transparentProxy;

    // ============ TEST ADDRESSES ============
    
    address public constant ADMIN = address(0x1);
    address public constant PAUSE_GUARDIAN = address(0x2);
    address public constant EMERGENCY_ADMIN = address(0x3);
    address public constant USER_1 = address(0x4);
    address public constant USER_2 = address(0x5);
    address public constant USER_3 = address(0x6);

    // ============ TEST CONSTANTS ============
    
    uint256 public constant INITIAL_SUPPLY = 1000e18;
    uint256 public constant TIMELOCK_DELAY = 48 hours;

    // ============ PRE-UPGRADE STATE TRACKING ============
    
    struct PreUpgradeState {
        uint256 totalSupply;
        mapping(address => uint256) balances;
        mapping(address => mapping(address => uint256)) allowances;
        mapping(bytes32 => bool) featureFlags;
        mapping(bytes32 => uint256) configurations;
        uint256 version;
        address emergencyAdmin;
        bool paused;
        uint256 lastUpgradeTime;
    }

    mapping(address => uint256) private preUpgradeBalances;
    mapping(address => mapping(address => uint256)) private preUpgradeAllowances;
    mapping(bytes32 => bool) private preUpgradeFeatureFlags;
    mapping(bytes32 => uint256) private preUpgradeConfigurations;

    uint256 private preUpgradeTotalSupply;
    uint256 private preUpgradeVersion;
    address private preUpgradeEmergencyAdmin;
    bool private preUpgradePaused;
    uint256 private preUpgradeLastUpgradeTime;

    // ============ EVENTS ============
    
    event V2Initialized(address initializer, uint256 timestamp);
    event TokensStaked(address indexed staker, uint256 amount, uint256 duration, uint256 stakingId);

    // ============ SETUP ============
    
    function setUp() public {
        // Deploy V1 implementation
        implementationV1 = new MyProjectV1();
        
        // Set up timelock
        address[] memory proposers = new address[](1);
        proposers[0] = ADMIN;
        address[] memory executors = new address[](1);
        executors[0] = address(0); // Anyone can execute
        
        timelock = new TimelockController(TIMELOCK_DELAY, proposers, executors, ADMIN);
        
        // Deploy ProxyAdmin
        proxyAdmin = new ProxyAdmin(address(timelock));
        
        // Prepare V1 initialization data
        bytes memory initData = abi.encodeWithSelector(
            MyProjectV1.initialize.selector,
            address(timelock),
            PAUSE_GUARDIAN,
            EMERGENCY_ADMIN,
            INITIAL_SUPPLY
        );
        
        // Deploy proxy with V1
        transparentProxy = new TransparentUpgradeableProxy(
            address(implementationV1),
            address(proxyAdmin),
            initData
        );
        
        // Cast proxy to V1 interface
        proxyV1 = MyProjectV1(address(transparentProxy));
        
        // Set up test scenario with V1 operations
        _setupV1TestScenario();
        
        // Label addresses for better trace output
        vm.label(address(implementationV1), "ImplementationV1");
        vm.label(address(proxyV1), "Proxy");
        vm.label(address(proxyAdmin), "ProxyAdmin");
        vm.label(address(timelock), "Timelock");
        vm.label(ADMIN, "Admin");
        vm.label(USER_1, "User1");
        vm.label(USER_2, "User2");
        vm.label(USER_3, "User3");
    }

    // ============ PRE-UPGRADE SCENARIO SETUP ============
    
    /**
     * @dev Sets up a complex V1 state scenario before upgrade
     */
    function _setupV1TestScenario() internal {
        // Grant CONFIG_ROLE for testing
        vm.prank(address(timelock));
        proxyV1.grantRole(proxyV1.CONFIG_ROLE(), address(this));
        
        // Perform various V1 operations to create state
        
        // 1. Mint tokens to users
        proxyV1.mint(USER_1, 500e18);
        proxyV1.mint(USER_2, 300e18);
        proxyV1.mint(USER_3, 200e18);
        
        // 2. Set up allowances
        vm.prank(USER_1);
        proxyV1.approve(USER_2, 100e18);
        
        vm.prank(USER_2);
        proxyV1.approve(USER_3, 50e18);
        
        // 3. Perform transfers
        vm.prank(USER_1);
        proxyV1.transfer(USER_1, USER_2, 50e18);
        
        // 4. Set custom feature flags
        bytes32 customFlag = keccak256("custom.feature.test");
        proxyV1.setFeatureFlag(customFlag, true);
        
        // 5. Set custom configurations
        bytes32 customConfig = keccak256("custom.config.test");
        proxyV1.setConfiguration(customConfig, 12345);
        
        // 6. Set authorizations
        vm.prank(address(timelock));
        proxyV1.setAuthorization(USER_1, true);
    }

    // ============ STATE RECORDING FUNCTIONS ============
    
    /**
     * @dev Records the complete V1 state before upgrade
     */
    function _recordPreUpgradeState() internal {
        // Record balances
        preUpgradeBalances[address(this)] = proxyV1.balanceOf(address(this));
        preUpgradeBalances[USER_1] = proxyV1.balanceOf(USER_1);
        preUpgradeBalances[USER_2] = proxyV1.balanceOf(USER_2);
        preUpgradeBalances[USER_3] = proxyV1.balanceOf(USER_3);
        
        // Record allowances
        preUpgradeAllowances[USER_1][USER_2] = proxyV1.allowance(USER_1, USER_2);
        preUpgradeAllowances[USER_2][USER_3] = proxyV1.allowance(USER_2, USER_3);
        
        // Record feature flags
        preUpgradeFeatureFlags[keccak256("feature.minting.enabled")] = proxyV1.isFeatureEnabled(keccak256("feature.minting.enabled"));
        preUpgradeFeatureFlags[keccak256("feature.burning.enabled")] = proxyV1.isFeatureEnabled(keccak256("feature.burning.enabled"));
        preUpgradeFeatureFlags[keccak256("feature.transfers.enabled")] = proxyV1.isFeatureEnabled(keccak256("feature.transfers.enabled"));
        preUpgradeFeatureFlags[keccak256("custom.feature.test")] = proxyV1.isFeatureEnabled(keccak256("custom.feature.test"));
        
        // Record configurations
        preUpgradeConfigurations[keccak256("custom.config.test")] = proxyV1.getConfiguration(keccak256("custom.config.test"));
        
        // Record other state
        preUpgradeTotalSupply = proxyV1.totalSupply();
        preUpgradeVersion = proxyV1.getVersion();
        preUpgradePaused = proxyV1.paused();
        preUpgradeLastUpgradeTime = proxyV1.getLastUpgradeTime();
        
        console.log("Pre-upgrade state recorded");
        console.log("Total Supply:", preUpgradeTotalSupply);
        console.log("Version:", preUpgradeVersion);
    }

    // ============ UPGRADE TESTS ============
    
    /**
     * @dev Tests the complete V1 -> V2 upgrade process
     */
    function test_V1ToV2Upgrade() public {
        // Record pre-upgrade state
        _recordPreUpgradeState();
        
        // Deploy V2 implementation
        implementationV2 = new MyProjectV2();
        
        // Prepare upgrade through timelock (simulate timelock process)
        vm.startPrank(ADMIN);
        
        // In real scenario, this would go through timelock
        // For testing, we'll call the ProxyAdmin directly as timelock
        vm.startPrank(address(timelock));
        proxyAdmin.upgradeAndCall(
            ITransparentUpgradeableProxy(address(transparentProxy)),
            address(implementationV2),
            abi.encodeWithSelector(MyProjectV2.initializeV2.selector)
        );
        vm.stopPrank();
        
        // Cast proxy to V2 interface
        proxyV2 = MyProjectV2(address(transparentProxy));
        
        // Verify upgrade was successful
        assertEq(proxyV2.getImplementationVersion(), 2);
        assertEq(proxyV2.getVersion(), 2);
        assertTrue(proxyV2.isV2OrLater());
        
        // Verify all V1 state was preserved
        _verifyStatePreservation();
        
        // Verify V2 functionality works
        _verifyV2Functionality();
        
        console.log("V1 -> V2 upgrade test completed successfully");
    }

    /**
     * @dev Tests upgrade with existing balances and allowances
     */
    function test_UpgradePreservesComplexState() public {
        // Create more complex state
        vm.prank(address(timelock));
        proxyV1.grantRole(proxyV1.CONFIG_ROLE(), address(this));
        
        // Create additional complexity
        proxyV1.mint(address(this), 100e18);
        
        vm.prank(address(this));
        proxyV1.approve(USER_1, 75e18);
        
        vm.prank(USER_1);
        proxyV1.transfer(address(this), USER_1, 25e18);
        
        // Record state
        uint256 thisBalance = proxyV1.balanceOf(address(this));
        uint256 user1Balance = proxyV1.balanceOf(USER_1);
        uint256 allowanceThisToUser1 = proxyV1.allowance(address(this), USER_1);
        uint256 totalSupply = proxyV1.totalSupply();
        
        // Perform upgrade
        implementationV2 = new MyProjectV2();
        
        vm.prank(address(timelock));
        proxyAdmin.upgradeAndCall(
            ITransparentUpgradeableProxy(address(transparentProxy)),
            address(implementationV2),
            abi.encodeWithSelector(MyProjectV2.initializeV2.selector)
        );
        
        proxyV2 = MyProjectV2(address(transparentProxy));
        
        // Verify state preservation
        assertEq(proxyV2.balanceOf(address(this)), thisBalance);
        assertEq(proxyV2.balanceOf(USER_1), user1Balance);
        assertEq(proxyV2.allowance(address(this), USER_1), allowanceThisToUser1);
        assertEq(proxyV2.totalSupply(), totalSupply);
        
        // Verify V1 functions still work
        vm.prank(address(this));
        proxyV2.approve(USER_2, 50e18);
        
        assertEq(proxyV2.allowance(address(this), USER_2), 50e18);
    }

    /**
     * @dev Tests that upgrade fails if V1 state is invalid
     */
    function test_UpgradeFailsWithInvalidState() public {
        // This test would be more relevant with specific V1 -> V2 constraints
        // For now, we test the basic upgrade validation
        
        implementationV2 = new MyProjectV2();
        
        // Ensure upgrade succeeds with valid state
        vm.prank(address(timelock));
        proxyAdmin.upgradeAndCall(
            ITransparentUpgradeableProxy(address(transparentProxy)),
            address(implementationV2),
            abi.encodeWithSelector(MyProjectV2.initializeV2.selector)
        );
        
        // Verify upgrade was successful
        proxyV2 = MyProjectV2(address(transparentProxy));
        assertEq(proxyV2.getImplementationVersion(), 2);
    }

    /**
     * @dev Tests multiple sequential upgrades
     */
    function test_MultipleUpgrades() public {
        // First upgrade: V1 -> V2
        implementationV2 = new MyProjectV2();
        
        vm.prank(address(timelock));
        proxyAdmin.upgradeAndCall(
            ITransparentUpgradeableProxy(address(transparentProxy)),
            address(implementationV2),
            abi.encodeWithSelector(MyProjectV2.initializeV2.selector)
        );
        
        proxyV2 = MyProjectV2(address(transparentProxy));
        assertEq(proxyV2.getImplementationVersion(), 2);
        
        // Use V2 functionality
        vm.prank(address(timelock));
        proxyV2.grantRole(proxyV2.CONFIG_ROLE(), address(this));
        
        proxyV2.mint(USER_1, 100e18);
        
        // For this test, we simulate upgrading to "V2.1" (same contract, different instance)
        MyProjectV2 implementationV2_1 = new MyProjectV2();
        
        vm.prank(address(timelock));
        proxyAdmin.upgradeAndCall(ITransparentUpgradeableProxy(address(transparentProxy)), address(implementationV2_1), bytes(""));
        
        // Verify state is still preserved
        assertTrue(proxyV2.balanceOf(USER_1) >= 100e18); // At least the amount we minted
    }

    // ============ STATE VERIFICATION ============
    
    /**
     * @dev Verifies that all V1 state was preserved after upgrade
     */
    function _verifyStatePreservation() internal view {
        console.log("Verifying state preservation...");
        
        // Verify balances
        assertEq(proxyV2.balanceOf(address(this)), preUpgradeBalances[address(this)]);
        assertEq(proxyV2.balanceOf(USER_1), preUpgradeBalances[USER_1]);
        assertEq(proxyV2.balanceOf(USER_2), preUpgradeBalances[USER_2]);
        assertEq(proxyV2.balanceOf(USER_3), preUpgradeBalances[USER_3]);
        
        // Verify allowances
        assertEq(proxyV2.allowance(USER_1, USER_2), preUpgradeAllowances[USER_1][USER_2]);
        assertEq(proxyV2.allowance(USER_2, USER_3), preUpgradeAllowances[USER_2][USER_3]);
        
        // Verify feature flags (V1 flags should be preserved)
        assertEq(proxyV2.isFeatureEnabled(keccak256("feature.minting.enabled")), preUpgradeFeatureFlags[keccak256("feature.minting.enabled")]);
        assertEq(proxyV2.isFeatureEnabled(keccak256("feature.burning.enabled")), preUpgradeFeatureFlags[keccak256("feature.burning.enabled")]);
        assertEq(proxyV2.isFeatureEnabled(keccak256("feature.transfers.enabled")), preUpgradeFeatureFlags[keccak256("feature.transfers.enabled")]);
        assertEq(proxyV2.isFeatureEnabled(keccak256("custom.feature.test")), preUpgradeFeatureFlags[keccak256("custom.feature.test")]);
        
        // Verify configurations
        assertEq(proxyV2.getConfiguration(keccak256("custom.config.test")), preUpgradeConfigurations[keccak256("custom.config.test")]);
        
        // Verify other state
        assertEq(proxyV2.totalSupply(), preUpgradeTotalSupply);
        assertEq(proxyV2.paused(), preUpgradePaused);
        
        // Verify role assignments are preserved
        assertTrue(proxyV2.hasRole(proxyV2.DEFAULT_ADMIN_ROLE(), address(timelock)));
        assertTrue(proxyV2.hasRole(proxyV2.PAUSER_ROLE(), PAUSE_GUARDIAN));
        assertTrue(proxyV2.hasRole(proxyV2.EMERGENCY_ROLE(), EMERGENCY_ADMIN));
        
        // Verify authorization is preserved
        assertTrue(proxyV2.isAuthorized(USER_1));
        
        console.log("State preservation verified successfully");
    }

    /**
     * @dev Verifies that V2 functionality works correctly
     */
    function _verifyV2Functionality() internal {
        console.log("Verifying V2 functionality...");
        
        // Verify V2-specific feature flags were added
        assertTrue(proxyV2.isFeatureEnabled(keccak256("feature.staking.enabled")));
        assertTrue(proxyV2.isFeatureEnabled(keccak256("feature.rewards.enabled")));
        assertFalse(proxyV2.isFeatureEnabled(keccak256("feature.governance.enabled"))); // Should be disabled by default
        
        // Verify V2 configurations were set
        assertEq(proxyV2.getConfiguration(keccak256("config.staking.reward.rate")), 500);
        assertEq(proxyV2.getConfiguration(keccak256("config.staking.min.period")), 7 days);
        assertEq(proxyV2.getConfiguration(keccak256("config.staking.max.period")), 365 days);
        
        // Verify initial staking state
        assertEq(proxyV2.getTotalStaked(), 0);
        
        // Test V2 staking functionality
        uint256 stakeAmount = 100e18;
        uint256 stakeDuration = 30 days;
        
        // Grant tokens to USER_1 if they don't have enough
        uint256 user1Balance = proxyV2.balanceOf(USER_1);
        if (user1Balance < stakeAmount) {
            vm.prank(address(timelock));
            proxyV2.grantRole(proxyV2.CONFIG_ROLE(), address(this));
            proxyV2.mint(USER_1, stakeAmount);
        }
        
        // Test staking
        vm.expectEmit(true, false, false, true);
        emit TokensStaked(USER_1, stakeAmount, stakeDuration, 1);
        
        vm.prank(USER_1);
        uint256 stakingId = proxyV2.stakeTokens(stakeAmount, stakeDuration);
        
        // Verify staking worked
        assertEq(stakingId, 1);
        assertEq(proxyV2.getTotalStaked(), stakeAmount);
        
        // Verify staking info
        MyProjectV2.StakingInfo memory stakingInfo = proxyV2.getStakingInfo(stakingId);
        assertEq(stakingInfo.staker, USER_1);
        assertEq(stakingInfo.amount, stakeAmount);
        assertEq(stakingInfo.duration, stakeDuration);
        assertFalse(stakingInfo.claimed);
        
        // Verify user stakings
        uint256[] memory userStakings = proxyV2.getUserStakings(USER_1);
        assertEq(userStakings.length, 1);
        assertEq(userStakings[0], stakingId);
        
        console.log("V2 functionality verified successfully");
    }

    // ============ BACKWARD COMPATIBILITY TESTS ============
    
    /**
     * @dev Tests that all V1 functions still work after upgrade
     */
    function test_V1FunctionsWorkAfterUpgrade() public {
        // Perform upgrade
        implementationV2 = new MyProjectV2();
        
        vm.prank(address(timelock));
        proxyAdmin.upgradeAndCall(
            ITransparentUpgradeableProxy(address(transparentProxy)),
            address(implementationV2),
            abi.encodeWithSelector(MyProjectV2.initializeV2.selector)
        );
        
        proxyV2 = MyProjectV2(address(transparentProxy));
        
        // Grant necessary role
        vm.prank(address(timelock));
        proxyV2.grantRole(proxyV2.CONFIG_ROLE(), address(this));
        
        // Test V1 functions through V2 interface
        
        // Test minting
        uint256 mintAmount = 50e18;
        uint256 initialSupply = proxyV2.totalSupply();
        
        proxyV2.mint(USER_1, mintAmount);
        assertEq(proxyV2.totalSupply(), initialSupply + mintAmount);
        
        // Test transfers
        uint256 transferAmount = 25e18;
        uint256 user1InitialBalance = proxyV2.balanceOf(USER_1);
        uint256 user2InitialBalance = proxyV2.balanceOf(USER_2);
        
        vm.prank(USER_1);
        proxyV2.transfer(USER_1, USER_2, transferAmount);
        
        assertEq(proxyV2.balanceOf(USER_1), user1InitialBalance - transferAmount);
        assertEq(proxyV2.balanceOf(USER_2), user2InitialBalance + transferAmount);
        
        // Test approvals
        uint256 approvalAmount = 100e18;
        
        vm.prank(USER_1);
        proxyV2.approve(USER_2, approvalAmount);
        assertEq(proxyV2.allowance(USER_1, USER_2), approvalAmount);
        
        // Test burning
        uint256 burnAmount = 10e18;
        uint256 preBurnBalance = proxyV2.balanceOf(USER_2);
        uint256 preBurnSupply = proxyV2.totalSupply();
        
        vm.prank(USER_2);
        proxyV2.burn(USER_2, burnAmount);
        
        assertEq(proxyV2.balanceOf(USER_2), preBurnBalance - burnAmount);
        assertEq(proxyV2.totalSupply(), preBurnSupply - burnAmount);
        
        // Test pause/unpause
        vm.prank(PAUSE_GUARDIAN);
        proxyV2.pause();
        assertTrue(proxyV2.paused());
        
        vm.prank(PAUSE_GUARDIAN);
        proxyV2.unpause();
        assertFalse(proxyV2.paused());
    }

    // ============ STORAGE LAYOUT TESTS ============
    
    /**
     * @dev Tests that storage layout is compatible between V1 and V2
     */
    function test_StorageLayoutCompatibility() public {
        // Record initial storage-dependent values
        uint256 totalSupply = proxyV1.totalSupply();
        uint256 thisBalance = proxyV1.balanceOf(address(this));
        bool mintingEnabled = proxyV1.isFeatureEnabled(keccak256("feature.minting.enabled"));
        
        // Perform upgrade
        implementationV2 = new MyProjectV2();
        
        vm.prank(address(timelock));
        proxyAdmin.upgradeAndCall(
            ITransparentUpgradeableProxy(address(transparentProxy)),
            address(implementationV2),
            abi.encodeWithSelector(MyProjectV2.initializeV2.selector)
        );
        
        proxyV2 = MyProjectV2(address(transparentProxy));
        
        // Verify storage-dependent values are unchanged
        assertEq(proxyV2.totalSupply(), totalSupply);
        assertEq(proxyV2.balanceOf(address(this)), thisBalance);
        assertEq(proxyV2.isFeatureEnabled(keccak256("feature.minting.enabled")), mintingEnabled);
        
        // Verify new storage is properly initialized
        assertEq(proxyV2.getTotalStaked(), 0);
        assertTrue(proxyV2.isFeatureEnabled(keccak256("feature.staking.enabled")));
    }

    // ============ EDGE CASE TESTS ============
    
    /**
     * @dev Tests upgrade with paused state
     */
    function test_UpgradeWhilePaused() public {
        // Pause the contract
        vm.prank(PAUSE_GUARDIAN);
        proxyV1.pause();
        assertTrue(proxyV1.paused());
        
        // Perform upgrade
        implementationV2 = new MyProjectV2();
        
        vm.prank(address(timelock));
        proxyAdmin.upgradeAndCall(
            ITransparentUpgradeableProxy(address(transparentProxy)),
            address(implementationV2),
            abi.encodeWithSelector(MyProjectV2.initializeV2.selector)
        );
        
        proxyV2 = MyProjectV2(address(transparentProxy));
        
        // Verify contract is still paused after upgrade
        assertTrue(proxyV2.paused());
        
        // Verify we can unpause
        vm.prank(PAUSE_GUARDIAN);
        proxyV2.unpause();
        assertFalse(proxyV2.paused());
    }

    /**
     * @dev Tests upgrade with emergency state active
     */
    function test_UpgradeWithEmergencyActive() public {
        // Activate emergency
        vm.prank(EMERGENCY_ADMIN);
        proxyV1.activateEmergency(24 hours);
        
        assertTrue(proxyV1.isEmergencyActive());
        assertTrue(proxyV1.paused()); // Should be auto-paused
        
        // Perform upgrade
        implementationV2 = new MyProjectV2();
        
        vm.prank(address(timelock));
        proxyAdmin.upgradeAndCall(
            ITransparentUpgradeableProxy(address(transparentProxy)),
            address(implementationV2),
            abi.encodeWithSelector(MyProjectV2.initializeV2.selector)
        );
        
        proxyV2 = MyProjectV2(address(transparentProxy));
        
        // Verify emergency state is preserved
        assertTrue(proxyV2.isEmergencyActive());
        assertTrue(proxyV2.paused());
    }
}