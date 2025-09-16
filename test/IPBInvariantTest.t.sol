// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

// Import our IPB contract directly
import "../contracts/IPB_Heavy/IPBMax.sol";

/**
 * @title IPBInvariantTest - Simplified Invariant Test Implementation
 * @notice This test implements the core accounting invariant without Foundry's test framework
 * @dev Core invariant: address(ipb).balance == total_liabilities
 *      Where: total_liabilities = SUM(credits) + totalOffersEscrowed + totalRentEscrowed
 */
contract IPBInvariantTest {
    IPB public ipb;
    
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
     * @notice Test the core invariant: contract POL balance equals total liabilities
     */
    function testCoreAccountingInvariant() public {
        setup();

        uint256 contractBalance = address(ipb).balance;
        uint256 totalLiabilities = calculateTotalLiabilities();

        assertEq(
            contractBalance,
            totalLiabilities,
            "Core invariant violated: POL balance != total liabilities"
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

        uint256 contractBalance = address(ipb).balance;
        uint256 totalCredits = calculateTotalCredits();
        (uint256 totalOffersEscrowed, uint256 totalRentEscrowed) = ipb.totalEscrowed();

        // All should be zero initially
        assertEq(contractBalance, 0, "Contract should have no POL initially");
        assertEq(totalCredits, 0, "Should have no credits initially");
        assertEq(totalOffersEscrowed, 0, "Should have no offers escrowed initially");
        assertEq(totalRentEscrowed, 0, "Should have no rent escrowed initially");

        // Core invariant should hold
        uint256 totalLiabilities = totalCredits + totalOffersEscrowed + totalRentEscrowed;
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
        (uint256 offersEscrowed, uint256 rentEscrowed) = ipb.totalEscrowed();
        total += offersEscrowed;
        total += rentEscrowed;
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
    
}