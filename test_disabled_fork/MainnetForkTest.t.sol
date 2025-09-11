// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {Test, console} from "forge-std/Test.sol";
import {TransparentUpgradeableProxy} from "@openzeppelin/contracts/proxy/transparent/TransparentUpgradeableProxy.sol";
import {ProxyAdmin} from "@openzeppelin/contracts/proxy/transparent/ProxyAdmin.sol";
import {TimelockController} from "@openzeppelin/contracts/governance/TimelockController.sol";
import {MyProjectV1} from "../../contracts/implementation/MyProjectV1.sol";
import {MyProjectV2} from "../../contracts/implementation/MyProjectV2.sol";

/**
 * @title MainnetForkTest
 * @dev Fork tests simulating real mainnet deployment and upgrade scenarios
 * @notice Tests realistic governance flows and upgrade procedures
 */
contract MainnetForkTest is Test {
    // ============ TEST CONTRACTS ============
    
    MyProjectV1 public implementationV1;
    MyProjectV2 public implementationV2;
    MyProjectV1 public proxyV1;
    MyProjectV2 public proxyV2;
    ProxyAdmin public proxyAdmin;
    TimelockController public timelock;
    TransparentUpgradeableProxy public transparentProxy;

    // ============ MAINNET ADDRESSES (EXAMPLE) ============
    
    address public constant MAINNET_DEPLOYER = 0x742d35Cc6C8b87bC0B5B77E8b26bA9C0dDe7Ccf0;
    address public constant MAINNET_GNOSIS_SAFE = 0x1234567890123456789012345678901234567890; // Example
    address public constant MAINNET_PAUSE_GUARDIAN = 0x2345678901234567890123456789012345678901;
    address public constant MAINNET_EMERGENCY_ADMIN = 0x3456789012345678901234567890123456789012;

    // ============ TEST CONSTANTS ============
    
    uint256 public constant INITIAL_SUPPLY = 1000000e18; // 1M tokens
    uint256 public constant TIMELOCK_DELAY = 2 days; // 48 hours
    uint256 public constant TEST_BLOCK_NUMBER = 18_500_000; // Example recent block

    // ============ SETUP ============
    
    function setUp() public {
        // Fork mainnet at specific block
        string memory mainnetRpcUrl = vm.envOr("MAINNET_RPC_URL", string(""));
        
        if (bytes(mainnetRpcUrl).length > 0) {
            uint256 forkId = vm.createFork(mainnetRpcUrl, TEST_BLOCK_NUMBER);
            vm.selectFork(forkId);
            
            console.log("Forked mainnet at block:", TEST_BLOCK_NUMBER);
            console.log("Current block:", block.number);
            console.log("Current timestamp:", block.timestamp);
        } else {
            console.log("Skipping fork tests - no mainnet RPC URL provided");
            return;
        }

        // Set up realistic deployment scenario
        vm.startPrank(MAINNET_DEPLOYER);
        
        _deployGovernanceStack();
        _performRealisticOperations();
        
        vm.stopPrank();
    }

    // ============ DEPLOYMENT HELPERS ============
    
    function _deployGovernanceStack() internal {
        console.log("Deploying governance stack...");
        
        // Deploy V1 implementation
        implementationV1 = new MyProjectV1();
        console.log("V1 Implementation deployed:", address(implementationV1));
        
        // Set up timelock with realistic parameters
        address[] memory proposers = new address[](1);
        proposers[0] = MAINNET_GNOSIS_SAFE;
        
        address[] memory executors = new address[](1);
        executors[0] = address(0); // Anyone can execute after delay
        
        timelock = new TimelockController(
            TIMELOCK_DELAY,
            proposers,
            executors,
            MAINNET_GNOSIS_SAFE // admin
        );
        console.log("Timelock deployed:", address(timelock));
        
        // Deploy ProxyAdmin
        proxyAdmin = new ProxyAdmin(address(timelock));
        console.log("ProxyAdmin deployed:", address(proxyAdmin));
        
        // Prepare initialization data
        bytes memory initData = abi.encodeWithSelector(
            MyProjectV1.initialize.selector,
            address(timelock),
            MAINNET_PAUSE_GUARDIAN,
            MAINNET_EMERGENCY_ADMIN,
            INITIAL_SUPPLY
        );
        
        // Deploy proxy
        transparentProxy = new TransparentUpgradeableProxy(
            address(implementationV1),
            address(proxyAdmin),
            initData
        );
        
        proxyV1 = MyProjectV1(address(transparentProxy));
        console.log("Proxy deployed:", address(transparentProxy));
        
        // Verify deployment
        require(proxyV1.getImplementationVersion() == 1, "V1 deployment failed");
        require(proxyV1.totalSupply() == INITIAL_SUPPLY, "Initial supply incorrect");
        require(proxyV1.hasRole(proxyV1.DEFAULT_ADMIN_ROLE(), address(timelock)), "Admin role not set");
        
        console.log("Governance stack deployed successfully");
    }

    function _performRealisticOperations() internal {
        console.log("Performing realistic operations...");
        
        // Grant CONFIG_ROLE to deployer for testing
        vm.prank(MAINNET_GNOSIS_SAFE);
        timelock.schedule(
            address(proxyV1),
            0,
            abi.encodeWithSelector(
                proxyV1.grantRole.selector,
                proxyV1.CONFIG_ROLE(),
                MAINNET_DEPLOYER
            ),
            0, // no predecessor
            keccak256("grant_config_role"), // salt
            TIMELOCK_DELAY
        );
        
        // Fast forward to execute
        vm.warp(block.timestamp + TIMELOCK_DELAY + 1);
        
        timelock.execute(
            address(proxyV1),
            0,
            abi.encodeWithSelector(
                proxyV1.grantRole.selector,
                proxyV1.CONFIG_ROLE(),
                MAINNET_DEPLOYER
            ),
            0, // no predecessor
            keccak256("grant_config_role") // salt
        );
        
        // Now perform operations
        
        // 1. Mint tokens to simulate user adoption
        address[] memory users = new address[](5);
        users[0] = address(0x100);
        users[1] = address(0x200);
        users[2] = address(0x300);
        users[3] = address(0x400);
        users[4] = address(0x500);
        
        for (uint256 i = 0; i < users.length; i++) {
            proxyV1.mint(users[i], 10000e18);
        }
        
        // 2. Simulate user transfers
        vm.prank(users[0]);
        proxyV1.transfer(users[0], users[1], 1000e18);
        
        // 3. Set up allowances
        vm.prank(users[1]);
        proxyV1.approve(users[2], 2000e18);
        
        // 4. Test approved transfer
        vm.prank(users[2]);
        proxyV1.transfer(users[1], users[2], 1500e18);
        
        console.log("Realistic operations completed");
        console.log("Final total supply:", proxyV1.totalSupply());
    }

    // ============ FORK TESTS ============
    
    function testFork_MainnetDeploymentScenario() public {
        string memory mainnetRpcUrl = vm.envOr("MAINNET_RPC_URL", string(""));
        if (bytes(mainnetRpcUrl).length == 0) {
            console.log("Skipping fork test - no mainnet RPC URL");
            return;
        }

        // Verify deployment state
        assertEq(proxyV1.getImplementationVersion(), 1);
        assertTrue(proxyV1.totalSupply() > INITIAL_SUPPLY); // Should have minted additional tokens
        
        // Verify governance structure
        assertEq(proxyAdmin.owner(), address(timelock));
        assertTrue(timelock.hasRole(timelock.PROPOSER_ROLE(), MAINNET_GNOSIS_SAFE));
        
        // Verify proxy functionality
        uint256 balance = proxyV1.balanceOf(address(0x100));
        assertEq(balance, 10000e18);
        
        console.log("Mainnet deployment scenario test passed");
    }

    function testFork_RealisticUpgradeProcess() public {
        string memory mainnetRpcUrl = vm.envOr("MAINNET_RPC_URL", string(""));
        if (bytes(mainnetRpcUrl).length == 0) {
            console.log("Skipping fork test - no mainnet RPC URL");
            return;
        }

        console.log("Testing realistic upgrade process...");
        
        // Record pre-upgrade state
        uint256 preUpgradeTotalSupply = proxyV1.totalSupply();
        uint256 preUpgradeUser100Balance = proxyV1.balanceOf(address(0x100));
        
        // Deploy V2 implementation
        implementationV2 = new MyProjectV2();
        console.log("V2 Implementation deployed:", address(implementationV2));
        
        // Prepare upgrade proposal through governance
        bytes memory upgradeCalldata = abi.encodeWithSelector(
            proxyAdmin.upgradeAndCall.selector,
            transparentProxy,
            address(implementationV2),
            abi.encodeWithSelector(MyProjectV2.initializeV2.selector)
        );
        
        bytes32 proposalSalt = keccak256("v1_to_v2_upgrade");
        
        // Schedule upgrade through timelock
        vm.prank(MAINNET_GNOSIS_SAFE);
        timelock.schedule(
            address(proxyAdmin),
            0,
            upgradeCalldata,
            0, // no predecessor
            proposalSalt,
            TIMELOCK_DELAY
        );
        
        console.log("Upgrade proposal scheduled");
        
        // Fast forward through delay period
        vm.warp(block.timestamp + TIMELOCK_DELAY + 1);
        
        // Execute upgrade
        timelock.execute(
            address(proxyAdmin),
            0,
            upgradeCalldata,
            0, // no predecessor
            proposalSalt
        );
        
        // Cast to V2 interface
        proxyV2 = MyProjectV2(address(transparentProxy));
        
        console.log("Upgrade executed successfully");
        
        // Verify upgrade success
        assertEq(proxyV2.getImplementationVersion(), 2);
        assertEq(proxyV2.getVersion(), 2);
        assertTrue(proxyV2.isV2OrLater());
        
        // Verify state preservation
        assertEq(proxyV2.totalSupply(), preUpgradeTotalSupply);
        assertEq(proxyV2.balanceOf(address(0x100)), preUpgradeUser100Balance);
        
        // Verify V2 functionality
        assertTrue(proxyV2.isFeatureEnabled(keccak256("feature.staking.enabled")));
        assertEq(proxyV2.getTotalStaked(), 0);
        
        console.log("Realistic upgrade process test passed");
    }

    function testFork_StakingFunctionalityOnMainnet() public {
        string memory mainnetRpcUrl = vm.envOr("MAINNET_RPC_URL", string(""));
        if (bytes(mainnetRpcUrl).length == 0) {
            console.log("Skipping fork test - no mainnet RPC URL");
            return;
        }

        // First perform upgrade to V2 (simplified)
        implementationV2 = new MyProjectV2();
        
        vm.prank(MAINNET_GNOSIS_SAFE);
        timelock.schedule(
            address(proxyAdmin),
            0,
            abi.encodeWithSelector(
                proxyAdmin.upgradeAndCall.selector,
                transparentProxy,
                address(implementationV2),
                abi.encodeWithSelector(MyProjectV2.initializeV2.selector)
            ),
            0,
            keccak256("staking_test_upgrade"),
            TIMELOCK_DELAY
        );
        
        vm.warp(block.timestamp + TIMELOCK_DELAY + 1);
        
        timelock.execute(
            address(proxyAdmin),
            0,
            abi.encodeWithSelector(
                proxyAdmin.upgradeAndCall.selector,
                transparentProxy,
                address(implementationV2),
                abi.encodeWithSelector(MyProjectV2.initializeV2.selector)
            ),
            0,
            keccak256("staking_test_upgrade")
        );
        
        proxyV2 = MyProjectV2(address(transparentProxy));
        
        // Test staking functionality
        address staker = address(0x100);
        uint256 stakeAmount = 5000e18;
        uint256 stakeDuration = 30 days;
        
        // Ensure staker has enough balance
        uint256 stakerBalance = proxyV2.balanceOf(staker);
        console.log("Staker balance:", stakerBalance);
        assertTrue(stakerBalance >= stakeAmount);
        
        // Perform staking
        vm.prank(staker);
        uint256 stakingId = proxyV2.stakeTokens(stakeAmount, stakeDuration);
        
        assertEq(stakingId, 1);
        assertEq(proxyV2.getTotalStaked(), stakeAmount);
        
        // Verify staking info
        MyProjectV2.StakingInfo memory stakingInfo = proxyV2.getStakingInfo(stakingId);
        assertEq(stakingInfo.staker, staker);
        assertEq(stakingInfo.amount, stakeAmount);
        assertEq(stakingInfo.duration, stakeDuration);
        
        console.log("Staking functionality test passed");
    }

    function testFork_EmergencyPauseScenario() public {
        string memory mainnetRpcUrl = vm.envOr("MAINNET_RPC_URL", string(""));
        if (bytes(mainnetRpcUrl).length == 0) {
            console.log("Skipping fork test - no mainnet RPC URL");
            return;
        }

        console.log("Testing emergency pause scenario...");
        
        // Emergency admin activates pause
        vm.prank(MAINNET_PAUSE_GUARDIAN);
        proxyV1.pause();
        
        assertTrue(proxyV1.paused());
        
        // Verify that operations are blocked
        vm.prank(MAINNET_DEPLOYER);
        vm.expectRevert();
        proxyV1.mint(address(0x999), 1000e18);
        
        // Verify transfers are blocked
        vm.prank(address(0x100));
        vm.expectRevert();
        proxyV1.transfer(address(0x100), address(0x200), 100e18);
        
        // Emergency admin can unpause
        vm.prank(MAINNET_PAUSE_GUARDIAN);
        proxyV1.unpause();
        
        assertFalse(proxyV1.paused());
        
        // Verify operations work again
        vm.prank(MAINNET_DEPLOYER);
        proxyV1.mint(address(0x999), 1000e18);
        
        assertEq(proxyV1.balanceOf(address(0x999)), 1000e18);
        
        console.log("Emergency pause scenario test passed");
    }

    function testFork_GasCostAnalysis() public {
        string memory mainnetRpcUrl = vm.envOr("MAINNET_RPC_URL", string(""));
        if (bytes(mainnetRpcUrl).length == 0) {
            console.log("Skipping fork test - no mainnet RPC URL");
            return;
        }

        console.log("Analyzing gas costs on mainnet...");
        
        // Grant CONFIG_ROLE for testing
        vm.prank(address(timelock));
        proxyV1.grantRole(proxyV1.CONFIG_ROLE(), address(this));
        
        // Test mint gas cost
        uint256 gasStart = gasleft();
        proxyV1.mint(address(0x777), 1000e18);
        uint256 mintGasCost = gasStart - gasleft();
        
        console.log("Mint gas cost:", mintGasCost);
        
        // Test transfer gas cost
        gasStart = gasleft();
        vm.prank(address(0x777));
        proxyV1.transfer(address(0x777), address(0x888), 500e18);
        uint256 transferGasCost = gasStart - gasleft();
        
        console.log("Transfer gas cost:", transferGasCost);
        
        // Test approve gas cost
        gasStart = gasleft();
        vm.prank(address(0x777));
        proxyV1.approve(address(0x888), 1000e18);
        uint256 approveGasCost = gasStart - gasleft();
        
        console.log("Approve gas cost:", approveGasCost);
        
        // Assert reasonable gas costs (these are example thresholds)
        assertTrue(mintGasCost < 200_000); // Should be under 200k gas
        assertTrue(transferGasCost < 150_000); // Should be under 150k gas
        assertTrue(approveGasCost < 100_000); // Should be under 100k gas
        
        console.log("Gas cost analysis passed");
    }

    function testFork_HighVolumeOperations() public {
        string memory mainnetRpcUrl = vm.envOr("MAINNET_RPC_URL", string(""));
        if (bytes(mainnetRpcUrl).length == 0) {
            console.log("Skipping fork test - no mainnet RPC URL");
            return;
        }

        console.log("Testing high volume operations...");
        
        // Grant CONFIG_ROLE for testing
        vm.prank(address(timelock));
        proxyV1.grantRole(proxyV1.CONFIG_ROLE(), address(this));
        
        uint256 initialSupply = proxyV1.totalSupply();
        
        // Simulate high volume minting
        for (uint256 i = 0; i < 50; i++) {
            address recipient = address(uint160(0x1000 + i));
            proxyV1.mint(recipient, 1000e18);
        }
        
        uint256 expectedSupply = initialSupply + (50 * 1000e18);
        assertEq(proxyV1.totalSupply(), expectedSupply);
        
        // Simulate high volume transfers
        for (uint256 i = 0; i < 25; i++) {
            address from = address(uint160(0x1000 + i));
            address to = address(uint160(0x1000 + i + 25));
            
            vm.prank(from);
            proxyV1.transfer(from, to, 500e18);
        }
        
        // Verify total supply unchanged
        assertEq(proxyV1.totalSupply(), expectedSupply);
        
        // Verify some final balances
        assertEq(proxyV1.balanceOf(address(0x1000)), 500e18); // Sent half
        assertEq(proxyV1.balanceOf(address(0x1019)), 1500e18); // Received half + original
        
        console.log("High volume operations test passed");
    }

    // ============ UTILITY FUNCTIONS ============
    
    function _simulateTimeDelay(uint256 delay) internal {
        vm.warp(block.timestamp + delay);
    }

    function _scheduleAndExecuteProposal(
        address target,
        uint256 value,
        bytes memory data,
        bytes32 salt
    ) internal {
        vm.prank(MAINNET_GNOSIS_SAFE);
        timelock.schedule(target, value, data, 0, salt, TIMELOCK_DELAY);
        
        vm.warp(block.timestamp + TIMELOCK_DELAY + 1);
        
        timelock.execute(target, value, data, 0, salt);
    }

    receive() external payable {}
}