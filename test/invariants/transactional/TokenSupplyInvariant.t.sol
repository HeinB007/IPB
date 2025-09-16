// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title TokenSupplyInvariant - Test Invariant #12: Token Supply Monotonicity  
 * @notice Ensures that the token supply (nextTokenId) never decreases
 * @dev This is a transitional invariant implemented in the Handler.
 *      Logic: Before each call, record previousTokenId = ipb.nextTokenId().
 *      After the call, get currentTokenId = ipb.nextTokenId().
 *      Assert that currentTokenId >= previousTokenId.
 */
contract TokenSupplyInvariant is Test {
    Handler public handler;
    IPB public ipb;
    
    address public alice;
    address public feeRecipient;
    
    function setUp() public {
        alice = makeAddr("alice");
        feeRecipient = makeAddr("feeRecipient");
        ipb = new IPB(alice, feeRecipient);
        handler = new Handler(ipb);
        targetContract(address(handler));
    }
    
    /**
     * @notice Invariant #12: Token Supply Monotonicity
     * @dev Checks that nextTokenId never decreases
     */
    function invariant_tokenSupplyMonotonicity() public view {
        uint256 currentTokenId = ipb.nextTokenId();
        uint256 previousTokenId = handler.preCallTokenId();
        
        // If we have a recorded previous state, current should be >= previous
        if (previousTokenId > 0) {
            assertGe(
                currentTokenId,
                previousTokenId,
                string(abi.encodePacked(
                    "Invariant #12 violated: Token supply decreased from ",
                    vm.toString(previousTokenId),
                    " to ",
                    vm.toString(currentTokenId)
                ))
            );
        }
    }
    
    /**
     * @notice Test that subdivision increases token supply
     */
    function test_subdivisionIncreasesSupply() public {
        uint256 initialSupply = ipb.nextTokenId();
        
        // Alice subdivides her token
        vm.prank(alice);
        bytes memory data = abi.encode(uint256(1));
        ipb.exec(1, data);
        
        uint256 newSupply = ipb.nextTokenId();
        
        // Should have created 4 new tokens
        assertEq(newSupply, initialSupply + 4, "Subdivision should create 4 new tokens");
    }
    
    /**
     * @notice Test that token ID never decreases
     */
    function test_tokenIdNeverDecreases() public {
        uint256 supply1 = ipb.nextTokenId();
        
        // Perform some operations
        vm.prank(alice);
        bytes memory data2 = abi.encode(uint256(1));
        ipb.exec(1, data2);
        
        uint256 supply2 = ipb.nextTokenId();
        assertGe(supply2, supply1, "Token supply should not decrease");
        
        // Even if we don't perform operations, it shouldn't decrease
        uint256 supply3 = ipb.nextTokenId();
        assertGe(supply3, supply2, "Token supply should not decrease");
    }
}