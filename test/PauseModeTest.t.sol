// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Test, console} from "forge-std/Test.sol";
import "../contracts/IPB_Heavy/IPBMax.sol";

/**
 * @title PauseModeTest
 * @notice Tests to ensure critical cleanup operations work during pause mode
 * @dev Verifies that users can retrieve funds and clean up state even when contract is paused
 */
contract PauseModeTest is Test {
    IPB public ipb;
    address constant ADMIN = address(0xAD);
    address constant FEE_RECIPIENT = address(0xFEE);
    address constant ALICE = address(0xA11CE);
    address constant BOB = address(0xB0B);
    address constant CHARLIE = address(0xC);

    // Mock DAI for testing
    MockDAI public dai;

    function setUp() public {
        // Deploy mock DAI
        dai = new MockDAI();

        // Deploy IPB with mock DAI
        vm.etch(0x6B175474E89094C44Da98b954EedeAC495271d0F, address(dai).code);

        vm.startPrank(ADMIN);
        ipb = new IPB(ALICE, FEE_RECIPIENT);
        vm.stopPrank();

        // Fund users with DAI
        dai.mint(ALICE, 10000e18);
        dai.mint(BOB, 10000e18);
        dai.mint(CHARLIE, 10000e18);

        // Approve IPB to spend DAI
        vm.prank(ALICE);
        dai.approve(address(ipb), type(uint256).max);
        vm.prank(BOB);
        dai.approve(address(ipb), type(uint256).max);
        vm.prank(CHARLIE);
        dai.approve(address(ipb), type(uint256).max);
    }

    /**
     * @notice Test that users can cancel offers when paused
     * @dev Ensures op 7 (_cancelOffer) works during pause
     */
    function test_CancelOffer_DuringPause() public {
        // Bob makes an offer on genesis parcel
        vm.prank(BOB);
        ipb.exec(6, abi.encode(1, uint128(100e18), uint64(block.timestamp + 1 days), block.timestamp + 1));

        // Admin pauses the contract
        vm.prank(ADMIN);
        ipb.setPaused(true);

        // Verify contract is paused
        assertTrue(ipb.paused());

        // Bob should be able to cancel his offer even during pause
        vm.prank(BOB);
        ipb.exec(7, abi.encode(1)); // op 7 = _cancelOffer

        // Verify Bob can withdraw his credits
        uint256 bobCreditsBefore = ipb.credits(BOB);
        assertEq(bobCreditsBefore, 100e18);

        vm.prank(BOB);
        ipb.exec(15, abi.encode(100e18)); // op 15 = _withdrawCredits

        // Verify Bob received his DAI back
        assertEq(dai.balanceOf(BOB), 10000e18);
        assertEq(ipb.credits(BOB), 0);
    }

    /**
     * @notice Test that users can cancel rent proposals when paused
     * @dev Ensures op 10 (_cancelRentProposal) works during pause
     */
    function test_CancelRentProposal_DuringPause() public {
        // Charlie proposes rent on genesis parcel
        vm.prank(CHARLIE);
        ipb.exec(9, abi.encode(1, uint128(10e18), uint64(30), uint64(block.timestamp + 1 days), block.timestamp + 1));

        // Admin pauses the contract
        vm.prank(ADMIN);
        ipb.setPaused(true);

        // Charlie should be able to cancel his rent proposal even during pause
        vm.prank(CHARLIE);
        ipb.exec(10, abi.encode(1)); // op 10 = _cancelRentProposal

        // Verify Charlie can withdraw his credits
        uint256 charlieCreditsBefore = ipb.credits(CHARLIE);
        assertEq(charlieCreditsBefore, 300e18); // 10e18 * 30 days

        vm.prank(CHARLIE);
        ipb.exec(15, abi.encode(300e18)); // op 15 = _withdrawCredits

        // Verify Charlie received his DAI back
        assertEq(dai.balanceOf(CHARLIE), 10000e18);
        assertEq(ipb.credits(CHARLIE), 0);
    }

    /**
     * @notice Test that expired rentals can be ended when paused
     * @dev Ensures op 12 (_endRental) works during pause for expired rentals
     */
    function test_EndExpiredRental_DuringPause() public {
        // First Alice accepts a rent proposal from Bob
        vm.prank(BOB);
        ipb.exec(9, abi.encode(1, uint128(10e18), uint64(1), uint64(block.timestamp + 1 days), block.timestamp + 1));

        vm.prank(ALICE);
        ipb.exec(11, abi.encode(1, block.timestamp + 1)); // op 11 = _acceptRentProposal

        // Fast forward past rental expiry
        vm.warp(block.timestamp + 2 days);

        // Admin pauses the contract
        vm.prank(ADMIN);
        ipb.setPaused(true);

        // Anyone should be able to end the expired rental even during pause
        vm.prank(address(0x123456));
        ipb.exec(12, abi.encode(1)); // op 12 = _endRental

        // Verify rental has ended
        (,,,,,uint8 state,,,,,,,,,) = ipb.getParcel(1);
        assertEq(state, 1); // ACTIVE_AVAILABLE
    }

    /**
     * @notice Test that users can cancel listings when paused
     * @dev Ensures op 4 (_cancelListing) works during pause (already implemented)
     */
    function test_CancelListing_DuringPause() public {
        // Alice lists the genesis parcel
        vm.prank(ALICE);
        ipb.exec(3, abi.encode(1, uint120(500e18), uint64(7 days), block.timestamp + 1));

        // Admin pauses the contract
        vm.prank(ADMIN);
        ipb.setPaused(true);

        // Alice should be able to cancel her listing even during pause
        vm.prank(ALICE);
        ipb.exec(4, abi.encode(1)); // op 4 = _cancelListing

        // Verify listing is cancelled
        (,,,,,uint8 state,,,,,,,,,) = ipb.getParcel(1);
        assertEq(state, 1); // ACTIVE_AVAILABLE
    }

    /**
     * @notice Test that users can withdraw credits when paused
     * @dev Ensures op 15 (_withdrawCredits) works during pause (already implemented)
     */
    function test_WithdrawCredits_DuringPause() public {
        // Alice lists and Bob buys, giving Alice credits
        vm.prank(ALICE);
        ipb.exec(3, abi.encode(1, uint120(100e18), uint64(7 days), block.timestamp + 1));

        vm.prank(BOB);
        ipb.exec(5, abi.encode(1, uint120(100e18), block.timestamp + 1));

        // Admin pauses the contract
        vm.prank(ADMIN);
        ipb.setPaused(true);

        // Alice should be able to withdraw her credits even during pause
        uint256 aliceCredits = ipb.credits(ALICE);
        assertTrue(aliceCredits > 0);

        vm.prank(ALICE);
        ipb.exec(15, abi.encode(aliceCredits)); // op 15 = _withdrawCredits

        // Verify Alice received her DAI
        assertEq(ipb.credits(ALICE), 0);
    }

    /**
     * @notice Test that non-cleanup operations are blocked during pause
     * @dev Ensures other operations fail when paused
     */
    function test_NonCleanupOps_BlockedDuringPause() public {
        // Admin pauses the contract
        vm.prank(ADMIN);
        ipb.setPaused(true);

        // Try to make an offer (op 6) - should fail
        vm.prank(BOB);
        vm.expectRevert(IPB.ContractPaused.selector);
        ipb.exec(6, abi.encode(1, uint128(100e18), uint64(block.timestamp + 1 days), block.timestamp + 1));

        // Try to list (op 3) - should fail
        vm.prank(ALICE);
        vm.expectRevert(IPB.ContractPaused.selector);
        ipb.exec(3, abi.encode(1, uint120(500e18), uint64(7 days), block.timestamp + 1));

        // Try to subdivide (op 1) - should fail
        vm.prank(ALICE);
        vm.expectRevert(IPB.ContractPaused.selector);
        ipb.exec(1, abi.encode(1));
    }
}

/**
 * @title MockDAI - Simple ERC20 mock for testing
 */
contract MockDAI {
    mapping(address => uint256) internal balances;
    mapping(address => mapping(address => uint256)) internal allowances;

    function balanceOf(address account) external view returns (uint256) {
        return balances[account];
    }

    function mint(address to, uint256 amount) external {
        balances[to] += amount;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowances[msg.sender][spender] = amount;
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        require(balances[msg.sender] >= amount, "Insufficient balance");
        balances[msg.sender] -= amount;
        balances[to] += amount;
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        require(balances[from] >= amount, "Insufficient balance");
        require(allowances[from][msg.sender] >= amount, "Insufficient allowance");
        balances[from] -= amount;
        balances[to] += amount;
        allowances[from][msg.sender] -= amount;
        return true;
    }

    function allowance(address owner, address spender) external view returns (uint256) {
        return allowances[owner][spender];
    }
}