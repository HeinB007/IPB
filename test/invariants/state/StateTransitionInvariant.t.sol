// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title StateTransitionInvariant - Test Invariant #10: State Transition Rules
 * @notice Ensures that state transitions follow valid rules and paths
 * @dev This is a transitional invariant implemented in the Handler.
 *      Logic: Before each call affecting a tokenId, record its previousState.
 *      After the call, get its currentState and validate the transition is legal.
 *      
 *      Valid state transitions (example rules - adjust based on actual IPB logic):
 *      - ACTIVE_AVAILABLE -> ACTIVE_LISTED (listing)
 *      - ACTIVE_AVAILABLE -> ACTIVE_RENTED (direct rental)
 *      - ACTIVE_AVAILABLE -> INACTIVE_SUBDIVIDED (subdivision)
 *      - ACTIVE_AVAILABLE -> INACTIVE_MERGED (merge)
 *      - ACTIVE_LISTED -> ACTIVE_AVAILABLE (cancel listing)
 *      - ACTIVE_LISTED -> ACTIVE_RENTED (buy then rent, or accept rental on listed)
 *      - ACTIVE_RENTED -> ACTIVE_AVAILABLE (rental expires)
 *      - INACTIVE states cannot transition back to ACTIVE (irreversible)
 */
contract StateTransitionInvariant is Test {
    Handler public handler;
    IPB public ipb;
    
    // States as defined in IPB contract
    uint8 public constant ACTIVE_AVAILABLE = 0;
    uint8 public constant ACTIVE_LISTED = 1;
    uint8 public constant ACTIVE_RENTED = 2;
    uint8 public constant INACTIVE_SUBDIVIDED = 3;
    uint8 public constant INACTIVE_MERGED = 4;
    
    // Track invalid transitions for debugging
    mapping(bytes32 => bool) public invalidTransitionOccurred;
    mapping(bytes32 => string) public transitionError;
    
    address public alice;
    address public feeRecipient;
    
    function setUp() public {
        // Deploy IPB contract
        alice = makeAddr("alice");
        feeRecipient = makeAddr("feeRecipient");
        ipb = new IPB(alice, feeRecipient);
        
        // Deploy handler (which implements the actual transition checking)
        handler = new Handler(ipb);
        
        // Set up test environment
        targetContract(address(handler));
    }
    
    /**
     * @notice Invariant #10: State Transition Rules
     * @dev This checks that all recorded state transitions are valid
     */
    function invariant_stateTransitionRules() public view {
        uint256 nextTokenId = ipb.nextTokenId();
        
        // Check all tracked tokens for valid transitions
        for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
            uint8 previousState = handler.previousState(tokenId);
            
            // Skip untracked tokens
            if (previousState == 0) continue;
            
            // Get current state
            try ipb.getParcel(tokenId) returns (
                address, uint32, uint32, uint32, uint32,
                uint8 currentState, address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                // Check if transition is valid
                bool isValidTransition = isValidStateTransition(previousState, currentState);
                
                assertTrue(
                    isValidTransition,
                    string(abi.encodePacked(
                        "Invariant #10 violated: Invalid state transition for token ",
                        vm.toString(tokenId),
                        " from ", getStateName(previousState),
                        " (", vm.toString(previousState), ")",
                        " to ", getStateName(currentState),
                        " (", vm.toString(currentState), ")"
                    ))
                );
                
            } catch {
                // Token no longer exists - this might be valid for certain transitions
                // e.g., subdivision burns the original token and creates new ones
                if (previousState != INACTIVE_SUBDIVIDED && previousState != INACTIVE_MERGED) {
                    // Only subdivision/merge should result in burned tokens
                    assertTrue(
                        false,
                        string(abi.encodePacked(
                            "Invariant #10 violated: Token ",
                            vm.toString(tokenId),
                            " with previous state ", getStateName(previousState),
                            " no longer exists but shouldn't be burned"
                        ))
                    );
                }
            }
        }
    }
    
    /**
     * @notice Check if a state transition is valid according to the rules
     * @param fromState The previous state
     * @param toState The new state
     * @return valid Whether this transition is allowed
     */
    function isValidStateTransition(uint8 fromState, uint8 toState) public pure returns (bool valid) {
        // Same state is always valid (no transition)
        if (fromState == toState) return true;
        
        // Define valid transitions
        if (fromState == ACTIVE_AVAILABLE) {
            return (
                toState == ACTIVE_LISTED ||          // Can list available parcel
                toState == ACTIVE_RENTED ||          // Can rent available parcel
                toState == INACTIVE_SUBDIVIDED ||    // Can subdivide available parcel
                toState == INACTIVE_MERGED           // Can merge available parcel
            );
        }
        
        if (fromState == ACTIVE_LISTED) {
            return (
                toState == ACTIVE_AVAILABLE ||       // Can cancel listing
                toState == ACTIVE_RENTED ||          // Can accept rental on listed parcel
                toState == INACTIVE_SUBDIVIDED ||    // Can subdivide listed parcel
                toState == INACTIVE_MERGED           // Can merge listed parcel
            );
        }
        
        if (fromState == ACTIVE_RENTED) {
            return (
                toState == ACTIVE_AVAILABLE ||       // Rental can expire
                toState == ACTIVE_LISTED ||          // Owner can list rented parcel
                toState == INACTIVE_SUBDIVIDED ||    // Can subdivide rented parcel (if allowed)
                toState == INACTIVE_MERGED           // Can merge rented parcel (if allowed)
            );
        }
        
        // INACTIVE states cannot transition back to ACTIVE (irreversible)
        if (fromState == INACTIVE_SUBDIVIDED) {
            return (toState == INACTIVE_MERGED);     // Subdivided parcels might be merged
        }
        
        if (fromState == INACTIVE_MERGED) {
            return (toState == INACTIVE_SUBDIVIDED); // Merged parcels might be subdivided again
        }
        
        // Default: invalid transition
        return false;
    }
    
    /**
     * @notice Check transition validity for a specific token
     * @param tokenId The token to check
     * @return hasTransition Whether a transition was recorded
     * @return previousState The previous state (0 if no transition recorded)
     * @return currentState The current state
     * @return exists Whether the token currently exists
     * @return isValid Whether the transition is valid
     */
    function checkStateTransition(uint256 tokenId) 
        external 
        view 
        returns (
            bool hasTransition,
            uint8 previousState,
            uint8 currentState,
            bool exists,
            bool isValid
        ) 
    {
        previousState = handler.previousState(tokenId);
        hasTransition = (previousState != 0);
        
        try ipb.getParcel(tokenId) returns (
            address, uint32, uint32, uint32, uint32,
            uint8 _currentState, address, uint64, uint64, uint120, uint64,
            string memory, string memory, string memory, string memory
        ) {
            exists = true;
            currentState = _currentState;
            
            if (hasTransition) {
                isValid = isValidStateTransition(previousState, currentState);
            } else {
                isValid = true; // No transition to validate
            }
            
        } catch {
            exists = false;
            currentState = 0;
            
            // For non-existent tokens, only subdivision/merge transitions are valid
            if (hasTransition) {
                isValid = (previousState == INACTIVE_SUBDIVIDED || previousState == INACTIVE_MERGED);
            } else {
                isValid = true;
            }
        }
    }
    
    /**
     * @notice Count state transition violations
     * @return violationCount Number of invalid transitions
     * @return totalTransitions Total number of transitions checked
     * @return inactiveToActiveCount Invalid transitions from inactive to active
     * @return unknownTransitionCount Transitions not covered by rules
     */
    function getStateTransitionViolationCount() 
        external 
        view 
        returns (
            uint256 violationCount,
            uint256 totalTransitions,
            uint256 inactiveToActiveCount,
            uint256 unknownTransitionCount
        ) 
    {
        uint256 nextTokenId = ipb.nextTokenId();
        
        for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
            (bool hasTransition, uint8 previousState, uint8 currentState, bool exists, bool isValid) = 
                this.checkStateTransition(tokenId);
            
            if (hasTransition) {
                totalTransitions++;
                
                if (!isValid) {
                    violationCount++;
                    
                    // Categorize the violation
                    if ((previousState == INACTIVE_SUBDIVIDED || previousState == INACTIVE_MERGED) && 
                        exists && 
                        (currentState == ACTIVE_AVAILABLE || currentState == ACTIVE_LISTED || currentState == ACTIVE_RENTED)) {
                        inactiveToActiveCount++;
                    } else {
                        unknownTransitionCount++;
                    }
                }
            }
        }
    }
    
    /**
     * @notice Get detailed transition breakdown
     * @return tokenIds Array of token IDs with transitions
     * @return previousStates Array of previous states
     * @return currentStates Array of current states
     * @return tokenExists Array indicating if tokens exist
     * @return validTransitions Array indicating if transitions are valid
     */
    function getStateTransitionBreakdown() 
        external 
        view 
        returns (
            uint256[] memory tokenIds,
            uint8[] memory previousStates,
            uint8[] memory currentStates,
            bool[] memory tokenExists,
            bool[] memory validTransitions
        ) 
    {
        uint256 nextTokenId = ipb.nextTokenId();
        
        // Count tokens with transitions
        uint256 transitionCount = 0;
        for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
            if (handler.previousState(tokenId) != 0) {
                transitionCount++;
            }
        }
        
        // Collect transition data
        tokenIds = new uint256[](transitionCount);
        previousStates = new uint8[](transitionCount);
        currentStates = new uint8[](transitionCount);
        tokenExists = new bool[](transitionCount);
        validTransitions = new bool[](transitionCount);
        
        uint256 index = 0;
        for (uint256 tokenId = 1; tokenId < nextTokenId && index < transitionCount; tokenId++) {
            if (handler.previousState(tokenId) != 0) {
                (bool hasTransition, uint8 prevState, uint8 currState, bool exists, bool isValid) = 
                    this.checkStateTransition(tokenId);
                
                tokenIds[index] = tokenId;
                previousStates[index] = prevState;
                currentStates[index] = currState;
                tokenExists[index] = exists;
                validTransitions[index] = isValid;
                index++;
            }
        }
    }
    
    /**
     * @notice Get statistics about different types of transitions
     * @return availableToListedCount ACTIVE_AVAILABLE -> ACTIVE_LISTED
     * @return availableToRentedCount ACTIVE_AVAILABLE -> ACTIVE_RENTED
     * @return availableToInactiveCount ACTIVE_AVAILABLE -> INACTIVE_*
     * @return listedToAvailableCount ACTIVE_LISTED -> ACTIVE_AVAILABLE
     * @return listedToRentedCount ACTIVE_LISTED -> ACTIVE_RENTED
     * @return rentedToAvailableCount ACTIVE_RENTED -> ACTIVE_AVAILABLE
     * @return inactiveToInactiveCount INACTIVE_* -> INACTIVE_*
     * @return invalidTransitionCount Invalid transitions
     */
    function getTransitionTypeStatistics() 
        external 
        view 
        returns (
            uint256 availableToListedCount,
            uint256 availableToRentedCount,
            uint256 availableToInactiveCount,
            uint256 listedToAvailableCount,
            uint256 listedToRentedCount,
            uint256 rentedToAvailableCount,
            uint256 inactiveToInactiveCount,
            uint256 invalidTransitionCount
        ) 
    {
        (
            uint256[] memory tokenIds,
            uint8[] memory previousStates,
            uint8[] memory currentStates,
            bool[] memory tokenExists,
            bool[] memory validTransitions
        ) = this.getStateTransitionBreakdown();
        
        for (uint256 i = 0; i < tokenIds.length; i++) {
            if (!tokenExists[i]) continue;
            
            uint8 prev = previousStates[i];
            uint8 curr = currentStates[i];
            
            if (!validTransitions[i]) {
                invalidTransitionCount++;
                continue;
            }
            
            // Categorize valid transitions
            if (prev == ACTIVE_AVAILABLE && curr == ACTIVE_LISTED) {
                availableToListedCount++;
            } else if (prev == ACTIVE_AVAILABLE && curr == ACTIVE_RENTED) {
                availableToRentedCount++;
            } else if (prev == ACTIVE_AVAILABLE && (curr == INACTIVE_SUBDIVIDED || curr == INACTIVE_MERGED)) {
                availableToInactiveCount++;
            } else if (prev == ACTIVE_LISTED && curr == ACTIVE_AVAILABLE) {
                listedToAvailableCount++;
            } else if (prev == ACTIVE_LISTED && curr == ACTIVE_RENTED) {
                listedToRentedCount++;
            } else if (prev == ACTIVE_RENTED && curr == ACTIVE_AVAILABLE) {
                rentedToAvailableCount++;
            } else if ((prev == INACTIVE_SUBDIVIDED || prev == INACTIVE_MERGED) && 
                       (curr == INACTIVE_SUBDIVIDED || curr == INACTIVE_MERGED)) {
                inactiveToInactiveCount++;
            }
        }
    }
    
    /**
     * @notice Helper to get state name for debugging
     * @param state The state number
     * @return stateName Human readable state name
     */
    function getStateName(uint8 state) public pure returns (string memory stateName) {
        if (state == ACTIVE_AVAILABLE) return "ACTIVE_AVAILABLE";
        if (state == ACTIVE_LISTED) return "ACTIVE_LISTED";
        if (state == ACTIVE_RENTED) return "ACTIVE_RENTED";
        if (state == INACTIVE_SUBDIVIDED) return "INACTIVE_SUBDIVIDED";
        if (state == INACTIVE_MERGED) return "INACTIVE_MERGED";
        return "UNKNOWN";
    }
}