// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {Test, console} from "forge-std/Test.sol";
import "../../contracts/IPB_Heavy/IPB_P_1.sol";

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
    address public constant DAI = 0x6B175474E89094C44Da98b954EedeAC495271d0F;
    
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
        
        // Setup DAI mock and approvals
        _setupDAI();
    }
    
    function _setupDAI() internal {
        // Mock DAI contract
        vm.etch(DAI, address(new MockDAI()).code);
        
        // Give users plenty of DAI
        MockDAI(DAI).mint(alice, 10_000_000e18);
        MockDAI(DAI).mint(bob, 10_000_000e18);
        MockDAI(DAI).mint(charlie, 10_000_000e18);
        
        // Approve IPB contract
        vm.prank(alice);
        MockDAI(DAI).approve(address(ipb), type(uint256).max);
        
        vm.prank(bob);
        MockDAI(DAI).approve(address(ipb), type(uint256).max);
        
        vm.prank(charlie);
        MockDAI(DAI).approve(address(ipb), type(uint256).max);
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
        bytes memory data = abi.encode(tokenId, amount, expiry, block.timestamp + 1 hours);
        try ipb.exec(6, data) {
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
        
        _recordPreCallState(user, tokenId);
        
        vm.prank(user);
        uint64 expiry = _getRandomExpiry(daysSeed);
        bytes memory data = abi.encode(tokenId, dailyRate, daysCount, expiry, block.timestamp + 1 hours);
        try ipb.exec(9, data) {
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
        
        _recordPreCallState(user, tokenId);
        
        vm.prank(user);
        bytes memory data = abi.encode(tokenId);
        try ipb.exec(1, data) {
            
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
    
    // ========= Transitional Invariant Support =========
    
    function _recordPreCallState(address user, uint256 tokenId) internal {
        bytes32 key = keccak256(abi.encodePacked(user, tokenId, block.timestamp));
        preCallCredits[key] = ipb.credits(user);
        preCallBalance[key] = MockDAI(DAI).balanceOf(address(ipb));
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

/**
 * @title MockDAI - Simple ERC20 mock for testing
 */
contract MockDAI {
    mapping(address => uint256) public balances;
    mapping(address => mapping(address => uint256)) public allowances;
    
    function mint(address to, uint256 amount) external {
        balances[to] += amount;
    }
    
    function balanceOf(address account) external view returns (uint256) {
        return balances[account];
    }
    
    function transfer(address to, uint256 amount) external returns (bool) {
        balances[msg.sender] -= amount;
        balances[to] += amount;
        return true;
    }
    
    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        allowances[from][msg.sender] -= amount;
        balances[from] -= amount;
        balances[to] += amount;
        return true;
    }
    
    function approve(address spender, uint256 amount) external returns (bool) {
        allowances[msg.sender][spender] = amount;
        return true;
    }
    
    function allowance(address owner, address spender) external view returns (uint256) {
        return allowances[owner][spender];
    }
}