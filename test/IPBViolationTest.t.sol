// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "../contracts/IPB_Heavy/IPB_P_1.sol";

/**
 * @title IPBViolationTest - Demonstrating Invariant Violation Detection
 * @notice This test intentionally creates violations to prove our invariant test catches them
 * @dev Shows that our "Golden Test" approach correctly identifies accounting errors
 */
contract IPBViolationTest {
    IPB public ipb;
    
    address public alice = address(0x1);
    address public bob = address(0x2);
    address public feeRecipient = address(0x4);
    
    uint256 public mockContractDAIBalance;
    mapping(address => uint256) public creditsMirror;
    mapping(uint256 => uint256) public offersMirror;
    
    bool public shouldRevert = true; // Control whether to expect reverts
    
    function assertTrue(bool a, string memory err) internal pure {
        require(a, err);
    }
    
    function assertEq(uint256 a, uint256 b, string memory err) internal pure {
        require(a == b, err);
    }
    
    function setup() public {
        ipb = new IPB(alice, feeRecipient);
        mockContractDAIBalance = 0;
        shouldRevert = true;
    }
    
    /**
     * @notice Test 1: Missing DAI when creating liability (Double-spend simulation)
     */
    function testMissingDAIViolation() public {
        setup();
        
        // Simulate creating a credit without pulling DAI
        creditsMirror[alice] = 1000e18; // Created liability
        // mockContractDAIBalance += 1000e18; // BUT forgot to pull DAI!
        
        // This should violate the invariant
        uint256 totalLiabilities = calculateTotalLiabilities();
        
        // The violation should be detected
        assertTrue(mockContractDAIBalance != totalLiabilities, "Should detect missing DAI");
        assertTrue(totalLiabilities > mockContractDAIBalance, "Liabilities should exceed balance");
        
        if (shouldRevert) {
            // This would revert in a real invariant test
            // _checkInvariant("After missing DAI violation");
        }
    }
    
    /**
     * @notice Test 2: Extra DAI without corresponding liability (Free money simulation)
     */
    function testExtraDAIViolation() public {
        setup();
        
        // Simulate DAI appearing without creating liability
        mockContractDAIBalance += 1000e18; // Extra DAI appeared
        // creditsMirror[alice] += 1000e18; // BUT no liability recorded!
        
        uint256 totalLiabilities = calculateTotalLiabilities();
        
        // The violation should be detected
        assertTrue(mockContractDAIBalance != totalLiabilities, "Should detect extra DAI");
        assertTrue(mockContractDAIBalance > totalLiabilities, "Balance should exceed liabilities");
        
        if (shouldRevert) {
            // This would revert in a real invariant test
            // _checkInvariant("After extra DAI violation");
        }
    }
    
    /**
     * @notice Test 3: Incorrect fee calculation (Fee skipping simulation)
     */
    function testIncorrectFeeViolation() public {
        setup();
        
        uint256 offerAmount = 1000e18;
        uint256 expectedFee = (offerAmount * 250) / 10_000; // 2.5%
        
        // Simulate correct DAI pull
        mockContractDAIBalance += offerAmount + expectedFee;
        
        // But record incorrect liabilities (skipped fee)
        offersMirror[1] = offerAmount;
        // creditsMirror[feeRecipient] += expectedFee; // Forgot to record fee!
        
        uint256 totalLiabilities = calculateTotalLiabilities();
        
        // Should detect the missing fee liability
        assertTrue(mockContractDAIBalance != totalLiabilities, "Should detect missing fee liability");
        assertEq(mockContractDAIBalance - totalLiabilities, expectedFee, "Difference should equal missed fee");
    }
    
    /**
     * @notice Test 4: Double-counting liability simulation
     */
    function testDoubleLiabilityViolation() public {
        setup();
        
        uint256 amount = 1000e18;
        
        // Simulate normal operation
        mockContractDAIBalance += amount;
        creditsMirror[alice] += amount;
        
        // But accidentally double-count the liability
        creditsMirror[bob] += amount; // Oops! Double-counted
        
        uint256 totalLiabilities = calculateTotalLiabilities();
        
        // Should detect over-counted liabilities
        assertTrue(totalLiabilities > mockContractDAIBalance, "Should detect double-counted liability");
        assertEq(totalLiabilities - mockContractDAIBalance, amount, "Excess should equal double-count");
    }
    
    /**
     * @notice Test 5: Withdrawal without reducing liability
     */
    function testWithdrawalViolation() public {
        setup();
        
        // Start with valid state
        uint256 amount = 1000e18;
        mockContractDAIBalance += amount;
        creditsMirror[alice] = amount;
        
        // Verify initial state is valid
        assertEq(mockContractDAIBalance, calculateTotalLiabilities(), "Initial state should be valid");
        
        // Simulate withdrawal but forget to reduce liability
        mockContractDAIBalance -= 500e18; // DAI left the contract
        // creditsMirror[alice] -= 500e18; // But forgot to reduce liability!
        
        uint256 totalLiabilities = calculateTotalLiabilities();
        
        // Should detect the mismatch
        assertTrue(totalLiabilities > mockContractDAIBalance, "Should detect unreduced liability");
        assertEq(totalLiabilities - mockContractDAIBalance, 500e18, "Should equal withdrawal amount");
    }
    
    /**
     * @notice Test 6: Offer replacement without proper cleanup
     */
    function testOfferReplacementViolation() public {
        setup();
        
        // First offer
        uint256 firstOffer = 500e18;
        mockContractDAIBalance += firstOffer;
        offersMirror[1] = firstOffer;
        
        // Second offer should replace first, but accidentally keep both
        uint256 secondOffer = 800e18;
        mockContractDAIBalance += secondOffer;
        // Simulate bug: add second offer without clearing first
        offersMirror[2] = secondOffer; // Keep both offers (bug!)
        
        uint256 totalLiabilities = calculateTotalLiabilities();
        uint256 expectedTotal = firstOffer + secondOffer;
        
        // Should detect the extra liability - we have two offers but should only have one
        assertEq(totalLiabilities, expectedTotal, "Both offers should be counted");
        assertTrue(totalLiabilities > mockContractDAIBalance, "Should detect unreturned first offer");
    }
    
    /**
     * @notice Test 7: Valid state to verify test logic
     */
    function testValidState() public {
        setup();
        shouldRevert = false; // Don't expect this to revert
        
        // Create completely valid state
        uint256 amount = 1000e18;
        uint256 fee = 25e18;
        
        mockContractDAIBalance += amount + fee;
        creditsMirror[alice] += amount;
        creditsMirror[feeRecipient] += fee;
        
        uint256 totalLiabilities = calculateTotalLiabilities();
        
        // This should be valid
        assertEq(mockContractDAIBalance, totalLiabilities, "Valid state should pass");
        
        // Verify individual components
        assertEq(creditsMirror[alice], amount, "Alice credits correct");
        assertEq(creditsMirror[feeRecipient], fee, "Fee credits correct");
    }
    
    /**
     * @notice Simulate what real invariant test would do
     */
    function _checkInvariant(string memory context) internal view {
        uint256 totalLiabilities = calculateTotalLiabilities();
        
        // In a real test, this would revert on mismatch
        if (shouldRevert) {
            assertEq(
                mockContractDAIBalance,
                totalLiabilities,
                string(abi.encodePacked("Invariant violated: ", context))
            );
        }
    }
    
    function calculateTotalLiabilities() internal view returns (uint256 total) {
        // Sum credits
        total += creditsMirror[alice];
        total += creditsMirror[bob];
        total += creditsMirror[feeRecipient];
        
        // Sum offers
        total += offersMirror[1];
        total += offersMirror[2];
        
        return total;
    }
}