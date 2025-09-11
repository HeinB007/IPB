// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

// Import our IPB contract directly
import "../contracts/IPB_Heavy/IPB_P_1.sol";

interface IERC20Full {
    function mint(address to, uint256 amount) external;
    function approve(address spender, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
}

/**
 * @title IPBInvariantTest - Simplified Invariant Test Implementation
 * @notice This test implements the core accounting invariant without Foundry's test framework
 * @dev Core invariant: DAI.balanceOf(contract) == total_liabilities
 *      Where: total_liabilities = SUM(credits) + SUM(offers.amount) + SUM(rentProposals.totalAmount)
 */
contract IPBInvariantTest {
    IPB public ipb;
    address public constant DAI = 0x6B175474E89094C44Da98b954EedeAC495271d0F;
    
    // Test actors
    address public alice = address(0x1);
    address public bob = address(0x2);
    address public charlie = address(0x3);
    address public feeRecipient = address(0x4);
    
    // Basic assertion functions
    function assertEq(uint256 a, uint256 b, string memory err) internal pure {
        require(a == b, err);
    }
    
    function assertTrue(bool a, string memory err) internal pure {
        require(a, err);
    }
    
    function assertGt(uint256 a, uint256 b, string memory err) internal pure {
        require(a > b, err);
    }
    
    // Setup function to initialize the test environment
    function setup() public {
        ipb = new IPB(alice, feeRecipient);
    }
    
    /**
     * @notice Test the core invariant: contract DAI balance equals total liabilities
     */
    function testCoreAccountingInvariant() public {
        setup();
        
        uint256 contractBalance = IERC20Full(DAI).balanceOf(address(ipb));
        uint256 totalLiabilities = calculateTotalLiabilities();
        
        assertEq(
            contractBalance,
            totalLiabilities,
            "Core invariant violated: DAI balance != total liabilities"
        );
    }
    
    /**
     * @notice Test basic deployment
     */
    function testDeployment() public {
        setup();
        
        // Basic deployment checks
        assertTrue(ipb.admin() == address(this), "Admin should be deployer");
        assertTrue(ipb.feeRecipient() == feeRecipient, "Fee recipient mismatch");
        assertTrue(ipb.nextTokenId() == 2, "Next token ID should be 2");
        
        // Check genesis token exists and is owned by alice
        (address owner,,,,,,,,,,,,,,) = ipb.getParcel(1);
        assertTrue(owner == alice, "Genesis token owner should be alice");
    }
    
    /**
     * @notice Test that initial state has no liabilities
     */
    function testInitialState() public {
        setup();
        
        uint256 contractBalance = IERC20Full(DAI).balanceOf(address(ipb));
        uint256 totalCredits = calculateTotalCredits();
        uint256 totalOffers = calculateTotalOffers();
        uint256 totalRentProposals = calculateTotalRentProposals();
        
        // All should be zero initially
        assertEq(contractBalance, 0, "Contract should have no DAI initially");
        assertEq(totalCredits, 0, "Should have no credits initially");
        assertEq(totalOffers, 0, "Should have no offers initially");
        assertEq(totalRentProposals, 0, "Should have no rent proposals initially");
        
        // Core invariant should hold
        uint256 totalLiabilities = totalCredits + totalOffers + totalRentProposals;
        assertEq(contractBalance, totalLiabilities, "Initial invariant violated");
    }
    
    /**
     * @notice Test token ownership and basic operations work
     */
    function testBasicOwnership() public {
        setup();
        
        // Check that alice owns the genesis token
        address owner = ipb.ownerOf(1);
        assertTrue(owner == alice, "Alice should own genesis token");
        
        // Check balance
        uint256 balance = ipb.balanceOf(alice);
        assertEq(balance, 1, "Alice should have 1 token");
    }
    
    /**
     * @notice Calculate total liabilities from all sources
     */
    function calculateTotalLiabilities() internal view returns (uint256 total) {
        total += calculateTotalCredits();
        total += calculateTotalOffers();
        total += calculateTotalRentProposals();
        return total;
    }
    
    /**
     * @notice Calculate total credits across all users
     */
    function calculateTotalCredits() internal view returns (uint256 total) {
        total += ipb.credits(alice);
        total += ipb.credits(bob);
        total += ipb.credits(charlie);
        total += ipb.credits(feeRecipient);
        total += ipb.credits(address(this));
        return total;
    }
    
    /**
     * @notice Calculate total active offers
     */
    function calculateTotalOffers() internal view returns (uint256 total) {
        // Check offers on genesis token (token ID 1)
        (address buyer, uint128 amount,) = ipb.offers(1);
        if (buyer != address(0)) {
            total += amount;
        }
        
        // In a full test, we'd iterate through all known tokens
        // For this simple test, we just check the genesis token
        return total;
    }
    
    /**
     * @notice Calculate total active rent proposals
     */
    function calculateTotalRentProposals() internal view returns (uint256 total) {
        // Check rent proposals on genesis token (token ID 1)
        (address proposer,, uint128 totalAmount,,) = ipb.rentProposals(1);
        if (proposer != address(0)) {
            total += totalAmount;
        }
        
        // In a full test, we'd iterate through all known tokens
        // For this simple test, we just check the genesis token
        return total;
    }
}