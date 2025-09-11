// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

// Import our IPB contract directly
import "../contracts/IPB_Heavy/IPB_P_1.sol";

/**
 * @title IPBInvariantDemo - Demonstration of Invariant Test Logic
 * @notice This test demonstrates the invariant test logic without requiring mainnet fork
 * @dev Shows how the "Golden Test" concept would work with proper state tracking
 */
contract IPBInvariantDemo {
    IPB public ipb;
    
    // Test actors
    address public alice = address(0x1);
    address public bob = address(0x2);
    address public charlie = address(0x3);
    address public feeRecipient = address(0x4);
    
    // Mock DAI balance tracking (since we can't fork mainnet in this simple test)
    uint256 public mockDAIBalance;
    
    // State mirrors for liability tracking
    mapping(address => uint256) public creditsMirror;
    mapping(uint256 => uint256) public offersMirror;  // tokenId => amount
    mapping(uint256 => uint256) public rentProposalsMirror;  // tokenId => amount
    
    // Tracking for debugging
    uint256 public totalDAIIn;
    uint256 public totalDAIOut;
    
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
        mockDAIBalance = 0;
        totalDAIIn = 0;
        totalDAIOut = 0;
    }
    
    /**
     * @notice Test 1: Basic deployment and initial invariant
     */
    function testInitialInvariant() public {
        setup();
        
        // Calculate liabilities from contract
        uint256 totalCredits = calculateTotalCredits();
        uint256 totalOffers = calculateTotalOffers();
        uint256 totalRentProposals = calculateTotalRentProposals();
        uint256 totalLiabilities = totalCredits + totalOffers + totalRentProposals;
        
        // Mock DAI balance should equal total liabilities (both should be 0 initially)
        assertEq(mockDAIBalance, totalLiabilities, "Initial invariant violated");
        
        // Also test individual components
        assertEq(totalCredits, 0, "Initial credits should be 0");
        assertEq(totalOffers, 0, "Initial offers should be 0");
        assertEq(totalRentProposals, 0, "Initial rent proposals should be 0");
    }
    
    /**
     * @notice Test 2: Simulate offer creation and check invariant
     */
    function testOfferInvariant() public {
        setup();
        
        // Simulate an offer being made
        uint256 tokenId = 1;
        uint128 offerAmount = 1000e18;
        
        // Simulate the DAI being pulled into contract
        mockDAIBalance += offerAmount;
        totalDAIIn += offerAmount;
        
        // Update our mirrors to track the offer
        offersMirror[tokenId] = offerAmount;
        
        // Calculate total liabilities
        uint256 totalLiabilities = calculateMirrorLiabilities();
        
        // Test the invariant: contract balance == total liabilities
        assertEq(mockDAIBalance, totalLiabilities, "Offer invariant violated");
        assertEq(totalLiabilities, offerAmount, "Offer amount should equal total liabilities");
    }
    
    /**
     * @notice Test 3: Simulate offer acceptance and fee distribution
     */
    function testOfferAcceptanceInvariant() public {
        setup();
        
        // Start with an offer
        uint256 tokenId = 1;
        uint128 offerAmount = 1000e18;
        mockDAIBalance += offerAmount;
        totalDAIIn += offerAmount;
        offersMirror[tokenId] = offerAmount;
        
        // Simulate offer acceptance with fee
        uint256 fee = (offerAmount * 250) / 10000; // 2.5% fee
        uint256 sellerAmount = offerAmount - fee;
        
        // Clear the offer and credit accounts
        delete offersMirror[tokenId];
        creditsMirror[alice] += sellerAmount;  // Alice is the seller
        creditsMirror[feeRecipient] += fee;
        
        // Calculate total liabilities after acceptance
        uint256 totalLiabilities = calculateMirrorLiabilities();
        
        // Invariant should still hold
        assertEq(mockDAIBalance, totalLiabilities, "Offer acceptance invariant violated");
        assertEq(totalLiabilities, offerAmount, "Total should still equal original offer");
        assertEq(creditsMirror[alice], sellerAmount, "Alice should have seller credits");
        assertEq(creditsMirror[feeRecipient], fee, "Fee recipient should have fee");
    }
    
    /**
     * @notice Test 4: Simulate credits withdrawal
     */
    function testWithdrawalInvariant() public {
        setup();
        
        // Start with credits for Alice
        uint256 aliceCredits = 500e18;
        mockDAIBalance += aliceCredits;
        totalDAIIn += aliceCredits;
        creditsMirror[alice] = aliceCredits;
        
        // Simulate withdrawal
        uint256 withdrawAmount = 200e18;
        creditsMirror[alice] -= withdrawAmount;
        mockDAIBalance -= withdrawAmount;
        totalDAIOut += withdrawAmount;
        
        // Calculate total liabilities after withdrawal
        uint256 totalLiabilities = calculateMirrorLiabilities();
        
        // Invariant should still hold
        assertEq(mockDAIBalance, totalLiabilities, "Withdrawal invariant violated");
        assertEq(creditsMirror[alice], aliceCredits - withdrawAmount, "Alice credits should be reduced");
        assertEq(mockDAIBalance, aliceCredits - withdrawAmount, "Contract balance should be reduced");
    }
    
    /**
     * @notice Test 5: Complex scenario with multiple liability types
     */
    function testComplexInvariant() public {
        setup();
        
        // Create multiple liability types
        uint256 tokenId1 = 1;
        uint256 tokenId2 = 2; // Hypothetical second token
        
        // Add an offer
        uint128 offerAmount = 1000e18;
        mockDAIBalance += offerAmount;
        offersMirror[tokenId1] = offerAmount;
        
        // Add a rent proposal
        uint128 rentAmount = 500e18;
        mockDAIBalance += rentAmount;
        rentProposalsMirror[tokenId2] = rentAmount;
        
        // Add some credits
        uint256 aliceCredits = 300e18;
        mockDAIBalance += aliceCredits;
        creditsMirror[alice] = aliceCredits;
        
        uint256 bobCredits = 200e18;
        mockDAIBalance += bobCredits;
        creditsMirror[bob] = bobCredits;
        
        totalDAIIn += offerAmount + rentAmount + aliceCredits + bobCredits;
        
        // Calculate total liabilities
        uint256 totalLiabilities = calculateMirrorLiabilities();
        uint256 expectedTotal = offerAmount + rentAmount + aliceCredits + bobCredits;
        
        // Test the invariant
        assertEq(mockDAIBalance, totalLiabilities, "Complex scenario invariant violated");
        assertEq(totalLiabilities, expectedTotal, "Total liabilities should match expected");
        assertEq(mockDAIBalance, expectedTotal, "Mock balance should match expected");
    }
    
    /**
     * @notice Test 6: Demonstrate invariant violation detection
     */
    function testInvariantViolationDetection() public {
        setup();
        
        // Set up a valid state
        uint256 aliceCredits = 1000e18;
        mockDAIBalance += aliceCredits;
        creditsMirror[alice] = aliceCredits;
        
        // Verify invariant holds
        uint256 totalLiabilities = calculateMirrorLiabilities();
        assertEq(mockDAIBalance, totalLiabilities, "Should be valid initially");
        
        // Intentionally create an invariant violation by not tracking a credit increase
        creditsMirror[bob] = 500e18; // Added liability but no corresponding DAI
        
        totalLiabilities = calculateMirrorLiabilities();
        
        // This should demonstrate the invariant violation
        assertTrue(mockDAIBalance != totalLiabilities, "Should detect invariant violation");
        assertTrue(totalLiabilities > mockDAIBalance, "Liabilities should exceed balance");
    }
    
    /**
     * @notice Calculate total liabilities from our mirrors
     */
    function calculateMirrorLiabilities() internal view returns (uint256 total) {
        // Sum all credits
        total += creditsMirror[alice];
        total += creditsMirror[bob];
        total += creditsMirror[charlie];
        total += creditsMirror[feeRecipient];
        total += creditsMirror[address(this)];
        
        // Sum all offers (simplified - would iterate through all tokens in practice)
        total += offersMirror[1];
        total += offersMirror[2];
        
        // Sum all rent proposals (simplified)
        total += rentProposalsMirror[1];
        total += rentProposalsMirror[2];
        
        return total;
    }
    
    /**
     * @notice Calculate total credits from actual contract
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
     * @notice Calculate total active offers from actual contract
     */
    function calculateTotalOffers() internal view returns (uint256 total) {
        (address buyer, uint128 amount,) = ipb.offers(1);
        if (buyer != address(0)) {
            total += amount;
        }
        return total;
    }
    
    /**
     * @notice Calculate total active rent proposals from actual contract
     */
    function calculateTotalRentProposals() internal view returns (uint256 total) {
        (address proposer,, uint128 totalAmount,,) = ipb.rentProposals(1);
        if (proposer != address(0)) {
            total += totalAmount;
        }
        return total;
    }
}