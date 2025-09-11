// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title ZeroAddressInvariant - Test Invariant #17: Zero Address Consistency
 * @notice Ensures that critical system addresses are never zero
 * @dev Logic:
 *      - Assert that ipb.admin() != address(0)
 *      - Assert that ipb.feeRecipient() != address(0)  
 *      - For active parcels, assert that ipb.ownerOf(tokenId) != address(0)
 */
contract ZeroAddressInvariant is Test {
    Handler public handler;
    IPB public ipb;
    
    // ACTIVE states as defined in IPB contract
    uint8 public constant ACTIVE_AVAILABLE = 0;
    uint8 public constant ACTIVE_LISTED = 1;
    uint8 public constant ACTIVE_RENTED = 2;
    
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
     * @notice Invariant #17: Zero Address Consistency
     * @dev Checks that critical addresses are never zero
     */
    function invariant_zeroAddressConsistency() public view {
        // Check admin is not zero address
        address admin = ipb.admin();
        assertTrue(
            admin != address(0),
            "Invariant #17 violated: Admin address is zero"
        );
        
        // Check fee recipient is not zero address
        address currentFeeRecipient = ipb.feeRecipient();
        assertTrue(
            currentFeeRecipient != address(0),
            "Invariant #17 violated: Fee recipient address is zero"
        );
        
        // Check that all active parcels have non-zero owners
        uint256 nextTokenId = ipb.nextTokenId();
        
        for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
            try ipb.getParcel(tokenId) returns (
                address, uint32, uint32, uint32, uint32,
                uint8 state, address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                // Only check active parcels
                if (state == ACTIVE_AVAILABLE || state == ACTIVE_LISTED || state == ACTIVE_RENTED) {
                    try ipb.ownerOf(tokenId) returns (address owner) {
                        assertTrue(
                            owner != address(0),
                            string(abi.encodePacked(
                                "Invariant #17 violated: Active token ",
                                vm.toString(tokenId),
                                " has zero address owner"
                            ))
                        );
                    } catch {
                        // If ownerOf reverts for an active parcel, that's a violation
                        assertTrue(
                            false,
                            string(abi.encodePacked(
                                "Invariant #17 violated: ownerOf() reverted for active token ",
                                vm.toString(tokenId)
                            ))
                        );
                    }
                }
            } catch {
                // Token might not exist - this is expected for some IDs
                // Skip and continue
            }
        }
    }
    
    /**
     * @notice Check zero address consistency for system addresses
     * @return adminValid Whether admin address is non-zero
     * @return feeRecipientValid Whether fee recipient is non-zero
     * @return adminAddress Current admin address
     * @return feeRecipientAddress Current fee recipient address
     */
    function checkSystemAddresses() 
        external 
        view 
        returns (
            bool adminValid,
            bool feeRecipientValid,
            address adminAddress,
            address feeRecipientAddress
        ) 
    {
        adminAddress = ipb.admin();
        feeRecipientAddress = ipb.feeRecipient();
        
        adminValid = (adminAddress != address(0));
        feeRecipientValid = (feeRecipientAddress != address(0));
    }
    
    /**
     * @notice Check zero address consistency for token ownership
     * @return totalActiveTokens Number of active tokens
     * @return validOwnershipCount Number of active tokens with valid owners
     * @return zeroOwnerCount Number of active tokens with zero address owners
     * @return ownershipReverts Number of active tokens where ownerOf() reverts
     */
    function checkTokenOwnership() 
        external 
        view 
        returns (
            uint256 totalActiveTokens,
            uint256 validOwnershipCount,
            uint256 zeroOwnerCount,
            uint256 ownershipReverts
        ) 
    {
        uint256 nextTokenId = ipb.nextTokenId();
        
        for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
            try ipb.getParcel(tokenId) returns (
                address, uint32, uint32, uint32, uint32,
                uint8 state, address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                // Only check active parcels
                if (state == ACTIVE_AVAILABLE || state == ACTIVE_LISTED || state == ACTIVE_RENTED) {
                    totalActiveTokens++;
                    
                    try ipb.ownerOf(tokenId) returns (address owner) {
                        if (owner == address(0)) {
                            zeroOwnerCount++;
                        } else {
                            validOwnershipCount++;
                        }
                    } catch {
                        ownershipReverts++;
                    }
                }
            } catch {
                // Token doesn't exist - skip
            }
        }
    }
    
    /**
     * @notice Get detailed zero address violation information
     * @return systemViolations Whether system addresses have violations
     * @return tokenViolations Whether token ownership has violations
     * @return violatingTokenIds Array of token IDs with zero address issues
     * @return totalViolations Total number of violations found
     */
    function getZeroAddressViolations() 
        external 
        view 
        returns (
            bool systemViolations,
            bool tokenViolations,
            uint256[] memory violatingTokenIds,
            uint256 totalViolations
        ) 
    {
        // Check system addresses
        (bool adminValid, bool feeRecipientValid,,) = this.checkSystemAddresses();
        systemViolations = (!adminValid || !feeRecipientValid);
        
        if (systemViolations) {
            totalViolations += (!adminValid ? 1 : 0) + (!feeRecipientValid ? 1 : 0);
        }
        
        // Check token ownership
        uint256 nextTokenId = ipb.nextTokenId();
        uint256[] memory tempViolatingIds = new uint256[](nextTokenId);
        uint256 violatingCount = 0;
        
        for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
            try ipb.getParcel(tokenId) returns (
                address, uint32, uint32, uint32, uint32,
                uint8 state, address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                if (state == ACTIVE_AVAILABLE || state == ACTIVE_LISTED || state == ACTIVE_RENTED) {
                    try ipb.ownerOf(tokenId) returns (address owner) {
                        if (owner == address(0)) {
                            tempViolatingIds[violatingCount] = tokenId;
                            violatingCount++;
                        }
                    } catch {
                        // ownerOf() revert is also a violation for active tokens
                        tempViolatingIds[violatingCount] = tokenId;
                        violatingCount++;
                    }
                }
            } catch {
                // Skip non-existent tokens
            }
        }
        
        tokenViolations = (violatingCount > 0);
        totalViolations += violatingCount;
        
        // Create properly sized array
        violatingTokenIds = new uint256[](violatingCount);
        for (uint256 i = 0; i < violatingCount; i++) {
            violatingTokenIds[i] = tempViolatingIds[i];
        }
    }
    
    /**
     * @notice Comprehensive zero address check
     * @return isValid Whether all zero address invariants hold
     * @return adminAddress Current admin address
     * @return feeRecipientAddress Current fee recipient address
     * @return activeTokensWithValidOwners Number of active tokens with non-zero owners
     * @return activeTokensWithZeroOwners Number of active tokens with zero owners
     * @return totalActiveTokens Total number of active tokens
     */
    function validateZeroAddressInvariant() 
        external 
        view 
        returns (
            bool isValid,
            address adminAddress,
            address feeRecipientAddress,
            uint256 activeTokensWithValidOwners,
            uint256 activeTokensWithZeroOwners,
            uint256 totalActiveTokens
        ) 
    {
        // Check system addresses
        (bool adminValid, bool feeRecipientValid, address admin, address feeRec) = this.checkSystemAddresses();
        adminAddress = admin;
        feeRecipientAddress = feeRec;
        
        // Check token ownership
        (uint256 totalActive, uint256 validOwnership, uint256 zeroOwners, uint256 reverts) = this.checkTokenOwnership();
        totalActiveTokens = totalActive;
        activeTokensWithValidOwners = validOwnership;
        activeTokensWithZeroOwners = zeroOwners + reverts; // Both are violations
        
        isValid = adminValid && feeRecipientValid && (activeTokensWithZeroOwners == 0);
    }
}