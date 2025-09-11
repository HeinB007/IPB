// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title OwnershipBalanceInvariant - Test Invariant #11: Ownership & Balance Integrity
 * @notice Ensures that ERC721 balanceOf() matches actual token ownership counts
 * @dev Logic:
 *      1. Create a temporary mapping: mapping(address => uint256) memory actualBalances
 *      2. Iterate through all token IDs from 1 to ipb.nextTokenId()
 *      3. For each tokenId, get its owner. If owner != address(0), increment actualBalances[owner]
 *      4. Iterate through all known user addresses (tracked by Handler)
 *      5. For each user, assert that ipb.balanceOf(user) == actualBalances[user]
 */
contract OwnershipBalanceInvariant is Test {
    Handler public handler;
    IPB public ipb;
    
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
     * @notice Invariant #11: Ownership & Balance Integrity
     * @dev Checks that balanceOf() returns match actual token ownership counts
     */
    function invariant_ownershipBalanceIntegrity() public view {
        // Get all tracked users
        address[] memory users = handler.getTrackedUsers();
        
        // Calculate actual balances by counting owned tokens
        uint256 nextTokenId = ipb.nextTokenId();
        
        // Check that balanceOf matches actual counts for all tracked users
        for (uint256 i = 0; i < users.length; i++) {
            address user = users[i];
            uint256 reportedBalance = ipb.balanceOf(user);
            uint256 actualBalance = 0;
            
            // Count tokens owned by this user
            for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
                try ipb.ownerOf(tokenId) returns (address owner) {
                    if (owner == user) {
                        actualBalance++;
                    }
                } catch {
                    // Token is burned or doesn't exist - skip
                }
            }
            
            assertEq(
                reportedBalance,
                actualBalance,
                string(abi.encodePacked(
                    "Invariant #11 violated: User ", vm.toString(user),
                    " has balanceOf() = ", vm.toString(reportedBalance),
                    " but actually owns ", vm.toString(actualBalance), " tokens"
                ))
            );
        }
        
        // Additional check: ensure no untracked addresses have tokens
        // This helps catch if tokens are owned by addresses not in our tracking
        uint256 totalTrackedBalance = 0;
        for (uint256 i = 0; i < users.length; i++) {
            totalTrackedBalance += ipb.balanceOf(users[i]);
        }
        
        // Count total existing tokens
        uint256 totalExistingTokens = 0;
        for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
            try ipb.ownerOf(tokenId) returns (address owner) {
                if (owner != address(0)) {
                    totalExistingTokens++;
                }
            } catch {
                // Token is burned or doesn't exist - skip
            }
        }
        
        assertEq(
            totalTrackedBalance,
            totalExistingTokens,
            "Total tracked balances don't match total existing tokens - some tokens may be owned by untracked addresses"
        );
    }
    
    /**
     * @notice Check ownership balance integrity for a specific user
     * @param user The user address to check
     * @return reportedBalance The balance returned by balanceOf()
     * @return actualBalance The actual count of owned tokens
     * @return ownedTokens Array of token IDs owned by the user
     * @return isConsistent Whether reported and actual balances match
     */
    function checkUserOwnershipBalance(address user) 
        external 
        view 
        returns (
            uint256 reportedBalance,
            uint256 actualBalance,
            uint256[] memory ownedTokens,
            bool isConsistent
        ) 
    {
        reportedBalance = ipb.balanceOf(user);
        
        // Count actual owned tokens and collect their IDs
        uint256 nextTokenId = ipb.nextTokenId();
        uint256[] memory tempTokens = new uint256[](nextTokenId);
        uint256 count = 0;
        
        for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
            try ipb.ownerOf(tokenId) returns (address owner) {
                if (owner == user) {
                    tempTokens[count] = tokenId;
                    count++;
                }
            } catch {
                // Token is burned or doesn't exist - skip
            }
        }
        
        actualBalance = count;
        isConsistent = (reportedBalance == actualBalance);
        
        // Create properly sized array
        ownedTokens = new uint256[](count);
        for (uint256 i = 0; i < count; i++) {
            ownedTokens[i] = tempTokens[i];
        }
    }
    
    /**
     * @notice Get ownership balance statistics for all tracked users
     * @return users Array of user addresses
     * @return reportedBalances Array of balanceOf() results
     * @return actualBalances Array of actual token counts
     * @return consistencyFlags Array indicating if balances match
     * @return totalReported Sum of all reported balances
     * @return totalActual Sum of all actual balances
     */
    function getOwnershipBalanceBreakdown() 
        external 
        view 
        returns (
            address[] memory users,
            uint256[] memory reportedBalances,
            uint256[] memory actualBalances,
            bool[] memory consistencyFlags,
            uint256 totalReported,
            uint256 totalActual
        ) 
    {
        users = handler.getTrackedUsers();
        uint256 userCount = users.length;
        
        reportedBalances = new uint256[](userCount);
        actualBalances = new uint256[](userCount);
        consistencyFlags = new bool[](userCount);
        
        for (uint256 i = 0; i < userCount; i++) {
            (
                uint256 reported,
                uint256 actual,
                ,
                bool consistent
            ) = this.checkUserOwnershipBalance(users[i]);
            
            reportedBalances[i] = reported;
            actualBalances[i] = actual;
            consistencyFlags[i] = consistent;
            
            totalReported += reported;
            totalActual += actual;
        }
    }
    
    /**
     * @notice Count ownership balance violations
     * @return violationCount Number of users with mismatched balances
     * @return totalUsers Total number of tracked users
     * @return overReportedCount Users with higher reported than actual balance
     * @return underReportedCount Users with lower reported than actual balance
     */
    function getOwnershipBalanceViolationCount() 
        external 
        view 
        returns (
            uint256 violationCount,
            uint256 totalUsers,
            uint256 overReportedCount,
            uint256 underReportedCount
        ) 
    {
        address[] memory users = handler.getTrackedUsers();
        totalUsers = users.length;
        
        for (uint256 i = 0; i < users.length; i++) {
            (uint256 reported, uint256 actual,, bool consistent) = this.checkUserOwnershipBalance(users[i]);
            
            if (!consistent) {
                violationCount++;
                
                if (reported > actual) {
                    overReportedCount++;
                } else {
                    underReportedCount++;
                }
            }
        }
    }
    
    /**
     * @notice Get token distribution statistics
     * @return totalTokens Total number of tokens that should exist
     * @return existingTokens Number of tokens that actually exist (have owners)
     * @return burnedTokens Number of tokens that are burned
     * @return ownershipAccountedTokens Number of tokens accounted for in user balances
     */
    function getTokenDistributionStats() 
        external 
        view 
        returns (
            uint256 totalTokens,
            uint256 existingTokens,
            uint256 burnedTokens,
            uint256 ownershipAccountedTokens
        ) 
    {
        uint256 nextTokenId = ipb.nextTokenId();
        totalTokens = nextTokenId - 1; // Tokens are 1-indexed
        
        // Count existing tokens
        for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
            try ipb.ownerOf(tokenId) returns (address owner) {
                if (owner != address(0)) {
                    existingTokens++;
                }
            } catch {
                burnedTokens++;
            }
        }
        
        // Count tokens accounted for in tracked user balances
        address[] memory users = handler.getTrackedUsers();
        for (uint256 i = 0; i < users.length; i++) {
            ownershipAccountedTokens += ipb.balanceOf(users[i]);
        }
    }
    
    /**
     * @notice Find tokens owned by untracked addresses
     * @return untrackedOwners Array of addresses that own tokens but aren't tracked
     * @return untrackedTokenIds Array of token IDs owned by untracked addresses
     * @return untrackedCount Number of tokens owned by untracked addresses
     */
    function findUntrackedOwnerships() 
        external 
        view 
        returns (
            address[] memory untrackedOwners,
            uint256[] memory untrackedTokenIds,
            uint256 untrackedCount
        ) 
    {
        uint256 nextTokenId = ipb.nextTokenId();
        address[] memory trackedUsers = handler.getTrackedUsers();
        
        // Find untracked ownerships
        address[] memory tempOwners = new address[](nextTokenId);
        uint256[] memory tempTokenIds = new uint256[](nextTokenId);
        uint256 count = 0;
        
        for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
            try ipb.ownerOf(tokenId) returns (address owner) {
                if (owner != address(0) && !_isTrackedUser(owner, trackedUsers)) {
                    tempOwners[count] = owner;
                    tempTokenIds[count] = tokenId;
                    count++;
                }
            } catch {
                // Token is burned or doesn't exist - skip
            }
        }
        
        untrackedCount = count;
        untrackedOwners = new address[](count);
        untrackedTokenIds = new uint256[](count);
        
        for (uint256 i = 0; i < count; i++) {
            untrackedOwners[i] = tempOwners[i];
            untrackedTokenIds[i] = tempTokenIds[i];
        }
    }
    
    /**
     * @notice Comprehensive ownership validation
     * @return isValid Whether all ownership invariants hold
     * @return totalSupply Total number of existing tokens
     * @return trackedSupply Number of tokens owned by tracked users
     * @return untrackedSupply Number of tokens owned by untracked users
     * @return balanceMismatches Number of users with balance mismatches
     */
    function validateCompleteOwnership() 
        external 
        view 
        returns (
            bool isValid,
            uint256 totalSupply,
            uint256 trackedSupply,
            uint256 untrackedSupply,
            uint256 balanceMismatches
        ) 
    {
        (,,, totalSupply) = this.getTokenDistributionStats();
        (,, untrackedSupply) = this.findUntrackedOwnerships();
        (balanceMismatches,,,) = this.getOwnershipBalanceViolationCount();
        
        trackedSupply = totalSupply - untrackedSupply;
        
        isValid = (balanceMismatches == 0 && untrackedSupply == 0);
    }
    
    /**
     * @notice Helper function to check if a user is in tracked users array
     * @param user The user address to check
     * @param trackedUsers Array of tracked users
     * @return isTracked Whether the user is tracked
     */
    function _isTrackedUser(address user, address[] memory trackedUsers) private pure returns (bool isTracked) {
        for (uint256 i = 0; i < trackedUsers.length; i++) {
            if (trackedUsers[i] == user) {
                return true;
            }
        }
        return false;
    }
}