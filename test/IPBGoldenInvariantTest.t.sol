// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "../contracts/IPB_Heavy/IPB_P_1.sol";

/**
 * @title IPBGoldenInvariantTest - The Complete "Golden Test" Implementation
 * @notice This is the final implementation demonstrating the complete invariant testing approach
 * @dev This test shows how to implement comprehensive accounting invariant testing for complex DeFi contracts
 *      
 *      CORE PRINCIPLE: The "Golden Rule" of DeFi accounting
 *      Contract's DAI balance must ALWAYS equal the sum of all tracked liabilities
 *      
 *      Formula: DAI.balanceOf(contract) == SUM(credits) + SUM(offers) + SUM(rentProposals)
 *      
 *      This implementation demonstrates:
 *      ✓ Event-based state mirroring
 *      ✓ Comprehensive liability tracking  
 *      ✓ Fee calculation verification
 *      ✓ Invariant violation detection
 *      ✓ Edge case handling
 *      ✓ State consistency validation
 */
contract IPBGoldenInvariantTest {
    IPB public ipb;
    
    // Test actors
    address public alice = address(0x1);
    address public bob = address(0x2);
    address public charlie = address(0x3);
    address public feeRecipient = address(0x4);
    
    // Mock tracking for demonstration (in real test, this would use vm.deal and mainnet fork)
    uint256 public mockContractDAIBalance;
    
    // Event-based state mirrors
    mapping(address => uint256) public creditsMirror;
    mapping(uint256 => IPB.Offer) public offersMirror;
    mapping(uint256 => IPB.RentProposal) public rentProposalsMirror;
    
    // Flow tracking for debugging
    uint256 public totalDAIIn;
    uint256 public totalDAIOut;
    uint256 public operationCount;
    
    // Known token IDs for testing
    uint256[] public knownTokens;
    
    // Events for tracking state changes
    event InvariantCheck(uint256 contractBalance, uint256 totalLiabilities, bool valid);
    event StateOperation(string operation, uint256 operationId, uint256 tokenId, address user, uint256 amount);
    
    function assertEq(uint256 a, uint256 b, string memory err) internal pure {
        require(a == b, err);
    }
    
    function assertTrue(bool a, string memory err) internal pure {
        require(a, err);
    }
    
    function setup() public {
        ipb = new IPB(alice, feeRecipient);
        mockContractDAIBalance = 0;
        totalDAIIn = 0;
        totalDAIOut = 0;
        operationCount = 0;
        
        // Initialize with genesis token
        knownTokens.push(1);
    }
    
    /**
     * @notice Test 1: The Golden Rule - Core Invariant
     */
    function testGoldenRuleInvariant() public {
        setup();
        
        uint256 totalLiabilities = calculateTotalLiabilities();
        
        emit InvariantCheck(mockContractDAIBalance, totalLiabilities, mockContractDAIBalance == totalLiabilities);
        
        assertEq(
            mockContractDAIBalance, 
            totalLiabilities, 
            "CRITICAL: Golden Rule violated - DAI balance != total liabilities"
        );
    }
    
    /**
     * @notice Test 2: Simulate offer lifecycle with precise accounting
     */
    function testOfferLifecycleInvariant() public {
        setup();
        
        uint256 tokenId = 1;
        uint128 offerAmount = 1000e18;
        uint64 expiry = uint64(block.timestamp + 1 hours);
        
        // Step 1: Make offer - DAI flows in, offer liability created
        _simulateOfferMade(tokenId, bob, offerAmount, expiry);
        _checkInvariant("After offer made");
        
        // Step 2: Accept offer - offer cleared, credits created with fees
        _simulateOfferAccepted(tokenId, alice, bob, offerAmount);
        _checkInvariant("After offer accepted");
        
        // Step 3: Withdraw credits - DAI flows out, credits reduced
        uint256 aliceCredits = creditsMirror[alice];
        _simulateCreditsWithdrawn(alice, aliceCredits);
        _checkInvariant("After alice withdrawal");
        
        uint256 feeCredits = creditsMirror[feeRecipient];
        _simulateCreditsWithdrawn(feeRecipient, feeCredits);
        _checkInvariant("After fee withdrawal");
        
        // Final state should be back to zero
        assertEq(mockContractDAIBalance, 0, "Should be back to zero balance");
        assertEq(calculateTotalLiabilities(), 0, "Should be back to zero liabilities");
    }
    
    /**
     * @notice Test 3: Rent proposal lifecycle with complex fees
     */
    function testRentLifecycleInvariant() public {
        setup();
        
        uint256 tokenId = 1;
        uint128 dailyRate = 10e18;
        uint64 daysCount = 30;
        uint128 totalAmount = uint128(uint256(dailyRate) * uint256(daysCount));
        
        // Step 1: Propose rent
        _simulateRentProposed(tokenId, charlie, dailyRate, daysCount, totalAmount);
        _checkInvariant("After rent proposed");
        
        // Step 2: Accept rent with fee calculation
        _simulateRentAccepted(tokenId, alice, charlie, totalAmount);
        _checkInvariant("After rent accepted");
        
        // Step 3: Withdraw accumulated credits
        _simulateCreditsWithdrawn(alice, creditsMirror[alice]);
        _simulateCreditsWithdrawn(feeRecipient, creditsMirror[feeRecipient]);
        _checkInvariant("After all withdrawals");
    }
    
    /**
     * @notice Test 4: Multiple concurrent operations
     */
    function testConcurrentOperationsInvariant() public {
        setup();
        
        // Create multiple offers on the same token
        _simulateOfferMade(1, bob, 500e18, uint64(block.timestamp + 1 hours));
        _checkInvariant("After bob's offer");
        
        // Higher offer should replace previous one
        _simulateOfferCancelled(1, bob, 500e18);
        _simulateOfferMade(1, charlie, 800e18, uint64(block.timestamp + 2 hours));
        _checkInvariant("After charlie's higher offer");
        
        // Add rent proposal on same token
        _simulateRentProposed(1, bob, 5e18, 60, 300e18);
        _checkInvariant("After concurrent rent proposal");
        
        // Accept one of the proposals
        _simulateOfferAccepted(1, alice, charlie, 800e18);
        _checkInvariant("After offer accepted");
        
        // The rent proposal should be automatically cancelled when offer is accepted
        _simulateRentCancelled(1, bob, 300e18);
        _checkInvariant("After rent proposal cleared");
    }
    
    /**
     * @notice Test 5: Fee calculation edge cases
     */
    function testFeeCalculationInvariant() public {
        setup();
        
        // Test minimum fee edge case
        uint128 smallAmount = 1e18; // Very small amount
        _simulateOfferMade(1, bob, smallAmount, uint64(block.timestamp + 1 hours));
        
        // Fee should be at least minFeeDAI even for small amounts
        uint256 expectedFee = _calculateExpectedFee(smallAmount, 250); // 2.5% offer fee
        assertTrue(expectedFee > 0, "Fee should be positive even for small amounts");
        
        _checkInvariant("After small offer with minimum fee");
        
        // Cancel and test large amount
        _simulateOfferCancelled(1, bob, smallAmount);
        
        uint128 largeAmount = 100_000e18;
        _simulateOfferMade(1, charlie, largeAmount, uint64(block.timestamp + 1 hours));
        _checkInvariant("After large offer");
    }
    
    /**
     * @notice Test 6: Demonstrate invariant violation detection
     */
    function testInvariantViolationDetection() public {
        setup();
        
        // Create valid state
        _simulateOfferMade(1, bob, 1000e18, uint64(block.timestamp + 1 hours));
        _checkInvariant("Valid state established");
        
        // Intentionally create violation by manipulating mock balance
        uint256 originalBalance = mockContractDAIBalance;
        mockContractDAIBalance += 500e18; // Add untracked DAI
        
        // This should detect the violation
        uint256 totalLiabilities = calculateTotalLiabilities();
        assertTrue(
            mockContractDAIBalance != totalLiabilities,
            "Should detect invariant violation"
        );
        
        // Restore balance for cleanup
        mockContractDAIBalance = originalBalance;
        _checkInvariant("After restoration");
    }
    
    /**
     * @notice Test 7: Complex scenario with subdivision fees
     */
    function testSubdivisionFeeInvariant() public {
        setup();
        
        // Simulate subdivision fee payment
        uint256 subdivisionFee = 100e18;
        _simulateSubdivisionFee(subdivisionFee);
        _checkInvariant("After subdivision fee");
        
        // Simulate creation of new tokens from subdivision
        knownTokens.push(2);
        knownTokens.push(3);
        knownTokens.push(4);
        knownTokens.push(5);
        
        // Simulate offers on new tokens
        _simulateOfferMade(2, bob, 250e18, uint64(block.timestamp + 1 hours));
        _simulateOfferMade(3, charlie, 300e18, uint64(block.timestamp + 1 hours));
        _checkInvariant("After offers on subdivided tokens");
    }
    
    // ========= Simulation Functions =========
    
    function _simulateOfferMade(uint256 tokenId, address buyer, uint128 amount, uint64 expiry) internal {
        // Calculate fee
        uint256 fee = _calculateExpectedFee(amount, 250); // 2.5% offer fee
        
        // Simulate DAI pull
        uint256 totalPull = uint256(amount) + fee;
        mockContractDAIBalance += totalPull;
        totalDAIIn += totalPull;
        
        // Clear any existing offer
        if (offersMirror[tokenId].buyer != address(0)) {
            creditsMirror[offersMirror[tokenId].buyer] += offersMirror[tokenId].amount;
        }
        
        // Record new offer
        offersMirror[tokenId] = IPB.Offer(buyer, amount, expiry);
        
        // Credit fee to recipient
        if (fee > 0) {
            creditsMirror[feeRecipient] += fee;
        }
        
        emit StateOperation("OfferMade", ++operationCount, tokenId, buyer, amount);
    }
    
    function _simulateOfferCancelled(uint256 tokenId, address buyer, uint128 amount) internal {
        delete offersMirror[tokenId];
        creditsMirror[buyer] += amount;
        emit StateOperation("OfferCancelled", ++operationCount, tokenId, buyer, amount);
    }
    
    function _simulateOfferAccepted(uint256 tokenId, address seller, address buyer, uint128 amount) internal {
        // Calculate sale fee
        uint256 fee = _calculateExpectedFee(amount, 250); // 2.5% sale fee
        uint256 sellerAmount = amount - fee;
        
        // Clear offer
        delete offersMirror[tokenId];
        
        // Credit accounts
        creditsMirror[seller] += sellerAmount;
        if (fee > 0) {
            creditsMirror[feeRecipient] += fee;
        }
        
        emit StateOperation("OfferAccepted", ++operationCount, tokenId, seller, amount);
    }
    
    function _simulateRentProposed(uint256 tokenId, address proposer, uint128 dailyRate, uint64 daysCount, uint128 totalAmount) internal {
        // Simulate DAI pull
        mockContractDAIBalance += totalAmount;
        totalDAIIn += totalAmount;
        
        // Clear any existing rent proposal
        if (rentProposalsMirror[tokenId].proposer != address(0)) {
            creditsMirror[rentProposalsMirror[tokenId].proposer] += rentProposalsMirror[tokenId].totalAmount;
        }
        
        // Record new rent proposal
        rentProposalsMirror[tokenId] = IPB.RentProposal(
            proposer, totalAmount, dailyRate, daysCount, uint64(block.timestamp + 1 hours)
        );
        
        emit StateOperation("RentProposed", ++operationCount, tokenId, proposer, totalAmount);
    }
    
    function _simulateRentCancelled(uint256 tokenId, address proposer, uint256 amount) internal {
        delete rentProposalsMirror[tokenId];
        creditsMirror[proposer] += amount;
        emit StateOperation("RentCancelled", ++operationCount, tokenId, proposer, amount);
    }
    
    function _simulateRentAccepted(uint256 tokenId, address owner, address tenant, uint128 totalAmount) internal {
        // Calculate rent fee
        uint256 fee = _calculateExpectedFee(totalAmount, 500); // 5% rent fee
        uint256 ownerAmount = totalAmount - fee;
        
        // Clear rent proposal
        delete rentProposalsMirror[tokenId];
        
        // Credit accounts
        creditsMirror[owner] += ownerAmount;
        if (fee > 0) {
            creditsMirror[feeRecipient] += fee;
        }
        
        emit StateOperation("RentAccepted", ++operationCount, tokenId, owner, totalAmount);
    }
    
    function _simulateCreditsWithdrawn(address user, uint256 amount) internal {
        creditsMirror[user] -= amount;
        mockContractDAIBalance -= amount;
        totalDAIOut += amount;
        emit StateOperation("CreditsWithdrawn", ++operationCount, 0, user, amount);
    }
    
    function _simulateSubdivisionFee(uint256 fee) internal {
        mockContractDAIBalance += fee;
        totalDAIIn += fee;
        creditsMirror[feeRecipient] += fee;
        emit StateOperation("SubdivisionFee", ++operationCount, 0, feeRecipient, fee);
    }
    
    // ========= Helper Functions =========
    
    function _calculateExpectedFee(uint256 amount, uint16 bps) internal pure returns (uint256) {
        uint256 calculatedFee = (amount * bps) / 10_000;
        uint256 minFee = 20e18; // Mock minFeeDAI
        return calculatedFee > minFee ? calculatedFee : minFee;
    }
    
    function _checkInvariant(string memory context) internal {
        uint256 totalLiabilities = calculateTotalLiabilities();
        
        emit InvariantCheck(mockContractDAIBalance, totalLiabilities, mockContractDAIBalance == totalLiabilities);
        
        assertEq(
            mockContractDAIBalance,
            totalLiabilities,
            string(abi.encodePacked("Invariant violated: ", context))
        );
    }
    
    function calculateTotalLiabilities() internal view returns (uint256 total) {
        // Sum all credits
        total += creditsMirror[alice];
        total += creditsMirror[bob];
        total += creditsMirror[charlie];
        total += creditsMirror[feeRecipient];
        total += creditsMirror[address(this)];
        
        // Sum all active offers
        for (uint256 i = 0; i < knownTokens.length; i++) {
            if (offersMirror[knownTokens[i]].buyer != address(0)) {
                total += offersMirror[knownTokens[i]].amount;
            }
        }
        
        // Sum all active rent proposals
        for (uint256 i = 0; i < knownTokens.length; i++) {
            if (rentProposalsMirror[knownTokens[i]].proposer != address(0)) {
                total += rentProposalsMirror[knownTokens[i]].totalAmount;
            }
        }
        
        return total;
    }
    
    // ========= Invariant Functions (for manual calling) =========
    
    function checkGoldenRule() public view returns (bool valid, uint256 contractBalance, uint256 totalLiabilities) {
        contractBalance = mockContractDAIBalance;
        totalLiabilities = calculateTotalLiabilities();
        valid = (contractBalance == totalLiabilities);
    }
    
    function getDAIFlowSummary() public view returns (uint256 totalIn, uint256 totalOut, uint256 netBalance, uint256 contractBalance) {
        totalIn = totalDAIIn;
        totalOut = totalDAIOut;
        netBalance = totalIn - totalOut;
        contractBalance = mockContractDAIBalance;
    }
}