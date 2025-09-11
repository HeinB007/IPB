// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {Test, console} from "forge-std/Test.sol";
import {TransparentUpgradeableProxy} from "@openzeppelin/contracts/proxy/transparent/TransparentUpgradeableProxy.sol";
import {ProxyAdmin} from "@openzeppelin/contracts/proxy/transparent/ProxyAdmin.sol";
import {TimelockController} from "@openzeppelin/contracts/governance/TimelockController.sol";
import {MyProjectV1} from "../../contracts/implementation/MyProjectV1.sol";
import {NamespacedStorage} from "../../contracts/base/NamespacedStorage.sol";

/**
 * @title MyProjectV1Test
 * @dev Comprehensive unit tests for MyProjectV1 implementation
 * @notice Tests core functionality, security features, and edge cases
 */
contract MyProjectV1Test is Test {
    // ============ TEST CONTRACTS ============
    
    MyProjectV1 public implementation;
    MyProjectV1 public proxy;
    ProxyAdmin public proxyAdmin;
    TimelockController public timelock;
    TransparentUpgradeableProxy public transparentProxy;

    // ============ TEST ADDRESSES ============
    
    address public constant ADMIN = address(0x1);
    address public constant PAUSE_GUARDIAN = address(0x2);
    address public constant EMERGENCY_ADMIN = address(0x3);
    address public constant USER_1 = address(0x4);
    address public constant USER_2 = address(0x5);
    address public constant ATTACKER = address(0x6);

    // ============ TEST CONSTANTS ============
    
    uint256 public constant INITIAL_SUPPLY = 1000e18;
    uint256 public constant TIMELOCK_DELAY = 48 hours;
    uint256 public constant MAX_SUPPLY = 1_000_000e18;

    // ============ EVENTS ============
    
    event TokensMinted(address indexed to, uint256 amount, address indexed minter);
    event TokensBurned(address indexed from, uint256 amount, address indexed burner);
    event TokensTransferred(address indexed from, address indexed to, uint256 amount);
    event ContractInitialized(uint256 version, address initializer);

    // ============ SETUP ============
    
    function setUp() public {
        // Deploy implementation
        implementation = new MyProjectV1();
        
        // Set up timelock
        address[] memory proposers = new address[](1);
        proposers[0] = ADMIN;
        address[] memory executors = new address[](1);
        executors[0] = address(0); // Anyone can execute
        
        timelock = new TimelockController(TIMELOCK_DELAY, proposers, executors, ADMIN);
        
        // Deploy ProxyAdmin
        proxyAdmin = new ProxyAdmin(address(timelock));
        
        // Prepare initialization data
        bytes memory initData = abi.encodeWithSelector(
            MyProjectV1.initialize.selector,
            address(timelock),
            PAUSE_GUARDIAN,
            EMERGENCY_ADMIN,
            INITIAL_SUPPLY
        );
        
        // Deploy proxy
        transparentProxy = new TransparentUpgradeableProxy(
            address(implementation),
            address(proxyAdmin),
            initData
        );
        
        // Cast proxy to implementation interface
        proxy = MyProjectV1(address(transparentProxy));
        
        // Label addresses for better trace output
        vm.label(address(implementation), "Implementation");
        vm.label(address(proxy), "Proxy");
        vm.label(address(proxyAdmin), "ProxyAdmin");
        vm.label(address(timelock), "Timelock");
        vm.label(ADMIN, "Admin");
        vm.label(PAUSE_GUARDIAN, "PauseGuardian");
        vm.label(EMERGENCY_ADMIN, "EmergencyAdmin");
        vm.label(USER_1, "User1");
        vm.label(USER_2, "User2");
        vm.label(ATTACKER, "Attacker");
    }

    // ============ INITIALIZATION TESTS ============
    
    function test_Initialization() public {
        // Check initial state
        assertEq(proxy.getImplementationVersion(), 1);
        assertEq(proxy.totalSupply(), INITIAL_SUPPLY);
        assertEq(proxy.balanceOf(address(this)), INITIAL_SUPPLY);
        
        // Check role assignments
        assertTrue(proxy.hasRole(proxy.DEFAULT_ADMIN_ROLE(), address(timelock)));
        assertTrue(proxy.hasRole(proxy.PAUSER_ROLE(), PAUSE_GUARDIAN));
        assertTrue(proxy.hasRole(proxy.EMERGENCY_ROLE(), EMERGENCY_ADMIN));
        
        // Check feature flags
        assertTrue(proxy.isFeatureEnabled(keccak256("feature.minting.enabled")));
        assertTrue(proxy.isFeatureEnabled(keccak256("feature.burning.enabled")));
        assertTrue(proxy.isFeatureEnabled(keccak256("feature.transfers.enabled")));
    }

    function test_InitializationRevertsOnZeroAddresses() public {
        MyProjectV1 newImpl = new MyProjectV1();
        
        vm.expectRevert("Invalid admin");
        new TransparentUpgradeableProxy(
            address(newImpl),
            address(proxyAdmin),
            abi.encodeWithSelector(
                MyProjectV1.initialize.selector,
                address(0), // Zero admin
                PAUSE_GUARDIAN,
                EMERGENCY_ADMIN,
                INITIAL_SUPPLY
            )
        );
    }

    function test_ImplementationCannotBeInitialized() public {
        vm.expectRevert();
        implementation.initialize(
            address(timelock),
            PAUSE_GUARDIAN,
            EMERGENCY_ADMIN,
            INITIAL_SUPPLY
        );
    }

    // ============ MINTING TESTS ============
    
    function test_MintByConfigRole() public {
        uint256 mintAmount = 100e18;
        uint256 initialBalance = proxy.balanceOf(USER_1);
        uint256 initialSupply = proxy.totalSupply();
        
        // Grant CONFIG_ROLE to this contract
        vm.prank(address(timelock));
        proxy.grantRole(proxy.CONFIG_ROLE(), address(this));
        
        // Expect event
        vm.expectEmit(true, true, false, true);
        emit TokensMinted(USER_1, mintAmount, address(this));
        
        // Mint tokens
        proxy.mint(USER_1, mintAmount);
        
        // Check state changes
        assertEq(proxy.balanceOf(USER_1), initialBalance + mintAmount);
        assertEq(proxy.totalSupply(), initialSupply + mintAmount);
    }

    function test_MintRevertsWithoutConfigRole() public {
        vm.prank(ATTACKER);
        vm.expectRevert();
        proxy.mint(USER_1, 100e18);
    }

    function test_MintRevertsWhenPaused() public {
        // Grant roles
        vm.prank(address(timelock));
        proxy.grantRole(proxy.CONFIG_ROLE(), address(this));
        
        // Pause contract
        vm.prank(PAUSE_GUARDIAN);
        proxy.pause();
        
        vm.expectRevert();
        proxy.mint(USER_1, 100e18);
    }

    function test_MintRevertsOnExcessiveAmount() public {
        // Grant CONFIG_ROLE
        vm.prank(address(timelock));
        proxy.grantRole(proxy.CONFIG_ROLE(), address(this));
        
        uint256 excessiveAmount = MAX_SUPPLY + 1;
        
        vm.expectRevert();
        proxy.mint(USER_1, excessiveAmount);
    }

    function test_MintRevertsOnMaxPerTxExceeded() public {
        // Grant CONFIG_ROLE
        vm.prank(address(timelock));
        proxy.grantRole(proxy.CONFIG_ROLE(), address(this));
        
        uint256 maxPerTx = 10_000e18;
        uint256 excessiveAmount = maxPerTx + 1;
        
        vm.expectRevert();
        proxy.mint(USER_1, excessiveAmount);
    }

    function test_MintRevertsOnZeroAddress() public {
        // Grant CONFIG_ROLE
        vm.prank(address(timelock));
        proxy.grantRole(proxy.CONFIG_ROLE(), address(this));
        
        vm.expectRevert("Mint to zero address");
        proxy.mint(address(0), 100e18);
    }

    function test_MintRevertsWhenFeatureDisabled() public {
        // Grant CONFIG_ROLE
        vm.prank(address(timelock));
        proxy.grantRole(proxy.CONFIG_ROLE(), address(this));
        
        // Disable minting feature
        proxy.setFeatureFlag(keccak256("feature.minting.enabled"), false);
        
        vm.expectRevert("Feature disabled");
        proxy.mint(USER_1, 100e18);
    }

    // ============ BURNING TESTS ============
    
    function test_BurnByOwner() public {
        uint256 burnAmount = 100e18;
        uint256 initialBalance = proxy.balanceOf(address(this));
        uint256 initialSupply = proxy.totalSupply();
        
        vm.expectEmit(true, true, false, true);
        emit TokensBurned(address(this), burnAmount, address(this));
        
        proxy.burn(address(this), burnAmount);
        
        assertEq(proxy.balanceOf(address(this)), initialBalance - burnAmount);
        assertEq(proxy.totalSupply(), initialSupply - burnAmount);
    }

    function test_BurnWithAllowance() public {
        uint256 burnAmount = 100e18;
        
        // Approve USER_1 to burn tokens
        proxy.approve(USER_1, burnAmount);
        
        uint256 initialBalance = proxy.balanceOf(address(this));
        uint256 initialSupply = proxy.totalSupply();
        
        vm.prank(USER_1);
        proxy.burn(address(this), burnAmount);
        
        assertEq(proxy.balanceOf(address(this)), initialBalance - burnAmount);
        assertEq(proxy.totalSupply(), initialSupply - burnAmount);
        assertEq(proxy.allowance(address(this), USER_1), 0);
    }

    function test_BurnRevertsWithInsufficientBalance() public {
        uint256 balance = proxy.balanceOf(USER_1);
        
        vm.prank(USER_1);
        vm.expectRevert();
        proxy.burn(USER_1, balance + 1);
    }

    function test_BurnRevertsWithInsufficientAllowance() public {
        uint256 burnAmount = 100e18;
        
        vm.prank(USER_1);
        vm.expectRevert();
        proxy.burn(address(this), burnAmount);
    }

    function test_BurnRevertsWhenPaused() public {
        vm.prank(PAUSE_GUARDIAN);
        proxy.pause();
        
        vm.expectRevert();
        proxy.burn(address(this), 100e18);
    }

    function test_BurnRevertsWhenFeatureDisabled() public {
        // Grant CONFIG_ROLE and disable feature
        vm.prank(address(timelock));
        proxy.grantRole(proxy.CONFIG_ROLE(), address(this));
        
        proxy.setFeatureFlag(keccak256("feature.burning.enabled"), false);
        
        vm.expectRevert("Feature disabled");
        proxy.burn(address(this), 100e18);
    }

    // ============ TRANSFER TESTS ============
    
    function test_TransferByOwner() public {
        uint256 transferAmount = 100e18;
        uint256 senderInitialBalance = proxy.balanceOf(address(this));
        uint256 recipientInitialBalance = proxy.balanceOf(USER_1);
        
        vm.expectEmit(true, true, false, true);
        emit TokensTransferred(address(this), USER_1, transferAmount);
        
        proxy.transfer(address(this), USER_1, transferAmount);
        
        assertEq(proxy.balanceOf(address(this)), senderInitialBalance - transferAmount);
        assertEq(proxy.balanceOf(USER_1), recipientInitialBalance + transferAmount);
    }

    function test_TransferWithAllowance() public {
        uint256 transferAmount = 100e18;
        
        // Approve USER_2 to transfer tokens
        proxy.approve(USER_2, transferAmount);
        
        uint256 senderInitialBalance = proxy.balanceOf(address(this));
        uint256 recipientInitialBalance = proxy.balanceOf(USER_1);
        
        vm.prank(USER_2);
        proxy.transfer(address(this), USER_1, transferAmount);
        
        assertEq(proxy.balanceOf(address(this)), senderInitialBalance - transferAmount);
        assertEq(proxy.balanceOf(USER_1), recipientInitialBalance + transferAmount);
        assertEq(proxy.allowance(address(this), USER_2), 0);
    }

    function test_TransferRevertsWithInsufficientBalance() public {
        uint256 balance = proxy.balanceOf(USER_1);
        
        vm.prank(USER_1);
        vm.expectRevert();
        proxy.transfer(USER_1, USER_2, balance + 1);
    }

    function test_TransferRevertsWithInsufficientAllowance() public {
        vm.prank(USER_2);
        vm.expectRevert();
        proxy.transfer(address(this), USER_1, 100e18);
    }

    function test_TransferRevertsOnZeroAddresses() public {
        vm.expectRevert("Transfer from zero address");
        proxy.transfer(address(0), USER_1, 100e18);
        
        vm.expectRevert("Transfer to zero address");
        proxy.transfer(address(this), address(0), 100e18);
    }

    function test_TransferRevertsWhenPaused() public {
        vm.prank(PAUSE_GUARDIAN);
        proxy.pause();
        
        vm.expectRevert();
        proxy.transfer(address(this), USER_1, 100e18);
    }

    function test_TransferRevertsWhenFeatureDisabled() public {
        // Grant CONFIG_ROLE and disable feature
        vm.prank(address(timelock));
        proxy.grantRole(proxy.CONFIG_ROLE(), address(this));
        
        proxy.setFeatureFlag(keccak256("feature.transfers.enabled"), false);
        
        vm.expectRevert("Feature disabled");
        proxy.transfer(address(this), USER_1, 100e18);
    }

    // ============ APPROVAL TESTS ============
    
    function test_Approve() public {
        uint256 approvalAmount = 500e18;

        // Note: Testing approval without explicit event checking for simplicity

        proxy.approve(USER_1, approvalAmount);
        assertEq(proxy.allowance(address(this), USER_1), approvalAmount);
    }

    function test_ApproveRevertsOnZeroAddress() public {
        vm.expectRevert("Approve to zero address");
        proxy.approve(address(0), 100e18);
    }

    function test_ApproveRevertsWhenPaused() public {
        vm.prank(PAUSE_GUARDIAN);
        proxy.pause();
        
        vm.expectRevert();
        proxy.approve(USER_1, 100e18);
    }

    // ============ PAUSE TESTS ============
    
    function test_PauseByGuardian() public {
        vm.prank(PAUSE_GUARDIAN);
        proxy.pause();
        
        assertTrue(proxy.paused());
    }

    function test_UnpauseByGuardian() public {
        vm.prank(PAUSE_GUARDIAN);
        proxy.pause();
        
        vm.prank(PAUSE_GUARDIAN);
        proxy.unpause();
        
        assertFalse(proxy.paused());
    }

    function test_PauseRevertsWithoutRole() public {
        vm.prank(ATTACKER);
        vm.expectRevert();
        proxy.pause();
    }

    function test_UnpauseRevertsWithoutRole() public {
        vm.prank(PAUSE_GUARDIAN);
        proxy.pause();
        
        vm.prank(ATTACKER);
        vm.expectRevert();
        proxy.unpause();
    }

    // ============ EMERGENCY TESTS ============
    
    function test_ActivateEmergency() public {
        uint256 duration = 24 hours;
        
        vm.prank(EMERGENCY_ADMIN);
        proxy.activateEmergency(duration);
        
        assertTrue(proxy.paused());
        assertTrue(proxy.isEmergencyActive());
    }

    function test_DeactivateEmergency() public {
        uint256 duration = 24 hours;
        
        vm.prank(EMERGENCY_ADMIN);
        proxy.activateEmergency(duration);
        
        vm.prank(EMERGENCY_ADMIN);
        proxy.deactivateEmergency();
        
        assertFalse(proxy.paused());
        assertFalse(proxy.isEmergencyActive());
    }

    function test_EmergencyRevertsWithoutRole() public {
        vm.prank(ATTACKER);
        vm.expectRevert();
        proxy.activateEmergency(24 hours);
    }

    // ============ FEATURE FLAG TESTS ============
    
    function test_SetFeatureFlag() public {
        bytes32 testFlag = keccak256("test.feature");
        
        vm.prank(address(timelock));
        proxy.grantRole(proxy.CONFIG_ROLE(), address(this));
        
        proxy.setFeatureFlag(testFlag, true);
        assertTrue(proxy.isFeatureEnabled(testFlag));
        
        proxy.setFeatureFlag(testFlag, false);
        assertFalse(proxy.isFeatureEnabled(testFlag));
    }

    function test_SetFeatureFlagRevertsWithoutRole() public {
        vm.prank(ATTACKER);
        vm.expectRevert();
        proxy.setFeatureFlag(keccak256("test.feature"), true);
    }

    // ============ CONFIGURATION TESTS ============
    
    function test_SetConfiguration() public {
        bytes32 testKey = keccak256("test.config");
        uint256 testValue = 12345;
        
        vm.prank(address(timelock));
        proxy.grantRole(proxy.CONFIG_ROLE(), address(this));
        
        proxy.setConfiguration(testKey, testValue);
        assertEq(proxy.getConfiguration(testKey), testValue);
    }

    function test_SetConfigurationRevertsWithoutRole() public {
        vm.prank(ATTACKER);
        vm.expectRevert();
        proxy.setConfiguration(keccak256("test.config"), 12345);
    }

    // ============ AUTHORIZATION TESTS ============
    
    function test_SetAuthorization() public {
        vm.prank(address(timelock));
        proxy.setAuthorization(USER_1, true);
        
        assertTrue(proxy.isAuthorized(USER_1));
        
        vm.prank(address(timelock));
        proxy.setAuthorization(USER_1, false);
        
        assertFalse(proxy.isAuthorized(USER_1));
    }

    function test_SetAuthorizationRevertsWithoutRole() public {
        vm.prank(ATTACKER);
        vm.expectRevert();
        proxy.setAuthorization(USER_1, true);
    }

    // ============ VIEW FUNCTION TESTS ============
    
    function test_ViewFunctions() public {
        assertEq(proxy.getVersion(), 1);
        assertEq(proxy.getImplementationVersion(), 1);
        assertGt(proxy.getLastUpgradeTime(), 0);
        assertFalse(proxy.isEmergencyActive());
    }

    // ============ FUZZ TESTS ============
    
    function testFuzz_MintAmount(uint256 amount) public {
        // Bound amount to valid range
        amount = bound(amount, 1, 10_000e18);
        
        // Grant CONFIG_ROLE
        vm.prank(address(timelock));
        proxy.grantRole(proxy.CONFIG_ROLE(), address(this));
        
        uint256 initialSupply = proxy.totalSupply();
        
        proxy.mint(USER_1, amount);
        
        assertEq(proxy.totalSupply(), initialSupply + amount);
        assertEq(proxy.balanceOf(USER_1), amount);
    }

    function testFuzz_TransferAmount(uint256 amount) public {
        uint256 balance = proxy.balanceOf(address(this));
        amount = bound(amount, 0, balance);
        
        uint256 initialRecipientBalance = proxy.balanceOf(USER_1);
        
        proxy.transfer(address(this), USER_1, amount);
        
        assertEq(proxy.balanceOf(address(this)), balance - amount);
        assertEq(proxy.balanceOf(USER_1), initialRecipientBalance + amount);
    }

    function testFuzz_ApprovalAmount(uint256 amount) public {
        amount = bound(amount, 0, type(uint128).max);
        
        proxy.approve(USER_1, amount);
        
        assertEq(proxy.allowance(address(this), USER_1), amount);
    }
}