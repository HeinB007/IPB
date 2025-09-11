// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title LifecycleInvariant - Test Invariant #8: Parcel Lifecycle Irreversibility
 * @notice Ensures that once a parcel becomes inactive, it stays inactive
 * @dev Logic: This requires state tracking. The Handler maintains a mapping of previous states.
 *      After any call, for each tokenId:
 *      - If previousState[tokenId] was INACTIVE_SUBDIVIDED or INACTIVE_MERGED, 
 *        assert that current state is also INACTIVE_SUBDIVIDED or INACTIVE_MERGED
 *      - Update previousState[tokenId] with the current state
 *      
 *      This is a transitional invariant that must be checked within the Handler.
 */
contract LifecycleInvariant is Test {
    Handler public handler;
    IPB public ipb;
    
    // States as defined in IPB contract
    uint8 public constant ACTIVE_AVAILABLE = 0;
    uint8 public constant ACTIVE_LISTED = 1;
    uint8 public constant ACTIVE_RENTED = 2;
    uint8 public constant INACTIVE_SUBDIVIDED = 3;
    uint8 public constant INACTIVE_MERGED = 4;
    
    address public alice;
    address public feeRecipient;
    
    function setUp() public {
        // Deploy IPB contract
        alice = makeAddr("alice");
        feeRecipient = makeAddr("feeRecipient");
        ipb = new IPB(alice, feeRecipient);
        
        // Deploy handler
        handler = new Handler(ipb);
        
        // Set up test environment
        targetContract(address(handler));
    }
    
    /**
     * @notice Invariant #8: Parcel Lifecycle Irreversibility
     * @dev Checks that inactive parcels remain inactive
     */
    function invariant_parcelLifecycleIrreversibility() public view {
        uint256 nextTokenId = ipb.nextTokenId();
        
        // Iterate through all token IDs
        for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
            uint8 previousState = handler.previousState(tokenId);
            
            // If we have a recorded previous state and it was inactive
            if ((previousState == INACTIVE_SUBDIVIDED || previousState == INACTIVE_MERGED)) {
                
                // Get current state
                try ipb.getParcel(tokenId) returns (
                    address, uint32, uint32, uint32, uint32,
                    uint8 currentState, address, uint64, uint64, uint120, uint64,
                    string memory, string memory, string memory, string memory
                ) {
                    // Current state must also be inactive
                    assertTrue(
                        currentState == INACTIVE_SUBDIVIDED || currentState == INACTIVE_MERGED,
                        string(abi.encodePacked(
                            "Invariant #8 violated: Token ", 
                            vm.toString(tokenId),
                            " was previously inactive (state ", vm.toString(previousState), 
                            ") but is now active (state ", vm.toString(currentState), ")"
                        ))
                    );
                } catch {
                    // If the token no longer exists, that's also a valid "inactive" state
                    // This is acceptable as subdivision/merge operations can burn tokens
                }
            }
        }
    }
    
    /**
     * @notice Check lifecycle consistency for a specific token
     * @param tokenId The token to check
     * @return exists Whether the token currently exists
     * @return currentState Current state of the token (0 if doesn't exist)
     * @return previousState Previously recorded state
     * @return violatesInvariant Whether this token violates the lifecycle invariant
     */
    function checkLifecycleConsistency(uint256 tokenId) 
        external 
        view 
        returns (
            bool exists,
            uint8 currentState,
            uint8 previousState,
            bool violatesInvariant
        ) 
    {
        previousState = handler.previousState(tokenId);
        
        try ipb.getParcel(tokenId) returns (
            address, uint32, uint32, uint32, uint32,
            uint8 _currentState, address, uint64, uint64, uint120, uint64,
            string memory, string memory, string memory, string memory
        ) {
            exists = true;
            currentState = _currentState;
        } catch {
            exists = false;
            currentState = 0; // Use 0 to indicate non-existent
        }
        
        // Check if invariant is violated
        if (previousState == INACTIVE_SUBDIVIDED || previousState == INACTIVE_MERGED) {
            if (exists && !(currentState == INACTIVE_SUBDIVIDED || currentState == INACTIVE_MERGED)) {
                violatesInvariant = true;
            }
        }
    }
    
    /**
     * @notice Count lifecycle invariant violations
     * @return violationCount Number of tokens that violate the lifecycle invariant
     * @return trackedTokenCount Number of tokens with tracked previous states
     * @return inactiveToActiveCount Number of tokens that went from inactive to active
     */
    function getLifecycleViolationCount() 
        external 
        view 
        returns (
            uint256 violationCount,
            uint256 trackedTokenCount,
            uint256 inactiveToActiveCount
        ) 
    {
        uint256 nextTokenId = ipb.nextTokenId();
        
        for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
            uint8 previousState = handler.previousState(tokenId);
            
            // Count tokens with tracked states
            if (previousState != 0) { // Assuming 0 means untracked
                trackedTokenCount++;
            }
            
            (bool exists, uint8 currentState,, bool violatesInvariant) = this.checkLifecycleConsistency(tokenId);
            
            if (violatesInvariant) {
                violationCount++;
                
                if ((previousState == INACTIVE_SUBDIVIDED || previousState == INACTIVE_MERGED) && 
                    exists && 
                    (currentState == ACTIVE_AVAILABLE || currentState == ACTIVE_LISTED || currentState == ACTIVE_RENTED)) {
                    inactiveToActiveCount++;
                }
            }
        }
    }
    
    /**
     * @notice Get detailed lifecycle transition information
     * @return tokenIds Array of token IDs with tracked states
     * @return previousStates Array of previous states
     * @return currentStates Array of current states
     * @return exists Array indicating if tokens currently exist
     * @return violations Array indicating which tokens violate the invariant
     */
    function getLifecycleTransitions() 
        external 
        view 
        returns (
            uint256[] memory tokenIds,
            uint8[] memory previousStates,
            uint8[] memory currentStates,
            bool[] memory exists,
            bool[] memory violations
        ) 
    {
        uint256 nextTokenId = ipb.nextTokenId();
        
        // Count tokens with tracked states
        uint256 trackedCount = 0;
        for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
            if (handler.previousState(tokenId) != 0) {
                trackedCount++;
            }
        }
        
        // Collect data for tracked tokens
        tokenIds = new uint256[](trackedCount);
        previousStates = new uint8[](trackedCount);
        currentStates = new uint8[](trackedCount);
        exists = new bool[](trackedCount);
        violations = new bool[](trackedCount);
        
        uint256 index = 0;
        for (uint256 tokenId = 1; tokenId < nextTokenId && index < trackedCount; tokenId++) {
            uint8 prevState = handler.previousState(tokenId);
            
            if (prevState != 0) {
                (bool tokenExists, uint8 currentState,, bool violatesInvariant) = this.checkLifecycleConsistency(tokenId);
                
                tokenIds[index] = tokenId;
                previousStates[index] = prevState;
                currentStates[index] = currentState;
                exists[index] = tokenExists;
                violations[index] = violatesInvariant;
                index++;
            }
        }
    }
    
    /**
     * @notice Get state transition statistics
     * @return activeToInactiveCount Transitions from active to inactive states
     * @return inactiveToInactiveCount Transitions between inactive states (allowed)
     * @return inactiveToActiveCount Transitions from inactive to active states (violations)
     * @return activeToActiveCount Transitions between active states
     * @return totalTransitions Total number of state transitions tracked
     */
    function getStateTransitionStatistics() 
        external 
        view 
        returns (
            uint256 activeToInactiveCount,
            uint256 inactiveToInactiveCount,
            uint256 inactiveToActiveCount,
            uint256 activeToActiveCount,
            uint256 totalTransitions
        ) 
    {
        (
            uint256[] memory tokenIds,
            uint8[] memory previousStates,
            uint8[] memory currentStates,
            bool[] memory tokenExists,
        ) = this.getLifecycleTransitions();
        
        for (uint256 i = 0; i < tokenIds.length; i++) {
            if (!tokenExists[i]) continue; // Skip non-existent tokens
            
            bool prevWasActive = (previousStates[i] <= 2); // ACTIVE_AVAILABLE, ACTIVE_LISTED, ACTIVE_RENTED
            bool currIsActive = (currentStates[i] <= 2);
            bool prevWasInactive = (previousStates[i] >= 3); // INACTIVE_SUBDIVIDED, INACTIVE_MERGED
            bool currIsInactive = (currentStates[i] >= 3);
            
            if (previousStates[i] != currentStates[i]) {
                totalTransitions++;
                
                if (prevWasActive && currIsInactive) {
                    activeToInactiveCount++;
                } else if (prevWasInactive && currIsInactive) {
                    inactiveToInactiveCount++;
                } else if (prevWasInactive && currIsActive) {
                    inactiveToActiveCount++; // This should be a violation
                } else if (prevWasActive && currIsActive) {
                    activeToActiveCount++;
                }
            }
        }
    }
    
    /**
     * @notice Helper to get state name for debugging
     * @param state The state number
     * @return stateName Human readable state name
     */
    function getStateName(uint8 state) external pure returns (string memory stateName) {
        if (state == ACTIVE_AVAILABLE) return "ACTIVE_AVAILABLE";
        if (state == ACTIVE_LISTED) return "ACTIVE_LISTED";
        if (state == ACTIVE_RENTED) return "ACTIVE_RENTED";
        if (state == INACTIVE_SUBDIVIDED) return "INACTIVE_SUBDIVIDED";
        if (state == INACTIVE_MERGED) return "INACTIVE_MERGED";
        return "UNKNOWN";
    }
}