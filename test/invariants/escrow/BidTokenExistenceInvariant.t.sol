// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title BidTokenExistenceInvariant - Test Invariant #13: Bid-Token Existence Requirement
 * @notice Ensures that bids (offers and rent proposals) can only exist on minted, owned tokens
 * @dev Logic: For each tokenId, if there's an active offer or rent proposal:
 *      - ipb.ownerOf(tokenId) must not revert
 *      - ipb.ownerOf(tokenId) must not return address(0)
 *      This ensures bids can only exist on tokens that actually exist and are owned.
 */
contract BidTokenExistenceInvariant is Test {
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
     * @notice Invariant #13: Bid-Token Existence Requirement
     * @dev Checks that all active bids exist only on minted, owned tokens
     */
    function invariant_bidTokenExistenceRequirement() public view {
        uint256 nextTokenId = ipb.nextTokenId();
        
        // Check all possible token IDs
        // We check up to nextTokenId + some buffer in case of edge cases
        for (uint256 tokenId = 1; tokenId <= nextTokenId + 10; tokenId++) {
            
            // Check offers
            (address offerBuyer, uint128 offerAmount, uint64 offerExpiry) = ipb.offers(tokenId);
            if (offerBuyer != address(0)) {
                // There's an active offer, so the token must exist and be owned
                
                address tokenOwner;
                bool ownerCallSucceeded = true;
                
                try ipb.ownerOf(tokenId) returns (address owner) {
                    tokenOwner = owner;
                } catch {
                    ownerCallSucceeded = false;
                }
                
                assertTrue(
                    ownerCallSucceeded,
                    string(abi.encodePacked("Invariant #13 violated: Token ", vm.toString(tokenId), " has offer but ownerOf() reverts"))
                );
                
                assertTrue(
                    tokenOwner != address(0),
                    string(abi.encodePacked("Invariant #13 violated: Token ", vm.toString(tokenId), " has offer but owner is address(0)"))
                );
                
                // Additional checks for offer validity
                assertTrue(offerAmount > 0, "Active offer should have positive amount");
                assertTrue(offerExpiry > 0, "Active offer should have positive expiry");
            }
            
            // Check rent proposals
            (address rentProposer, uint128 rentTotalAmount, uint128 rentDailyRate, uint64 rentDaysCount, uint64 rentExpiry) = ipb.rentProposals(tokenId);
            if (rentProposer != address(0)) {
                // There's an active rent proposal, so the token must exist and be owned
                
                address tokenOwner;
                bool ownerCallSucceeded = true;
                
                try ipb.ownerOf(tokenId) returns (address owner) {
                    tokenOwner = owner;
                } catch {
                    ownerCallSucceeded = false;
                }
                
                assertTrue(
                    ownerCallSucceeded,
                    string(abi.encodePacked("Invariant #13 violated: Token ", vm.toString(tokenId), " has rent proposal but ownerOf() reverts"))
                );
                
                assertTrue(
                    tokenOwner != address(0),
                    string(abi.encodePacked("Invariant #13 violated: Token ", vm.toString(tokenId), " has rent proposal but owner is address(0)"))
                );
                
                // Additional checks for rent proposal validity
                assertTrue(rentTotalAmount > 0, "Active rent proposal should have positive total amount");
                assertTrue(rentDailyRate > 0, "Active rent proposal should have positive daily rate");
                assertTrue(rentDaysCount > 0, "Active rent proposal should have positive days count");
                assertTrue(rentExpiry > 0, "Active rent proposal should have positive expiry");
            }
        }
    }
    
    /**
     * @notice Helper function to check bid existence for a specific token
     * @param tokenId The token to check
     * @return hasOffer Whether the token has an active offer
     * @return hasRentProposal Whether the token has an active rent proposal
     * @return tokenExists Whether the token exists (ownerOf doesn't revert)
     * @return tokenOwner The owner of the token (address(0) if doesn't exist)
     */
    function checkBidTokenExistence(uint256 tokenId) 
        external 
        view 
        returns (bool hasOffer, bool hasRentProposal, bool tokenExists, address tokenOwner) 
    {
        // Check offers
        (address offerBuyer, uint128 offerAmt, uint64 offerExp) = ipb.offers(tokenId);
        hasOffer = (offerBuyer != address(0));
        
        // Check rent proposals
        (address rentProposer, uint128 rentTotal, uint128 rentDaily, uint64 rentDays, uint64 rentExp) = ipb.rentProposals(tokenId);
        hasRentProposal = (rentProposer != address(0));
        
        // Check token existence
        try ipb.ownerOf(tokenId) returns (address owner) {
            tokenExists = true;
            tokenOwner = owner;
        } catch {
            tokenExists = false;
            tokenOwner = address(0);
        }
    }
    
    /**
     * @notice Get count of violations where bids exist on non-existent tokens
     * @return violationCount Number of tokens with bids but no valid owner
     */
    function getBidExistenceViolationCount() external view returns (uint256 violationCount) {
        uint256 nextTokenId = ipb.nextTokenId();
        
        // Check a reasonable range of token IDs
        for (uint256 tokenId = 1; tokenId <= nextTokenId + 10; tokenId++) {
            (bool hasOffer, bool hasRentProposal, bool tokenExists, address tokenOwner) = this.checkBidTokenExistence(tokenId);
            
            // Violation if there's a bid but token doesn't exist or has no owner
            if ((hasOffer || hasRentProposal) && (!tokenExists || tokenOwner == address(0))) {
                violationCount++;
            }
        }
    }
    
    /**
     * @notice Get detailed information about all active bids
     * @return tokenIds Array of token IDs with active bids
     * @return hasOffers Array indicating which tokens have offers
     * @return hasRentProposals Array indicating which tokens have rent proposals
     * @return tokenExistences Array indicating which tokens exist
     * @return tokenOwners Array of token owners
     */
    function getAllActiveBidsInfo() 
        external 
        view 
        returns (
            uint256[] memory tokenIds,
            bool[] memory hasOffers,
            bool[] memory hasRentProposals,
            bool[] memory tokenExistences,
            address[] memory tokenOwners
        ) 
    {
        uint256 nextTokenId = ipb.nextTokenId();
        uint256 maxCheck = nextTokenId + 10;
        
        // First pass: count active bids
        uint256 activeBidCount = 0;
        for (uint256 tokenId = 1; tokenId <= maxCheck; tokenId++) {
            (address offerBuyer, uint128 offerAmt2, uint64 offerExp2) = ipb.offers(tokenId);
            (address rentProposer, uint128 rentTotal2, uint128 rentDaily2, uint64 rentDays2, uint64 rentExp2) = ipb.rentProposals(tokenId);
            
            if (offerBuyer != address(0) || rentProposer != address(0)) {
                activeBidCount++;
            }
        }
        
        // Second pass: collect data
        tokenIds = new uint256[](activeBidCount);
        hasOffers = new bool[](activeBidCount);
        hasRentProposals = new bool[](activeBidCount);
        tokenExistences = new bool[](activeBidCount);
        tokenOwners = new address[](activeBidCount);
        
        uint256 index = 0;
        for (uint256 tokenId = 1; tokenId <= maxCheck && index < activeBidCount; tokenId++) {
            (bool hasOffer, bool hasRentProposal, bool tokenExists, address tokenOwner) = this.checkBidTokenExistence(tokenId);
            
            if (hasOffer || hasRentProposal) {
                tokenIds[index] = tokenId;
                hasOffers[index] = hasOffer;
                hasRentProposals[index] = hasRentProposal;
                tokenExistences[index] = tokenExists;
                tokenOwners[index] = tokenOwner;
                index++;
            }
        }
    }
}