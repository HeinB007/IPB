// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test} from "forge-std/Test.sol";
import "../../contracts/IPB_Heavy/IPBMax.sol";

/**
 * @title Handler - Base handler for IPB invariant testing
 * @notice Provides state tracking and random call generation for comprehensive invariant testing
 * @dev This handler tracks all necessary state for the IPB contract invariants including:
 *      - All user addresses that have interacted with the contract
 *      - All token IDs that have been created
 *      - Previous states for transitional invariants
 *      - Fee tracking for conservation invariants
 */
contract Handler is Test {
    IPB public ipb;
    
    // Test actors
    address public alice;
    address public bob;
    address public charlie;
    address public feeRecipient;
    
    // State tracking arrays
    address[] public users;
    uint256[] public tokenIds;
    
    // State tracking mappings
    mapping(address => bool) public isTrackedUser;
    mapping(uint256 => bool) public isTrackedToken;
    mapping(uint256 => uint8) public previousState; // For lifecycle invariant
    
    // Fee tracking for transitional invariants
    mapping(bytes32 => uint256) public preCallCredits;
    mapping(bytes32 => uint256) public preCallBalance;
    uint256 public preCallTokenId;
    
    // Operation counters for debugging
    uint256 public totalCalls;
    uint256 public successfulCalls;
    
    // Constants for random generation
    uint256 public constant MAX_USERS = 10;
    uint256 public constant MAX_AMOUNT = 100_000e18;
    uint256 public constant MIN_AMOUNT = 1e18;
    
    constructor(IPB _ipb) {
        ipb = _ipb;
        alice = makeAddr("alice");
        bob = makeAddr("bob");
        charlie = makeAddr("charlie");
        feeRecipient = makeAddr("feeRecipient");
        
        // Add initial users to tracking
        _trackUser(alice);
        _trackUser(bob);
        _trackUser(charlie);
        _trackUser(feeRecipient);
        
        // Add genesis token
        _trackToken(1);
        
        // Setup POL balances
        _setupPOL();
    }
    
    function _setupPOL() internal {
        // Give users plenty of POL
        vm.deal(alice, 10_000_000e18);
        vm.deal(bob, 10_000_000e18);
        vm.deal(charlie, 10_000_000e18);
        vm.deal(feeRecipient, 10_000_000e18);
    }
    
    // ========= State Tracking Functions =========
    
    function _trackUser(address user) internal {
        if (!isTrackedUser[user]) {
            users.push(user);
            isTrackedUser[user] = true;
        }
    }
    
    function _trackToken(uint256 tokenId) internal {
        if (!isTrackedToken[tokenId]) {
            tokenIds.push(tokenId);
            isTrackedToken[tokenId] = true;
        }
    }
    
    // ========= Random Helper Functions =========
    
    function _getRandomUser(uint256 seed) internal view returns (address) {
        return users[seed % users.length];
    }
    
    function _getRandomToken(uint256 seed) internal view returns (uint256) {
        return tokenIds[seed % tokenIds.length];
    }
    
    function _getRandomAmount(uint256 seed) internal pure returns (uint128) {
        return uint128(bound(seed, MIN_AMOUNT, MAX_AMOUNT));
    }
    
    function _getRandomExpiry(uint256 seed) internal view returns (uint64) {
        return uint64(block.timestamp + bound(seed, 1 hours, 30 days));
    }
    
    // ========= Handler Functions for Fuzzing =========
    
    function makeOffer(uint256 tokenSeed, uint256 userSeed, uint256 amountSeed) public {
        totalCalls++;
        
        uint256 tokenId = _getRandomToken(tokenSeed);
        address user = _getRandomUser(userSeed);
        uint128 amount = _getRandomAmount(amountSeed);
        uint64 expiry = _getRandomExpiry(amountSeed);
        
        // Skip if user is owner (self-action prohibition)
        try ipb.ownerOf(tokenId) returns (address owner) {
            if (owner == user) return;
        } catch {
            return; // Token doesn't exist
        }
        
        _recordPreCallState(user, tokenId);

        vm.prank(user);
        vm.deal(user, user.balance + amount); // Ensure user has enough POL
        bytes memory data = abi.encode(tokenId, amount, expiry, block.timestamp + 1 hours);
        try ipb.exec{value: amount}(6, data) {
            successfulCalls++;
        } catch {
            // Expected to fail in some cases
        }
    }
    
    function acceptOffer(uint256 tokenSeed, uint256 userSeed) public {
        totalCalls++;
        
        uint256 tokenId = _getRandomToken(tokenSeed);
        address user = _getRandomUser(userSeed);
        
        // Only owner can accept offers
        try ipb.ownerOf(tokenId) returns (address owner) {
            if (owner != user) return;
        } catch {
            return; // Token doesn't exist
        }
        
        _recordPreCallState(user, tokenId);
        
        vm.prank(user);
        bytes memory data = abi.encode(tokenId, block.timestamp + 1 hours);
        try ipb.exec(8, data) {
            successfulCalls++;
        } catch {
            // Expected to fail if no offer exists
        }
    }
    
    function proposeRent(uint256 tokenSeed, uint256 userSeed, uint256 rateSeed, uint256 daysSeed) public {
        totalCalls++;
        
        uint256 tokenId = _getRandomToken(tokenSeed);
        address user = _getRandomUser(userSeed);
        uint128 dailyRate = _getRandomAmount(rateSeed);
        uint64 daysCount = uint64(bound(daysSeed, 1, 365));
        
        // Skip if user is owner (self-action prohibition)
        try ipb.ownerOf(tokenId) returns (address owner) {
            if (owner == user) return;
        } catch {
            return; // Token doesn't exist
        }
        
        uint256 total = uint256(dailyRate) * uint256(daysCount);
        if (total == 0 || total > MAX_AMOUNT) return; // Skip invalid totals

        _recordPreCallState(user, tokenId);

        vm.prank(user);
        vm.deal(user, user.balance + total); // Ensure user has enough POL
        uint64 expiry = _getRandomExpiry(daysSeed);
        bytes memory data = abi.encode(tokenId, dailyRate, daysCount, expiry, block.timestamp + 1 hours);
        try ipb.exec{value: total}(9, data) {
            successfulCalls++;
        } catch {
            // Expected to fail in some cases
        }
    }
    
    function withdrawCredits(uint256 userSeed, uint256 amountSeed) public {
        totalCalls++;
        
        address user = _getRandomUser(userSeed);
        uint256 userCredits = ipb.credits(user);
        
        if (userCredits == 0) return;
        
        uint256 amount = bound(amountSeed, 1, userCredits);
        
        vm.prank(user);
        bytes memory data = abi.encode(amount);
        try ipb.exec(15, data) {
            successfulCalls++;
        } catch {
            // Expected to fail in some cases
        }
    }
    
    function subdivide(uint256 tokenSeed, uint256 userSeed) public {
        totalCalls++;
        
        uint256 tokenId = _getRandomToken(tokenSeed);
        address user = _getRandomUser(userSeed);
        
        // Only owner can subdivide
        try ipb.ownerOf(tokenId) returns (address owner) {
            if (owner != user) return;
        } catch {
            return; // Token doesn't exist
        }
        
        uint256 fee = ipb.subdivideFeeNative();

        _recordPreCallState(user, tokenId);

        vm.prank(user);
        vm.deal(user, user.balance + fee); // Ensure user has enough POL
        bytes memory data = abi.encode(tokenId);
        try ipb.exec{value: fee}(1, data) {
            
            // Track new tokens created (subdivide creates 4 tokens)
            uint256 nextId = ipb.nextTokenId();
            for (uint256 i = nextId - 4; i < nextId; i++) {
                _trackToken(i);
            }
            
            successfulCalls++;
        } catch {
            // Expected to fail for small parcels
        }
    }

    function list(uint256 tokenSeed, uint256 userSeed, uint256 priceSeed, uint256 durationSeed) public {
        totalCalls++;

        uint256 tokenId = _getRandomToken(tokenSeed);
        address user = _getRandomUser(userSeed);
        uint120 price = uint120(bound(priceSeed, MIN_AMOUNT, MAX_AMOUNT));
        uint64 duration = uint64(bound(durationSeed, 1 days, 90 days));

        // Only owner can list
        try ipb.ownerOf(tokenId) returns (address owner) {
            if (owner != user) return;
        } catch {
            return; // Token doesn't exist
        }

        _recordPreCallState(user, tokenId);

        vm.prank(user);
        bytes memory data = abi.encode(tokenId, price, duration, block.timestamp + 1 hours);
        try ipb.exec(3, data) {
            successfulCalls++;
        } catch {
            // Expected to fail in some cases
        }
    }

    function buyListed(uint256 tokenSeed, uint256 userSeed, uint256 maxPriceSeed) public {
        totalCalls++;

        uint256 tokenId = _getRandomToken(tokenSeed);
        address user = _getRandomUser(userSeed);
        uint120 maxPrice = uint120(bound(maxPriceSeed, MIN_AMOUNT, MAX_AMOUNT));

        // Cannot buy own listing
        try ipb.ownerOf(tokenId) returns (address owner) {
            if (owner == user) return;
        } catch {
            return; // Token doesn't exist
        }

        // Get the list price
        (address owner, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint8 state, address tenant, uint64 rentalExpiry, uint64 lastUpdated, uint120 listPrice, uint64 listExpiry, string memory name, string memory description, string memory url, string memory mediaUrl) = ipb.getParcel(tokenId);
        if (listPrice == 0 || listPrice > maxPrice) return; // Not listed or too expensive

        _recordPreCallState(user, tokenId);

        vm.prank(user);
        vm.deal(user, user.balance + uint256(listPrice)); // Ensure user has enough POL
        bytes memory data = abi.encode(tokenId, maxPrice, block.timestamp + 1 hours);
        try ipb.exec{value: uint256(listPrice)}(5, data) {
            successfulCalls++;
        } catch {
            // Expected to fail in some cases
        }
    }

    function cancelRentProposal(uint256 tokenSeed, uint256 userSeed) public {
        totalCalls++;

        uint256 tokenId = _getRandomToken(tokenSeed);
        address user = _getRandomUser(userSeed);

        // Check if user has an active rent proposal
        (address proposer,,,,) = ipb.rentProposals(tokenId);
        if (proposer != user) return;

        _recordPreCallState(user, tokenId);

        vm.prank(user);
        bytes memory data = abi.encode(tokenId);
        try ipb.exec(10, data) {
            successfulCalls++;
        } catch {
            // Expected to fail in some cases
        }
    }

    function acceptRentProposal(uint256 tokenSeed, uint256 userSeed) public {
        totalCalls++;

        uint256 tokenId = _getRandomToken(tokenSeed);
        address user = _getRandomUser(userSeed);

        // Only owner can accept
        try ipb.ownerOf(tokenId) returns (address owner) {
            if (owner != user) return;
        } catch {
            return; // Token doesn't exist
        }

        // Check if there's an active proposal
        (address proposer,,,,) = ipb.rentProposals(tokenId);
        if (proposer == address(0)) return;

        _recordPreCallState(user, tokenId);

        vm.prank(user);
        bytes memory data = abi.encode(tokenId, block.timestamp + 1 hours);
        try ipb.exec(11, data) {
            successfulCalls++;
        } catch {
            // Expected to fail in some cases
        }
    }

    function endRental(uint256 tokenSeed, uint256 userSeed) public {
        totalCalls++;

        uint256 tokenId = _getRandomToken(tokenSeed);
        address user = _getRandomUser(userSeed);

        // Check if token is rented
        (address owner, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint8 state, address tenant, uint64 rentalExpiry, uint64 lastUpdated, uint120 listPrice, uint64 listExpiry, string memory name, string memory description, string memory url, string memory mediaUrl) = ipb.getParcel(tokenId);
        if (state != 3) return; // ACTIVE_RENTED = 3

        // Only tenant or if expired
        if (tenant != user && block.timestamp < rentalExpiry) return;

        _recordPreCallState(user, tokenId);

        vm.prank(user);
        bytes memory data = abi.encode(tokenId);
        try ipb.exec(12, data) {
            successfulCalls++;
        } catch {
            // Expected to fail in some cases
        }
    }

    function updateMetadata(uint256 tokenSeed, uint256 userSeed) public {
        totalCalls++;

        uint256 tokenId = _getRandomToken(tokenSeed);
        address user = _getRandomUser(userSeed);

        // Check ownership or tenancy
        try ipb.ownerOf(tokenId) returns (address owner) {
            (address o, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint8 state, address tenant, uint64 rentalExpiry, uint64 lastUpdated, uint120 listPrice, uint64 listExpiry, string memory name, string memory description, string memory url, string memory mediaUrl) = ipb.getParcel(tokenId);
            if (state == 3) { // RENTED
                if (tenant != user) return;
            } else {
                if (owner != user) return;
            }
        } catch {
            return; // Token doesn't exist
        }

        _recordPreCallState(user, tokenId);

        vm.prank(user);
        string memory url = "https://example.com";
        string memory media = "https://example.com/media";
        string memory name = "Test Parcel";
        string memory desc = "Test description";
        bytes memory data = abi.encode(tokenId, url, media, name, desc);
        try ipb.exec(13, data) {
            successfulCalls++;
        } catch {
            // Expected to fail in some cases
        }
    }

    function merge(uint256 aSeed, uint256 bSeed, uint256 cSeed, uint256 dSeed, uint256 userSeed) public {
        totalCalls++;

        uint256 a = _getRandomToken(aSeed);
        uint256 b = _getRandomToken(bSeed);
        uint256 c = _getRandomToken(cSeed);
        uint256 d = _getRandomToken(dSeed);
        address user = _getRandomUser(userSeed);

        // Check ownership
        try ipb.ownerOf(a) returns (address owner) {
            if (owner != user) return;
        } catch {
            return;
        }
        if (ipb.ownerOf(b) != user || ipb.ownerOf(c) != user || ipb.ownerOf(d) != user) return;

        uint256 fee = ipb.mergeFeeNative();

        _recordPreCallState(user, a); // Use first token for state tracking

        vm.prank(user);
        vm.deal(user, user.balance + fee); // Ensure user has enough POL
        bytes memory data = abi.encode(a, b, c, d);
        try ipb.exec{value: fee}(21, data) {
            // Track new token created
            uint256 newToken = ipb.nextTokenId() - 1;
            _trackToken(newToken);
            successfulCalls++;
        } catch {
            // Expected to fail in some cases
        }
    }

    // ========= Transitional Invariant Support =========
    
    function _recordPreCallState(address user, uint256 tokenId) internal {
        bytes32 key = keccak256(abi.encodePacked(user, tokenId, block.timestamp));
        preCallCredits[key] = ipb.credits(user);
        preCallBalance[key] = address(ipb).balance;
        preCallTokenId = ipb.nextTokenId();
        
        // Record previous state for lifecycle invariant
        try ipb.getParcel(tokenId) returns (
            address, uint32, uint32, uint32, uint32,
            uint8 state, address, uint64, uint64, uint120,
            uint64, string memory, string memory, string memory, string memory
        ) {
            previousState[tokenId] = state;
        } catch {
            // Token might not exist
        }
    }
    
    // ========= Getter Functions =========
    
    function getTrackedUsers() external view returns (address[] memory) {
        return users;
    }
    
    function getTrackedTokens() external view returns (uint256[] memory) {
        return tokenIds;
    }
    
    function getUserCount() external view returns (uint256) {
        return users.length;
    }
    
    function getTokenCount() external view returns (uint256) {
        return tokenIds.length;
    }
}