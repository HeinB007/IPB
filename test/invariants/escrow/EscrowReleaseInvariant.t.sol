// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title EscrowReleaseInvariant - Test Invariant #2: Escrow Release Completeness
 * @notice Ensures that inactive parcels (INACTIVE_SUBDIVIDED or INACTIVE_MERGED) have no active bids
 * @dev Logic: For each tokenId, if parcel.state is INACTIVE_SUBDIVIDED or INACTIVE_MERGED:
 *      - Assert that ipb.offers(tokenId).buyer == address(0)
 *      - Assert that ipb.rentProposals(tokenId).proposer == address(0)
 *      Reasoning: An inactive parcel can never have an active bid.
 */
contract EscrowReleaseInvariant is Test {
    Handler public handler;
    IPB public ipb;
    
    address public alice;
    address public bob;
    address public charlie;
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
     * @notice Invariant #2: Escrow Release Completeness
     * @dev Checks that inactive parcels have no active offers or rent proposals
     */
    function invariant_escrowReleaseCompleteness() public view {
        uint256 nextTokenId = ipb.nextTokenId();
        
        // Iterate through all token IDs from 1 to nextTokenId - 1
        for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
            // Get parcel data
            try ipb.getParcel(tokenId) returns (
                address, uint32, uint32, uint32, uint32,
                uint8 state, address, uint64, uint64, uint120,
                uint64, string memory, string memory, string memory, string memory
            ) {
                // Check if parcel is inactive
                if (state == 3 || state == 4) { // INACTIVE_SUBDIVIDED = 3, INACTIVE_MERGED = 4
                    
                    // Check offers - should have no active offer
                    (address offerBuyer, uint128 offerAmount, uint64 offerExpiry) = ipb.offers(tokenId);
                    assertEq(
                        offerBuyer,
                        address(0),
                        string(abi.encodePacked("Invariant #2 violated: Inactive token ", vm.toString(tokenId), " has active offer"))
                    );
                    
                    // Double check that amount and expiry are also zero
                    assertEq(offerAmount, 0, "Inactive token should have zero offer amount");
                    assertEq(offerExpiry, 0, "Inactive token should have zero offer expiry");
                    
                    // Check rent proposals - should have no active rent proposal
                    (address rentProposer, uint128 rentTotalAmount, uint128 dailyRate, uint64 daysCount, uint64 rentExpiry) = ipb.rentProposals(tokenId);
                    assertEq(
                        rentProposer,
                        address(0),
                        string(abi.encodePacked("Invariant #2 violated: Inactive token ", vm.toString(tokenId), " has active rent proposal"))
                    );
                    
                    // Double check that amounts and expiry are also zero
                    assertEq(rentTotalAmount, 0, "Inactive token should have zero rent proposal total amount");
                    assertEq(rentExpiry, 0, "Inactive token should have zero rent proposal expiry");
                }
            } catch {
                // Token might not exist or might be burned - this is expected for some tokens
                // We still need to check if there are any lingering offers or rent proposals
                
                // Even for non-existent tokens, there should be no offers or rent proposals
                (address offerBuyer, uint128 offerAmt, uint64 offerExp) = ipb.offers(tokenId);
                (address rentProposer, uint128 rentTotal, uint128 rentDaily, uint64 rentDays, uint64 rentExp) = ipb.rentProposals(tokenId);
                
                // Non-existent tokens should definitely have no bids
                assertEq(offerBuyer, address(0), "Non-existent token should have no offer");
                assertEq(rentProposer, address(0), "Non-existent token should have no rent proposal");
            }
        }
    }
    
    /**
     * @notice Helper function to manually check escrow release for a specific token
     * @param tokenId The token to check
     * @return isInactive Whether the token is inactive
     * @return hasOffer Whether the token has an active offer
     * @return hasRentProposal Whether the token has an active rent proposal
     */
    function checkEscrowRelease(uint256 tokenId) 
        external 
        view 
        returns (bool isInactive, bool hasOffer, bool hasRentProposal) 
    {
        try ipb.getParcel(tokenId) returns (
            address, uint32, uint32, uint32, uint32,
            uint8 state, address, uint64, uint64, uint120,
            uint64, string memory, string memory, string memory, string memory
        ) {
            isInactive = (state == 3 || state == 4); // INACTIVE_SUBDIVIDED or INACTIVE_MERGED
        } catch {
            isInactive = true; // Non-existent tokens are considered inactive
        }
        
        (address offerBuyer, uint128 offerAmt2, uint64 offerExp2) = ipb.offers(tokenId);
        hasOffer = (offerBuyer != address(0));
        
        (address rentProposer, uint128 rentTotal2, uint128 rentDaily2, uint64 rentDays2, uint64 rentExp2) = ipb.rentProposals(tokenId);
        hasRentProposal = (rentProposer != address(0));
    }
    
    /**
     * @notice Get count of inactive tokens with violations
     * @return violationCount Number of inactive tokens that still have active bids
     */
    function getEscrowViolationCount() external view returns (uint256 violationCount) {
        uint256 nextTokenId = ipb.nextTokenId();
        
        for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
            (bool isInactive, bool hasOffer, bool hasRentProposal) = this.checkEscrowRelease(tokenId);
            
            if (isInactive && (hasOffer || hasRentProposal)) {
                violationCount++;
            }
        }
    }
}