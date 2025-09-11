// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

// Minimal interface for testing - just what we need
interface IERC20Minimal {
    function balanceOf(address account) external view returns (uint256);
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
}

// Import our IPB contract directly
import "../contracts/IPB_Heavy/IPB_P_1.sol";

contract IPBStandaloneTest {
    address constant DAI = 0x6B175474E89094C44Da98b954EedeAC495271d0F;
    
    // Basic assertion function
    function assertEq(uint256 a, uint256 b, string memory err) internal pure {
        require(a == b, err);
    }
    
    function assertTrue(bool a, string memory err) internal pure {
        require(a, err);
    }
    
    // Simple test function to verify contract can be deployed
    function testIPBDeployment() public {
        address alice = address(0x1);
        address feeRecipient = address(0x2);
        
        IPB ipb = new IPB(alice, feeRecipient);
        
        // Basic checks
        assertTrue(ipb.admin() == address(this), "Admin should be deployer");
        assertTrue(ipb.feeRecipient() == feeRecipient, "Fee recipient mismatch");
        assertTrue(ipb.nextTokenId() == 2, "Next token ID should be 2");
        
        // Check genesis token
        (address owner,,,,,,,,,,,,,,) = ipb.getParcel(1);
        assertTrue(owner == alice, "Genesis token owner should be alice");
    }
    
    // Test basic accounting invariant manually
    function testBasicAccountingInvariant() public {
        address alice = address(0x1);
        address feeRecipient = address(0x2);
        
        IPB ipb = new IPB(alice, feeRecipient);
        
        // Initial state: no liabilities, no DAI balance
        uint256 contractBalance = IERC20Minimal(DAI).balanceOf(address(ipb));
        uint256 aliceCredits = ipb.credits(alice);
        uint256 feeCredits = ipb.credits(feeRecipient);
        
        // Should all be zero initially
        assertEq(contractBalance, 0, "Contract should have no DAI initially");
        assertEq(aliceCredits, 0, "Alice should have no credits initially");
        assertEq(feeCredits, 0, "Fee recipient should have no credits initially");
        
        // Basic invariant: contract balance == total liabilities
        uint256 totalLiabilities = aliceCredits + feeCredits;
        assertEq(contractBalance, totalLiabilities, "Initial invariant violated");
    }
}