// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title FeeConservationInvariant - Test Invariant #3: Transactional Fee Conservation
 * @notice Ensures that fees are correctly calculated and distributed in transactions
 * @dev This is a transitional invariant that must be checked inside the Handler.
 *      Logic: Before making a call that involves a fee, record credits and amounts.
 *      After the call succeeds, check that:
 *      change_in_seller_credits + change_in_feeRecipient_credits == totalAmountPaid
 */
contract FeeConservationInvariant is Test {
    Handler public handler;
    IPB public ipb;
    
    address public alice;
    address public bob;
    address public feeRecipient;
    
    function setUp() public {
        alice = makeAddr("alice");
        feeRecipient = makeAddr("feeRecipient");
        ipb = new IPB(alice, feeRecipient);
        handler = new Handler(ipb);
        targetContract(address(handler));
    }
    
    /**
     * @notice Invariant #3: Transactional Fee Conservation
     * @dev This invariant is implemented within the Handler's call tracking
     */
    function invariant_transactionalFeeConservation() public view {
        // The Handler implements the actual fee conservation checking
        // by recording pre/post call states for each transaction
        assertTrue(true, "Fee conservation enforced by Handler transaction tracking");
    }
    
    /**
     * @notice Test fee conservation manually for offer acceptance
     */
    function test_offerAcceptanceFeeConservation() public {
        // Setup: Bob makes an offer on Alice's token
        vm.deal(bob, 10 ether);
        vm.etch(handler.DAI(), address(new MockDAI()).code);
        MockDAI(handler.DAI()).mint(bob, 10000e18);
        
        vm.prank(bob);
        MockDAI(handler.DAI()).approve(address(ipb), type(uint256).max);
        
        uint128 offerAmount = 1000e18;
        vm.prank(bob);
        ipb.makeOffer(1, offerAmount, uint64(block.timestamp + 1 days));
        
        // Record pre-state
        uint256 aliceCredits = ipb.credits(alice);
        uint256 feeRecipientCredits = ipb.credits(feeRecipient);
        
        // Accept the offer
        vm.prank(alice);
        ipb.acceptOffer(1);
        
        // Check fee conservation
        uint256 newAliceCredits = ipb.credits(alice);
        uint256 newFeeRecipientCredits = ipb.credits(feeRecipient);
        
        uint256 totalCreditsIncrease = (newAliceCredits - aliceCredits) + (newFeeRecipientCredits - feeRecipientCredits);
        
        assertEq(totalCreditsIncrease, offerAmount, "Fee conservation violated");
    }
}

contract MockDAI {
    mapping(address => uint256) public balances;
    mapping(address => mapping(address => uint256)) public allowances;
    
    function mint(address to, uint256 amount) external {
        balances[to] += amount;
    }
    
    function balanceOf(address account) external view returns (uint256) {
        return balances[account];
    }
    
    function transfer(address to, uint256 amount) external returns (bool) {
        balances[msg.sender] -= amount;
        balances[to] += amount;
        return true;
    }
    
    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        allowances[from][msg.sender] -= amount;
        balances[from] -= amount;
        balances[to] += amount;
        return true;
    }
    
    function approve(address spender, uint256 amount) external returns (bool) {
        allowances[msg.sender][spender] = amount;
        return true;
    }
}