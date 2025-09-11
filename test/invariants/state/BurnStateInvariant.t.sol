// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title BurnStateInvariant - Test Invariant #9: Burn-State Bidirectionality
 * @notice Ensures bidirectional consistency between token ownership and parcel state
 * @dev Logic: For each tokenId:
 *      - Get ownerOf(tokenId) (handle reverts for burned tokens)
 *      - Get parcel.state
 *      - Assert that (owner == address(0)) == (state == INACTIVE_SUBDIVIDED || state == INACTIVE_MERGED)
 *      
 *      This single boolean comparison checks the rule in both directions:
 *      - If owner is address(0), then state must be inactive
 *      - If state is inactive, then owner must be address(0)
 */
contract BurnStateInvariant is Test {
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
     * @notice Invariant #9: Burn-State Bidirectionality
     * @dev Checks bidirectional consistency between token ownership and parcel state
     */
    function invariant_burnStateBidirectionality() public view {
        uint256 nextTokenId = ipb.nextTokenId();
        
        // Check a reasonable range including some buffer for edge cases
        for (uint256 tokenId = 1; tokenId <= nextTokenId + 10; tokenId++) {
            // Get token owner (handle burned tokens)
            address tokenOwner;
            bool ownerExists = true;
            
            try ipb.ownerOf(tokenId) returns (address owner) {
                tokenOwner = owner;
            } catch {
                // Token is burned or doesn't exist
                ownerExists = false;
                tokenOwner = address(0);
            }
            
            // Get parcel state
            uint8 parcelState;
            bool parcelExists = true;
            
            try ipb.getParcel(tokenId) returns (
                address, uint32, uint32, uint32, uint32,
                uint8 state, address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                parcelState = state;
            } catch {
                // Parcel doesn't exist - this might be expected for some tokens
                parcelExists = false;
                parcelState = INACTIVE_SUBDIVIDED; // Default to inactive for comparison
            }
            
            // The core invariant: bidirectional consistency
            bool ownerIsZero = (tokenOwner == address(0));
            bool stateIsInactive = (parcelState == INACTIVE_SUBDIVIDED || parcelState == INACTIVE_MERGED);
            
            // Both conditions should be equivalent
            assertEq(
                ownerIsZero,
                stateIsInactive,
                string(abi.encodePacked(
                    "Invariant #9 violated for token ", vm.toString(tokenId), ": ",
                    "Owner is ", vm.toString(tokenOwner),
                    " (zero: ", ownerIsZero ? "true" : "false", "), ",
                    "State is ", vm.toString(parcelState),
                    " (inactive: ", stateIsInactive ? "true" : "false", ")"
                ))
            );
            
            // Additional consistency checks
            if (ownerExists && parcelExists) {
                if (tokenOwner != address(0)) {
                    // If token has owner, parcel must be active
                    assertTrue(
                        parcelState == ACTIVE_AVAILABLE || 
                        parcelState == ACTIVE_LISTED || 
                        parcelState == ACTIVE_RENTED,
                        string(abi.encodePacked(
                            "Token ", vm.toString(tokenId), 
                            " has owner but parcel is not active (state: ", vm.toString(parcelState), ")"
                        ))
                    );
                }
                
                if (parcelState == INACTIVE_SUBDIVIDED || parcelState == INACTIVE_MERGED) {
                    // If parcel is inactive, token must be burned
                    assertEq(
                        tokenOwner,
                        address(0),
                        string(abi.encodePacked(
                            "Token ", vm.toString(tokenId), 
                            " has inactive parcel but is owned by ", vm.toString(tokenOwner)
                        ))
                    );
                }
            }
        }
    }
    
    /**
     * @notice Check burn-state consistency for a specific token
     * @param tokenId The token to check
     * @return ownerExists Whether ownerOf() succeeds
     * @return tokenOwner The owner address (address(0) if burned)
     * @return parcelExists Whether getParcel() succeeds  
     * @return parcelState The parcel state
     * @return isConsistent Whether the invariant holds for this token
     */
    function checkBurnStateConsistency(uint256 tokenId) 
        external 
        view 
        returns (
            bool ownerExists,
            address tokenOwner,
            bool parcelExists,
            uint8 parcelState,
            bool isConsistent
        ) 
    {
        // Check token ownership
        try ipb.ownerOf(tokenId) returns (address owner) {
            ownerExists = true;
            tokenOwner = owner;
        } catch {
            ownerExists = false;
            tokenOwner = address(0);
        }
        
        // Check parcel existence and state
        try ipb.getParcel(tokenId) returns (
            address, uint32, uint32, uint32, uint32,
            uint8 state, address, uint64, uint64, uint120, uint64,
            string memory, string memory, string memory, string memory
        ) {
            parcelExists = true;
            parcelState = state;
        } catch {
            parcelExists = false;
            parcelState = INACTIVE_SUBDIVIDED; // Default assumption
        }
        
        // Check consistency
        bool ownerIsZero = (tokenOwner == address(0));
        bool stateIsInactive = (parcelState == INACTIVE_SUBDIVIDED || parcelState == INACTIVE_MERGED);
        isConsistent = (ownerIsZero == stateIsInactive);
    }
    
    /**
     * @notice Count burn-state consistency violations
     * @return violationCount Number of tokens that violate the invariant
     * @return burnedTokensWithActiveState Number of burned tokens with active parcel state
     * @return ownedTokensWithInactiveState Number of owned tokens with inactive parcel state
     * @return totalTokensChecked Total number of tokens checked
     */
    function getBurnStateViolationCount() 
        external 
        view 
        returns (
            uint256 violationCount,
            uint256 burnedTokensWithActiveState,
            uint256 ownedTokensWithInactiveState,
            uint256 totalTokensChecked
        ) 
    {
        uint256 nextTokenId = ipb.nextTokenId();
        
        for (uint256 tokenId = 1; tokenId <= nextTokenId + 10; tokenId++) {
            totalTokensChecked++;
            
            (bool ownerExists, address tokenOwner, bool parcelExists, uint8 parcelState, bool isConsistent) = 
                this.checkBurnStateConsistency(tokenId);
            
            if (!isConsistent) {
                violationCount++;
                
                bool ownerIsZero = (tokenOwner == address(0));
                bool stateIsInactive = (parcelState == INACTIVE_SUBDIVIDED || parcelState == INACTIVE_MERGED);
                
                if (ownerIsZero && !stateIsInactive) {
                    burnedTokensWithActiveState++;
                }
                
                if (!ownerIsZero && stateIsInactive) {
                    ownedTokensWithInactiveState++;
                }
            }
        }
    }
    
    /**
     * @notice Get detailed burn-state information for all tokens
     * @return tokenIds Array of token IDs checked
     * @return ownerStatuses Array indicating if ownerOf succeeds
     * @return tokenOwners Array of token owners
     * @return parcelStatuses Array indicating if getParcel succeeds
     * @return parcelStates Array of parcel states
     * @return consistencyFlags Array indicating consistency for each token
     */
    function getBurnStateBreakdown() 
        external 
        view 
        returns (
            uint256[] memory tokenIds,
            bool[] memory ownerStatuses,
            address[] memory tokenOwners,
            bool[] memory parcelStatuses,
            uint8[] memory parcelStates,
            bool[] memory consistencyFlags
        ) 
    {
        uint256 nextTokenId = ipb.nextTokenId();
        uint256 tokenCount = nextTokenId + 10; // Check some buffer tokens
        
        tokenIds = new uint256[](tokenCount);
        ownerStatuses = new bool[](tokenCount);
        tokenOwners = new address[](tokenCount);
        parcelStatuses = new bool[](tokenCount);
        parcelStates = new uint8[](tokenCount);
        consistencyFlags = new bool[](tokenCount);
        
        for (uint256 i = 0; i < tokenCount; i++) {
            uint256 tokenId = i + 1;
            tokenIds[i] = tokenId;
            
            (
                bool ownerExists,
                address tokenOwner,
                bool parcelExists,
                uint8 parcelState,
                bool isConsistent
            ) = this.checkBurnStateConsistency(tokenId);
            
            ownerStatuses[i] = ownerExists;
            tokenOwners[i] = tokenOwner;
            parcelStatuses[i] = parcelExists;
            parcelStates[i] = parcelState;
            consistencyFlags[i] = isConsistent;
        }
    }
    
    /**
     * @notice Get statistics about token/parcel existence patterns
     * @return ownedActiveCount Tokens that are owned and have active parcels (expected)
     * @return burnedInactiveCount Tokens that are burned and have inactive parcels (expected)
     * @return ownedInactiveCount Tokens that are owned but have inactive parcels (violation)
     * @return burnedActiveCount Tokens that are burned but have active parcels (violation)
     * @return ownerExistsParcelMissingCount Tokens where owner exists but parcel is missing
     * @return parcelExistsOwnerMissingCount Tokens where parcel exists but owner is missing
     */
    function getBurnStateStatistics() 
        external 
        view 
        returns (
            uint256 ownedActiveCount,
            uint256 burnedInactiveCount,
            uint256 ownedInactiveCount,
            uint256 burnedActiveCount,
            uint256 ownerExistsParcelMissingCount,
            uint256 parcelExistsOwnerMissingCount
        ) 
    {
        uint256 nextTokenId = ipb.nextTokenId();
        
        for (uint256 tokenId = 1; tokenId <= nextTokenId + 10; tokenId++) {
            (bool ownerExists, address tokenOwner, bool parcelExists, uint8 parcelState,) = 
                this.checkBurnStateConsistency(tokenId);
            
            bool hasOwner = (tokenOwner != address(0));
            bool isActive = (parcelState == ACTIVE_AVAILABLE || parcelState == ACTIVE_LISTED || parcelState == ACTIVE_RENTED);
            bool isInactive = (parcelState == INACTIVE_SUBDIVIDED || parcelState == INACTIVE_MERGED);
            
            if (hasOwner && isActive) {
                ownedActiveCount++;
            } else if (!hasOwner && isInactive) {
                burnedInactiveCount++;
            } else if (hasOwner && isInactive) {
                ownedInactiveCount++; // Violation
            } else if (!hasOwner && isActive) {
                burnedActiveCount++; // Violation
            }
            
            if (ownerExists && !parcelExists) {
                ownerExistsParcelMissingCount++;
            }
            
            if (!ownerExists && parcelExists) {
                parcelExistsOwnerMissingCount++;
            }
        }
    }
}