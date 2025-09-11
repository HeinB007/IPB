// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title StatePropertyInvariant - Test Invariant #7: State-Property Consistency
 * @notice Ensures that parcel properties are consistent with their state
 * @dev Logic: For each tokenId, fetch its parcel data and implement checks:
 *      - If p.state == ACTIVE_RENTED, assert that p.tenant != address(0) and p.rentalExpiry > 0
 *      - If p.state != ACTIVE_RENTED, assert that p.tenant == address(0) and p.rentalExpiry == 0
 *      - If p.state == ACTIVE_LISTED, assert that p.listPrice > 0 and p.listExpiry > 0
 *      - If p.state != ACTIVE_LISTED, assert that p.listPrice == 0 and p.listExpiry == 0
 */
contract StatePropertyInvariant is Test {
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
     * @notice Invariant #7: State-Property Consistency
     * @dev Checks that parcel properties match their state requirements
     */
    function invariant_statePropertyConsistency() public view {
        uint256 nextTokenId = ipb.nextTokenId();
        
        // Iterate through all token IDs
        for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
            try ipb.getParcel(tokenId) returns (
                address, // owner
                uint32, uint32, uint32, uint32, // coordinates
                uint8 state, 
                address tenant, 
                uint64 rentalExpiry,
                uint64, // lastUpdated
                uint120 listPrice, 
                uint64 listExpiry, 
                string memory, string memory, string memory, string memory // metadata
            ) {
                // Check rental state consistency
                if (state == ACTIVE_RENTED) {
                    // If rented, must have tenant and rental expiry
                    assertTrue(
                        tenant != address(0),
                        string(abi.encodePacked(
                            "Invariant #7 violated: Token ", 
                            vm.toString(tokenId),
                            " is ACTIVE_RENTED but has no tenant"
                        ))
                    );
                    
                    assertGt(
                        rentalExpiry,
                        0,
                        string(abi.encodePacked(
                            "Invariant #7 violated: Token ", 
                            vm.toString(tokenId),
                            " is ACTIVE_RENTED but has zero rental expiry"
                        ))
                    );
                } else {
                    // If not rented, must not have tenant or rental expiry
                    assertEq(
                        tenant,
                        address(0),
                        string(abi.encodePacked(
                            "Invariant #7 violated: Token ", 
                            vm.toString(tokenId),
                            " is not ACTIVE_RENTED but has tenant: ",
                            vm.toString(tenant)
                        ))
                    );
                    
                    assertEq(
                        rentalExpiry,
                        0,
                        string(abi.encodePacked(
                            "Invariant #7 violated: Token ", 
                            vm.toString(tokenId),
                            " is not ACTIVE_RENTED but has rental expiry: ",
                            vm.toString(rentalExpiry)
                        ))
                    );
                }
                
                // Check listing state consistency
                if (state == ACTIVE_LISTED) {
                    // If listed, must have list price and expiry
                    assertGt(
                        listPrice,
                        0,
                        string(abi.encodePacked(
                            "Invariant #7 violated: Token ", 
                            vm.toString(tokenId),
                            " is ACTIVE_LISTED but has zero list price"
                        ))
                    );
                    
                    assertGt(
                        listExpiry,
                        0,
                        string(abi.encodePacked(
                            "Invariant #7 violated: Token ", 
                            vm.toString(tokenId),
                            " is ACTIVE_LISTED but has zero list expiry"
                        ))
                    );
                } else {
                    // If not listed, must not have list price or expiry
                    assertEq(
                        listPrice,
                        0,
                        string(abi.encodePacked(
                            "Invariant #7 violated: Token ", 
                            vm.toString(tokenId),
                            " is not ACTIVE_LISTED but has list price: ",
                            vm.toString(listPrice)
                        ))
                    );
                    
                    assertEq(
                        listExpiry,
                        0,
                        string(abi.encodePacked(
                            "Invariant #7 violated: Token ", 
                            vm.toString(tokenId),
                            " is not ACTIVE_LISTED but has list expiry: ",
                            vm.toString(listExpiry)
                        ))
                    );
                }
                
            } catch {
                // Token might not exist - this is expected for some IDs
                // Skip and continue
            }
        }
    }
    
    /**
     * @notice Check state-property consistency for a specific parcel
     * @param tokenId The token to check
     * @return exists Whether the parcel exists
     * @return state The parcel's current state
     * @return rentalConsistent Whether rental properties match state
     * @return listingConsistent Whether listing properties match state
     * @return tenant Current tenant (should be zero if not rented)
     * @return rentalExpiry Current rental expiry (should be zero if not rented)
     * @return listPrice Current list price (should be zero if not listed)
     * @return listExpiry Current list expiry (should be zero if not listed)
     */
    function checkStatePropertyConsistency(uint256 tokenId) 
        external 
        view 
        returns (
            bool exists,
            uint8 state,
            bool rentalConsistent,
            bool listingConsistent,
            address tenant,
            uint64 rentalExpiry,
            uint128 listPrice,
            uint64 listExpiry
        ) 
    {
        try ipb.getParcel(tokenId) returns (
            address, uint32, uint32, uint32, uint32,
            uint8 _state,
            address _tenant,
            uint64 _rentalExpiry,
            uint64, // lastUpdated
            uint120 _listPrice,
            uint64 _listExpiry,
            string memory, string memory, string memory, string memory
        ) {
            exists = true;
            state = _state;
            tenant = _tenant;
            rentalExpiry = _rentalExpiry;
            listPrice = _listPrice;
            listExpiry = _listExpiry;
            
            // Check rental consistency
            if (state == ACTIVE_RENTED) {
                rentalConsistent = (tenant != address(0) && rentalExpiry > 0);
            } else {
                rentalConsistent = (tenant == address(0) && rentalExpiry == 0);
            }
            
            // Check listing consistency
            if (state == ACTIVE_LISTED) {
                listingConsistent = (listPrice > 0 && listExpiry > 0);
            } else {
                listingConsistent = (listPrice == 0 && listExpiry == 0);
            }
            
        } catch {
            // Parcel doesn't exist
            return (false, 0, true, true, address(0), 0, 0, 0);
        }
    }
    
    /**
     * @notice Count state-property consistency violations
     * @return totalViolations Total number of violations
     * @return rentalViolations Number of rental consistency violations
     * @return listingViolations Number of listing consistency violations
     * @return totalParcels Total number of parcels checked
     */
    function getStatePropertyViolationCount() 
        external 
        view 
        returns (
            uint256 totalViolations,
            uint256 rentalViolations,
            uint256 listingViolations,
            uint256 totalParcels
        ) 
    {
        uint256 nextTokenId = ipb.nextTokenId();
        
        for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
            (bool exists,, bool rentalConsistent, bool listingConsistent,,,,) = this.checkStatePropertyConsistency(tokenId);
            
            if (exists) {
                totalParcels++;
                
                if (!rentalConsistent) {
                    rentalViolations++;
                    totalViolations++;
                }
                
                if (!listingConsistent) {
                    listingViolations++;
                    totalViolations++;
                }
            }
        }
    }
    
    /**
     * @notice Get detailed breakdown of all parcel states and properties
     * @return tokenIds Array of token IDs
     * @return states Array of states
     * @return tenants Array of tenants
     * @return rentalExpiries Array of rental expiries
     * @return listPrices Array of list prices
     * @return listExpiries Array of list expiries
     * @return rentalConsistencies Array of rental consistency flags
     * @return listingConsistencies Array of listing consistency flags
     */
    function getStatePropertyBreakdown() 
        external 
        view 
        returns (
            uint256[] memory tokenIds,
            uint8[] memory states,
            address[] memory tenants,
            uint64[] memory rentalExpiries,
            uint128[] memory listPrices,
            uint64[] memory listExpiries,
            bool[] memory rentalConsistencies,
            bool[] memory listingConsistencies
        ) 
    {
        uint256 nextTokenId = ipb.nextTokenId();
        
        // Count existing parcels
        uint256 existingCount = 0;
        for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
            (bool exists,,,,,,,) = this.checkStatePropertyConsistency(tokenId);
            if (exists) {
                existingCount++;
            }
        }
        
        // Collect data
        tokenIds = new uint256[](existingCount);
        states = new uint8[](existingCount);
        tenants = new address[](existingCount);
        rentalExpiries = new uint64[](existingCount);
        listPrices = new uint128[](existingCount);
        listExpiries = new uint64[](existingCount);
        rentalConsistencies = new bool[](existingCount);
        listingConsistencies = new bool[](existingCount);
        
        uint256 index = 0;
        for (uint256 tokenId = 1; tokenId < nextTokenId && index < existingCount; tokenId++) {
            (
                bool exists,
                uint8 state,
                bool rentalConsistent,
                bool listingConsistent,
                address tenant,
                uint64 rentalExpiry,
                uint128 listPrice,
                uint64 listExpiry
            ) = this.checkStatePropertyConsistency(tokenId);
            
            if (exists) {
                tokenIds[index] = tokenId;
                states[index] = state;
                tenants[index] = tenant;
                rentalExpiries[index] = rentalExpiry;
                listPrices[index] = listPrice;
                listExpiries[index] = listExpiry;
                rentalConsistencies[index] = rentalConsistent;
                listingConsistencies[index] = listingConsistent;
                index++;
            }
        }
    }
    
    /**
     * @notice Get state distribution statistics
     * @return availableCount Number of ACTIVE_AVAILABLE parcels
     * @return listedCount Number of ACTIVE_LISTED parcels
     * @return rentedCount Number of ACTIVE_RENTED parcels
     * @return subdividedCount Number of INACTIVE_SUBDIVIDED parcels
     * @return mergedCount Number of INACTIVE_MERGED parcels
     * @return totalCount Total number of parcels
     */
    function getStateDistribution() 
        external 
        view 
        returns (
            uint256 availableCount,
            uint256 listedCount,
            uint256 rentedCount,
            uint256 subdividedCount,
            uint256 mergedCount,
            uint256 totalCount
        ) 
    {
        uint256 nextTokenId = ipb.nextTokenId();
        
        for (uint256 tokenId = 1; tokenId < nextTokenId; tokenId++) {
            (bool exists, uint8 state,,,,,,) = this.checkStatePropertyConsistency(tokenId);
            
            if (exists) {
                totalCount++;
                
                if (state == ACTIVE_AVAILABLE) {
                    availableCount++;
                } else if (state == ACTIVE_LISTED) {
                    listedCount++;
                } else if (state == ACTIVE_RENTED) {
                    rentedCount++;
                } else if (state == INACTIVE_SUBDIVIDED) {
                    subdividedCount++;
                } else if (state == INACTIVE_MERGED) {
                    mergedCount++;
                }
            }
        }
    }
}