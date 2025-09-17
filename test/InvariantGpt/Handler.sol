// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test} from "forge-std/Test.sol";
import "../../contracts/IPB_Heavy/IPBMax.sol";

/**
 * @title Enhanced Handler for Comprehensive IPB Invariant Testing
 * @notice Provides state tracking and random call generation for the complete invariant suite
 * @dev This enhanced handler tracks all necessary state for comprehensive invariant testing:
 *      - Active token registry via Transfer events
 *      - Credit holder registry for solvency checks
 *      - Offer/proposal tracking for marketplace invariants
 *      - Event monitoring for transitional invariants
 *      - Pre/post state caching for fee conservation
 */
contract Handler is Test {
    IPB public ipb;

    // Test actors
    address public alice;
    address public bob;
    address public charlie;
    address public dave;
    address public eve;
    address public feeRecipient;

    // Registry arrays for comprehensive tracking
    address[] public allUsers;
    uint256[] public activeTokenIds;
    address[] public creditHolders;
    uint256[] public offerTokenIds;
    uint256[] public rentProposalTokenIds;

    // Registry mappings for O(1) lookups
    mapping(address => bool) public isTrackedUser;
    mapping(uint256 => bool) public isActiveToken;
    mapping(address => bool) public hasCreditHistory;
    mapping(uint256 => bool) public hasOfferHistory;
    mapping(uint256 => bool) public hasRentProposalHistory;

    // State tracking for transitional invariants
    mapping(bytes32 => uint256) public preCallCredits;
    mapping(bytes32 => uint256) public preCallBalance;
    mapping(bytes32 => uint256) public preCallEscrowOffers;
    mapping(bytes32 => uint256) public preCallEscrowRent;

    // Event tracking for geometry validation
    struct SubdivideData {
        uint256 parentId;
        uint256[4] childIds;
        uint256 timestamp;
        bool processed;
    }

    struct MergeData {
        uint256 parentId;
        uint256[4] childIds;
        uint256 timestamp;
        bool processed;
    }

    SubdivideData[] public subdivideEvents;
    MergeData[] public mergeEvents;

    // Additional tracking for new invariants

    // T1: LastUpdated monotonic tracking
    mapping(uint256 => uint64) public lastUpdatedCache;

    // A4: Credits tracking (shadow accounting)
    mapping(address => uint256) public shadowCredits;

    // E3: Event-to-state postcondition tracking
    struct TransactionContext {
        uint256[] touchedTokenIds;
        mapping(uint256 => uint64) preLastUpdated;
        mapping(uint256 => uint8) preState;
        mapping(uint256 => address) preOwner;
        bool hasEvents;
    }

    TransactionContext public currentTx;

    // P2: Pause safety floor tracking
    struct PausedOperationAttempt {
        uint8 opCode;
        bool shouldRevert;
        bool didRevert;
        uint256 timestamp;
    }

    PausedOperationAttempt[] public pausedOperationAttempts;

    // Operation counters for debugging
    uint256 public totalCalls;
    uint256 public successfulCalls;
    uint256 public lastMaxTokenId;

    // Constants for random generation
    uint256 public constant MAX_USERS = 20;
    uint256 public constant MAX_AMOUNT = 1_000_000e18;
    uint256 public constant MIN_AMOUNT = 1e18;
    uint256 public constant MAX_COORD = 8192;

    constructor(IPB _ipb) {
        ipb = _ipb;

        // Create diverse test actors
        alice = tx.origin;
        bob = makeAddr("bob");
        charlie = makeAddr("charlie");
        dave = makeAddr("dave");
        eve = makeAddr("eve");
        feeRecipient = makeAddr("feeRecipient");

        // Track all users
        _trackUser(alice);
        _trackUser(bob);
        _trackUser(charlie);
        _trackUser(dave);
        _trackUser(eve);
        _trackUser(feeRecipient);

        // Track genesis token
        _trackActiveToken(1);
        lastMaxTokenId = 1;

        // Setup POL balances
        _setupPOL();

        // Initialize shadow credits to match actual credits
        _initializeShadowCredits();
    }

    function _setupPOL() internal {
        // Give users substantial POL for testing
        vm.deal(tx.origin, 100_000_000e18);
        vm.deal(bob, 100_000_000e18);
        vm.deal(charlie, 100_000_000e18);
        vm.deal(dave, 100_000_000e18);
        vm.deal(eve, 100_000_000e18);
        vm.deal(feeRecipient, 100_000_000e18);
    }

    // ========= State Tracking Functions =========

    function _trackUser(address user) internal {
        if (!isTrackedUser[user]) {
            allUsers.push(user);
            isTrackedUser[user] = true;
        }
    }

    function _trackActiveToken(uint256 tokenId) internal {
        if (!isActiveToken[tokenId]) {
            activeTokenIds.push(tokenId);
            isActiveToken[tokenId] = true;
        }
    }

    function _untrackActiveToken(uint256 tokenId) internal {
        if (isActiveToken[tokenId]) {
            isActiveToken[tokenId] = false;
            // Remove from array (expensive but necessary for accurate state)
            for (uint256 i = 0; i < activeTokenIds.length; i++) {
                if (activeTokenIds[i] == tokenId) {
                    activeTokenIds[i] = activeTokenIds[activeTokenIds.length - 1];
                    activeTokenIds.pop();
                    break;
                }
            }
        }
    }

    function _trackCreditHolder(address holder) internal {
        if (!hasCreditHistory[holder]) {
            creditHolders.push(holder);
            hasCreditHistory[holder] = true;
        }
    }

    function _trackOfferToken(uint256 tokenId) internal {
        if (!hasOfferHistory[tokenId]) {
            offerTokenIds.push(tokenId);
            hasOfferHistory[tokenId] = true;
        }
    }

    function _trackRentProposalToken(uint256 tokenId) internal {
        if (!hasRentProposalHistory[tokenId]) {
            rentProposalTokenIds.push(tokenId);
            hasRentProposalHistory[tokenId] = true;
        }
    }

    // ========= Event Monitoring Functions =========

    function _checkForNewTokens() internal {
        uint256 currentMax = ipb.nextTokenId() - 1;
        if (currentMax > lastMaxTokenId) {
            for (uint256 i = lastMaxTokenId + 1; i <= currentMax; i++) {
                // Check if token exists and is active
                try ipb.ownerOf(i) returns (address owner) {
                    if (owner != address(0)) {
                        _trackActiveToken(i);
                    }
                } catch {
                    // Token doesn't exist or is burned
                }
            }
            lastMaxTokenId = currentMax;
        }
    }

    function _checkForBurnedTokens() internal {
        // Check if any previously active tokens are now burned
        uint256[] memory tokensToRemove = new uint256[](activeTokenIds.length);
        uint256 removeCount = 0;

        for (uint256 i = 0; i < activeTokenIds.length; i++) {
            uint256 tokenId = activeTokenIds[i];
            try ipb.ownerOf(tokenId) returns (address owner) {
                if (owner == address(0)) {
                    tokensToRemove[removeCount] = tokenId;
                    removeCount++;
                }
            } catch {
                // Token burned or invalid
                tokensToRemove[removeCount] = tokenId;
                removeCount++;
            }
        }

        // Remove burned tokens
        for (uint256 i = 0; i < removeCount; i++) {
            _untrackActiveToken(tokensToRemove[i]);
        }
    }

    // ========= Random Helper Functions =========

    function _getRandomUser(uint256 seed) internal view returns (address) {
        if (allUsers.length == 0) return alice;
        return allUsers[seed % allUsers.length];
    }

    function _getRandomActiveToken(uint256 seed) internal view returns (uint256) {
        if (activeTokenIds.length == 0) return 1;
        return activeTokenIds[seed % activeTokenIds.length];
    }

    function _getRandomAmount(uint256 seed) internal pure returns (uint128) {
        return uint128(bound(seed, MIN_AMOUNT, MAX_AMOUNT));
    }

    function _getRandomExpiry(uint256 seed) internal view returns (uint64) {
        return uint64(block.timestamp + bound(seed, 1 hours, 90 days));
    }

    function _getRandomDuration(uint256 seed) internal pure returns (uint64) {
        return uint64(bound(seed, 1 days, 90 days));
    }

    function _getRandomRentDays(uint256 seed) internal pure returns (uint64) {
        return uint64(bound(seed, 1, 365));
    }

    // ========= Pre/Post State Recording =========

    function _recordPreCallState(address user, uint256 tokenId) internal {
        bytes32 key = keccak256(abi.encode(user, tokenId, block.timestamp));

        // Record user credits
        preCallCredits[key] = ipb.credits(user);

        // Record contract balance
        preCallBalance[key] = address(ipb).balance;

        // Record escrow totals
        (uint256 offerEscrow, uint256 rentEscrow) = ipb.totalEscrowed();
        preCallEscrowOffers[key] = offerEscrow;
        preCallEscrowRent[key] = rentEscrow;
    }

    // ========= Handler Functions for Fuzzing =========

    function makeOffer(uint256 tokenSeed, uint256 userSeed, uint256 amountSeed) public {
        totalCalls++;
        _checkForNewTokens();
        _checkForBurnedTokens();

        if (activeTokenIds.length == 0) return;

        uint256 tokenId = _getRandomActiveToken(tokenSeed);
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
        _trackUser(user);
        _trackOfferToken(tokenId);

        vm.prank(user);
        vm.deal(user, user.balance + amount);
        bytes memory data = abi.encode(tokenId, amount, expiry, block.timestamp + 1 hours);
        try ipb.exec{value: amount}(6, data) {
            successfulCalls++;
            _trackCreditHolder(user);
        } catch {
            // Expected to fail in some cases
        }
    }

    function acceptOffer(uint256 tokenSeed, uint256 userSeed) public {
        totalCalls++;
        _checkForNewTokens();
        _checkForBurnedTokens();

        if (activeTokenIds.length == 0) return;

        uint256 tokenId = _getRandomActiveToken(tokenSeed);
        address user = _getRandomUser(userSeed);

        // Only owner can accept offers
        try ipb.ownerOf(tokenId) returns (address owner) {
            if (owner != user) return;
        } catch {
            return; // Token doesn't exist
        }

        _recordPreCallState(user, tokenId);
        _trackUser(user);

        vm.prank(user);
        bytes memory data = abi.encode(tokenId, block.timestamp + 1 hours);
        try ipb.exec(8, data) {
            successfulCalls++;
            _trackCreditHolder(user);
        } catch {
            // Expected to fail if no offer exists
        }
    }

    function proposeRent(uint256 tokenSeed, uint256 userSeed, uint256 rateSeed, uint256 daysSeed) public {
        totalCalls++;
        _checkForNewTokens();
        _checkForBurnedTokens();

        if (activeTokenIds.length == 0) return;

        uint256 tokenId = _getRandomActiveToken(tokenSeed);
        address user = _getRandomUser(userSeed);
        uint128 dailyRate = _getRandomAmount(rateSeed);
        uint64 daysCount = _getRandomRentDays(daysSeed);

        // Skip if user is owner (self-action prohibition)
        try ipb.ownerOf(tokenId) returns (address owner) {
            if (owner == user) return;
        } catch {
            return; // Token doesn't exist
        }

        uint256 total = uint256(dailyRate) * uint256(daysCount);
        if (total == 0 || total > MAX_AMOUNT) return;

        _recordPreCallState(user, tokenId);
        _trackUser(user);
        _trackRentProposalToken(tokenId);

        vm.prank(user);
        vm.deal(user, user.balance + total);
        uint64 expiry = _getRandomExpiry(daysSeed);
        bytes memory data = abi.encode(tokenId, dailyRate, daysCount, expiry, block.timestamp + 1 hours);
        try ipb.exec{value: total}(9, data) {
            successfulCalls++;
            _trackCreditHolder(user);
        } catch {
            // Expected to fail in some cases
        }
    }

    function acceptRentProposal(uint256 tokenSeed, uint256 userSeed) public {
        totalCalls++;
        _checkForNewTokens();
        _checkForBurnedTokens();

        if (activeTokenIds.length == 0) return;

        uint256 tokenId = _getRandomActiveToken(tokenSeed);
        address user = _getRandomUser(userSeed);

        // Only owner can accept rent proposals
        try ipb.ownerOf(tokenId) returns (address owner) {
            if (owner != user) return;
        } catch {
            return; // Token doesn't exist
        }

        _recordPreCallState(user, tokenId);
        _trackUser(user);

        vm.prank(user);
        bytes memory data = abi.encode(tokenId, block.timestamp + 1 hours);
        try ipb.exec(11, data) {
            successfulCalls++;
            _trackCreditHolder(user);
        } catch {
            // Expected to fail if no proposal exists
        }
    }

    function subdivide(uint256 tokenSeed, uint256 userSeed) public {
        totalCalls++;
        _checkForNewTokens();
        _checkForBurnedTokens();

        if (activeTokenIds.length == 0) return;

        uint256 tokenId = _getRandomActiveToken(tokenSeed);
        address user = _getRandomUser(userSeed);

        // Only owner can subdivide
        try ipb.ownerOf(tokenId) returns (address owner) {
            if (owner != user) return;
        } catch {
            return; // Token doesn't exist
        }

        uint256 fee = ipb.subdivideFeeNative();
        _recordPreCallState(user, tokenId);
        _trackUser(user);

        uint256 preNextId = ipb.nextTokenId();

        vm.prank(user);
        vm.deal(user, user.balance + fee);
        bytes memory data = abi.encode(tokenId);
        try ipb.exec{value: fee}(1, data) {
            // Track the subdivide event
            uint256[4] memory childIds = [preNextId, preNextId + 1, preNextId + 2, preNextId + 3];
            subdivideEvents.push(SubdivideData({
                parentId: tokenId,
                childIds: childIds,
                timestamp: block.timestamp,
                processed: false
            }));

            // Update token tracking
            _untrackActiveToken(tokenId);
            for (uint256 i = 0; i < 4; i++) {
                _trackActiveToken(childIds[i]);
            }

            successfulCalls++;
            _trackCreditHolder(user);
            _trackCreditHolder(ipb.feeRecipient());
        } catch {
            // Expected to fail for small parcels
        }
    }

    function mergeParcels(uint256 aSeed, uint256 bSeed, uint256 cSeed, uint256 dSeed, uint256 userSeed) public {
        totalCalls++;
        _checkForNewTokens();
        _checkForBurnedTokens();

        if (activeTokenIds.length < 4) return;

        // Get 4 different tokens
        uint256 a = _getRandomActiveToken(aSeed);
        uint256 b = _getRandomActiveToken(bSeed + 1);
        uint256 c = _getRandomActiveToken(cSeed + 2);
        uint256 d = _getRandomActiveToken(dSeed + 3);

        if (a == b || a == c || a == d || b == c || b == d || c == d) return;

        address user = _getRandomUser(userSeed);

        // Check if user owns all tokens
        try ipb.ownerOf(a) returns (address ownerA) {
            if (ownerA != user) return;
            try ipb.ownerOf(b) returns (address ownerB) {
                if (ownerB != user) return;
                try ipb.ownerOf(c) returns (address ownerC) {
                    if (ownerC != user) return;
                    try ipb.ownerOf(d) returns (address ownerD) {
                        if (ownerD != user) return;
                    } catch { return; }
                } catch { return; }
            } catch { return; }
        } catch { return; }

        uint256 fee = ipb.mergeFeeNative();
        _recordPreCallState(user, a);
        _trackUser(user);

        uint256 preNextId = ipb.nextTokenId();

        vm.prank(user);
        vm.deal(user, user.balance + fee);
        bytes memory data = abi.encode(a, b, c, d);
        try ipb.exec{value: fee}(21, data) {
            // Track the merge event
            uint256[4] memory childIds = [a, b, c, d];
            mergeEvents.push(MergeData({
                parentId: preNextId,
                childIds: childIds,
                timestamp: block.timestamp,
                processed: false
            }));

            // Update token tracking
            _untrackActiveToken(a);
            _untrackActiveToken(b);
            _untrackActiveToken(c);
            _untrackActiveToken(d);
            _trackActiveToken(preNextId);

            successfulCalls++;
            _trackCreditHolder(user);
            _trackCreditHolder(ipb.feeRecipient());
        } catch {
            // Expected to fail for non-adjacent parcels
        }
    }

    function list(uint256 tokenSeed, uint256 userSeed, uint256 priceSeed, uint256 durationSeed) public {
        totalCalls++;
        _checkForNewTokens();
        _checkForBurnedTokens();

        if (activeTokenIds.length == 0) return;

        uint256 tokenId = _getRandomActiveToken(tokenSeed);
        address user = _getRandomUser(userSeed);
        uint120 price = uint120(bound(priceSeed, MIN_AMOUNT, MAX_AMOUNT));
        uint64 duration = _getRandomDuration(durationSeed);

        // Only owner can list
        try ipb.ownerOf(tokenId) returns (address owner) {
            if (owner != user) return;
        } catch {
            return; // Token doesn't exist
        }

        _recordPreCallState(user, tokenId);
        _trackUser(user);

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
        _checkForNewTokens();
        _checkForBurnedTokens();

        if (activeTokenIds.length == 0) return;

        uint256 tokenId = _getRandomActiveToken(tokenSeed);
        address user = _getRandomUser(userSeed);
        uint120 maxPrice = uint120(bound(maxPriceSeed, MIN_AMOUNT, MAX_AMOUNT));

        // Cannot buy own listing
        try ipb.ownerOf(tokenId) returns (address owner) {
            if (owner == user) return;
        } catch {
            return; // Token doesn't exist
        }

        _recordPreCallState(user, tokenId);
        _trackUser(user);

        vm.prank(user);
        vm.deal(user, user.balance + uint256(maxPrice));
        bytes memory data = abi.encode(tokenId, maxPrice, block.timestamp + 1 hours);
        try ipb.exec{value: uint256(maxPrice)}(5, data) {
            successfulCalls++;
            _trackCreditHolder(user);
        } catch {
            // Expected to fail if not listed or price too high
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

    // ========= View Functions for Invariant Testing =========

    function getActiveTokenIds() external view returns (uint256[] memory) {
        return activeTokenIds;
    }

    function getAllUsers() external view returns (address[] memory) {
        return allUsers;
    }

    function getCreditHolders() external view returns (address[] memory) {
        return creditHolders;
    }

    function getOfferTokenIds() external view returns (uint256[] memory) {
        return offerTokenIds;
    }

    function getRentProposalTokenIds() external view returns (uint256[] memory) {
        return rentProposalTokenIds;
    }

    function getSubdivideEventCount() external view returns (uint256) {
        return subdivideEvents.length;
    }

    function getMergeEventCount() external view returns (uint256) {
        return mergeEvents.length;
    }

    function getSubdivideEvent(uint256 index) external view returns (SubdivideData memory) {
        require(index < subdivideEvents.length, "Index out of bounds");
        return subdivideEvents[index];
    }

    function getMergeEvent(uint256 index) external view returns (MergeData memory) {
        require(index < mergeEvents.length, "Index out of bounds");
        return mergeEvents[index];
    }

    function getStatistics() external view returns (
        uint256 totalCallsCount,
        uint256 successfulCallsCount,
        uint256 activeTokenCount,
        uint256 userCount,
        uint256 creditHolderCount
    ) {
        return (
            totalCalls,
            successfulCalls,
            activeTokenIds.length,
            allUsers.length,
            creditHolders.length
        );
    }

    // ========= Pause Testing Functionality =========

    struct PauseStateChange {
        bool wasPaused;
        bool nowPaused;
        uint256 timestamp;
        uint256 callIndex;
    }

    PauseStateChange[] public pauseStateChanges;
    uint256 public pauseOperationCount;

    function randomlyChangePauseState(uint256 seed) public {
        totalCalls++;

        // 5% chance to change pause state during fuzzing
        if (seed % 20 != 0) return;

        bool currentlyPaused = ipb.paused();
        bool newPauseState = !currentlyPaused;

        // Only admin can change pause state
        vm.prank(alice); // alice is the admin
        ipb.setPaused(newPauseState);

        // Track the state change
        pauseStateChanges.push(PauseStateChange({
            wasPaused: currentlyPaused,
            nowPaused: newPauseState,
            timestamp: block.timestamp,
            callIndex: totalCalls
        }));

        pauseOperationCount++;
    }

    function testOperationWhilePaused(uint256 operationSeed, uint256 userSeed) public {
        totalCalls++;

        // Only test when paused
        if (!ipb.paused()) return;

        if (activeTokenIds.length == 0) return;

        uint256 tokenId = _getRandomActiveToken(operationSeed);
        address user = _getRandomUser(userSeed);

        // Test a forbidden operation (subdivide = op 1)
        uint256 fee = ipb.subdivideFeeNative();

        vm.prank(user);
        vm.deal(user, user.balance + fee);
        bytes memory data = abi.encode(tokenId);

        // This should revert when paused (subdivide is forbidden)
        try ipb.exec{value: fee}(1, data) {
            // If this succeeds when paused, it's a violation
            assertTrue(false, "Forbidden operation succeeded while paused");
        } catch {
            // Expected to revert when paused - this is correct behavior
        }
    }

    function getPauseStateChangeCount() external view returns (uint256) {
        return pauseStateChanges.length;
    }

    function getPauseStateChange(uint256 index) external view returns (PauseStateChange memory) {
        require(index < pauseStateChanges.length, "Index out of bounds");
        return pauseStateChanges[index];
    }

    // ========= Additional Helper Functions for New Invariants =========

    function _initializeShadowCredits() internal {
        // Initialize shadow credits to match actual contract credits
        for (uint256 i = 0; i < allUsers.length; i++) {
            address user = allUsers[i];
            shadowCredits[user] = ipb.credits(user);
        }
    }

    function _cacheLastUpdated(uint256 tokenId) internal {
        try ipb.getParcel(tokenId) returns (
            address, uint32, uint32, uint32, uint32, uint8,
            address, uint64, uint64 lastUpdated, uint120, uint64,
            string memory, string memory, string memory, string memory
        ) {
            lastUpdatedCache[tokenId] = lastUpdated;
        } catch {
            // Token doesn't exist, cache 0
            lastUpdatedCache[tokenId] = 0;
        }
    }

    function _updateShadowCredits(address user, uint256 amount, bool isIncrease) internal {
        if (isIncrease) {
            shadowCredits[user] += amount;
        } else {
            require(shadowCredits[user] >= amount, "Shadow credits underflow");
            shadowCredits[user] -= amount;
        }
    }

    function _recordPausedOperationAttempt(uint8 opCode, bool shouldRevert, bool didRevert) internal {
        pausedOperationAttempts.push(PausedOperationAttempt({
            opCode: opCode,
            shouldRevert: shouldRevert,
            didRevert: didRevert,
            timestamp: block.timestamp
        }));
    }

    // Getter functions for new invariant tests
    function getPausedOperationAttemptCount() external view returns (uint256) {
        return pausedOperationAttempts.length;
    }

    function getPausedOperationAttempt(uint256 index) external view returns (PausedOperationAttempt memory) {
        require(index < pausedOperationAttempts.length, "Index out of bounds");
        return pausedOperationAttempts[index];
    }

    function getShadowCredits(address user) external view returns (uint256) {
        return shadowCredits[user];
    }

    function getLastUpdatedCache(uint256 tokenId) external view returns (uint64) {
        return lastUpdatedCache[tokenId];
    }

    function getAllUsersCount() external view returns (uint256) {
        return allUsers.length;
    }

    function getAllUsers(uint256 index) external view returns (address) {
        require(index < allUsers.length, "Index out of bounds");
        return allUsers[index];
    }

    function getMaxTokenId() external view returns (uint256) {
        return lastMaxTokenId;
    }

    function getActiveTokenCount() external view returns (uint256) {
        return activeTokenIds.length;
    }

    function getActiveToken(uint256 index) external view returns (uint256) {
        require(index < activeTokenIds.length, "Index out of bounds");
        return activeTokenIds[index];
    }

    // ========= Property Test Helper Functions =========

    /**
     * @notice Safe time manipulation for property tests
     * @param timeAmount Amount of time to warp (in seconds)
     * @param forward Whether to warp forward (true) or backward (false)
     */
    function warpTime(uint256 timeAmount, bool forward) external {
        if (forward) {
            vm.warp(block.timestamp + timeAmount);
        } else {
            // Backward warp - limited to reasonable bounds
            if (block.timestamp > timeAmount) {
                vm.warp(block.timestamp - timeAmount);
            }
        }
    }

    /**
     * @notice Set random admin configuration for property testing
     * @param seed Random seed for configuration values
     */
    function setRandomAdminConfig(uint256 seed) external {
        // Extract different parts of seed for different configs
        uint16 saleFeeBps = uint16(bound(seed & 0xFFFF, 0, 10000));
        uint16 rentFeeBps = uint16(bound((seed >> 16) & 0xFFFF, 0, 10000));
        uint256 minFee = bound((seed >> 32) & 0xFFFFFFFF, 0, ipb.MAX_PRICE_NATIVE() / 100);
        uint256 subdivideFee = bound((seed >> 64) & 0xFFFFFFFF, 1e18, ipb.MAX_PRICE_NATIVE() / 10);
        uint256 mergeFee = bound((seed >> 96) & 0xFFFFFFFF, 1e18, ipb.MAX_PRICE_NATIVE() / 10);
        uint64 maxListDuration = uint64(bound((seed >> 128) & 0xFFFF, 3600, 365 * 24 * 3600));
        uint64 maxRentDays = uint64(bound((seed >> 144) & 0xFFFF, 1, 365));

        vm.prank(alice);
        ipb.setFees(saleFeeBps, rentFeeBps, subdivideFee, mergeFee);

        vm.prank(alice);
        ipb.setMinFee(minFee);

        vm.prank(alice);
        ipb.setDurations(maxListDuration, maxRentDays);
    }

    /**
     * @notice Force send funds directly to contract for property testing
     * @param amount Amount of POL to force send
     */
    function forceSendFunds(uint256 amount) external {
        if (amount > 0 && amount <= 100e18) { // Reasonable limits
            // Create temporary contract to force send funds
            ForceFundSender sender = new ForceFundSender{value: amount}();
            sender.forceSend(payable(address(ipb)));
        }
    }

    /**
     * @notice Attempt outbid scenario for property testing
     * @param tokenId Token to bid on
     * @param currentAmount Current offer/proposal amount
     * @param newAmount New bid amount
     * @param isRental Whether this is for rental proposal (true) or offer (false)
     * @return success Whether the outbid attempt succeeded
     */
    function attemptOutbid(uint256 tokenId, uint256 currentAmount, uint256 newAmount, bool isRental) external returns (bool success) {
        address bidder = _getRandomUser(newAmount); // Use amount as seed for user selection

        vm.deal(bidder, bidder.balance + newAmount);
        vm.prank(bidder);

        if (isRental) {
            // Rental proposal outbid
            uint64 daysCount = 10; // Fixed for simplicity
            uint128 dailyRate = uint128(newAmount / daysCount);
            try ipb.exec{value: newAmount}(9, abi.encode(tokenId, dailyRate, daysCount, block.timestamp + 3600, block.timestamp + 300)) {
                success = true;
            } catch {
                success = false;
            }
        } else {
            // Offer outbid
            try ipb.exec{value: newAmount}(6, abi.encode(tokenId, newAmount, block.timestamp + 3600, block.timestamp + 300)) {
                success = true;
            } catch {
                success = false;
            }
        }
    }

    /**
     * @notice Test withdrawal attempt for property testing
     * @param user User to attempt withdrawal for
     * @return success Whether withdrawal succeeded
     * @return creditsBefore Credits before withdrawal
     * @return creditsAfter Credits after withdrawal
     */
    function testWithdrawal(address user) external returns (bool success, uint256 creditsBefore, uint256 creditsAfter) {
        creditsBefore = ipb.credits(user);

        if (creditsBefore > 0) {
            vm.prank(user);
            try ipb.exec(15, abi.encode()) {
                success = true;
                creditsAfter = ipb.credits(user);
            } catch {
                success = false;
                creditsAfter = creditsBefore;
            }
        } else {
            success = false;
            creditsAfter = 0;
        }
    }

    /**
     * @notice Create test scenario with marketplace activity
     * @param seed Random seed for scenario generation
     */
    function createMarketplaceTestScenario(uint256 seed) external {
        // Ensure we have tokens
        if (activeTokenIds.length == 0) {
            vm.prank(alice);
            vm.deal(alice, alice.balance + ipb.subdivideFeeNative());
            try ipb.exec{value: ipb.subdivideFeeNative()}(1, abi.encode(1)) {} catch {}
        }

        if (activeTokenIds.length > 0) {
            uint256 tokenId = activeTokenIds[seed % activeTokenIds.length];
            uint256 scenario = seed % 4;

            if (scenario == 0) {
                // Create listing
                vm.prank(alice);
                try ipb.exec(3, abi.encode(tokenId, 5e18, 86400, block.timestamp + 300)) {} catch {}
            } else if (scenario == 1) {
                // Create offer
                address bidder = _getRandomUser(seed);
                vm.prank(bidder);
                vm.deal(bidder, bidder.balance + 3e18);
                try ipb.exec{value: 3e18}(6, abi.encode(tokenId, 3e18, block.timestamp + 3600, block.timestamp + 300)) {} catch {}
            } else if (scenario == 2) {
                // Create rental proposal
                address proposer = _getRandomUser(seed);
                vm.prank(proposer);
                vm.deal(proposer, proposer.balance + 10e18);
                try ipb.exec{value: 10e18}(9, abi.encode(tokenId, 1e18, 10, block.timestamp + 3600, block.timestamp + 300)) {} catch {}
            } else if (scenario == 3) {
                // Subdivide for more tokens
                vm.prank(alice);
                vm.deal(alice, alice.balance + ipb.subdivideFeeNative());
                try ipb.exec{value: ipb.subdivideFeeNative()}(1, abi.encode(tokenId)) {} catch {}
            }
        }
    }

    /**
     * @notice Get comprehensive system state for property test analysis
     */
    function getSystemState() external view returns (
        uint256 contractBalance,
        uint256 totalOffers,
        uint256 totalRentProposals,
        uint256 totalActiveTokens,
        uint256 totalCreditsOwed,
        bool isPaused
    ) {
        contractBalance = address(ipb).balance;
        (totalOffers, totalRentProposals) = ipb.totalEscrowed();
        totalActiveTokens = activeTokenIds.length;
        isPaused = ipb.paused();

        // Calculate total credits owed
        for (uint256 i = 0; i < allUsers.length; i++) {
            totalCreditsOwed += ipb.credits(allUsers[i]);
        }
    }

    /**
     * @notice Validate solvency for property tests
     * @return isSolvent Whether contract is solvent
     * @return surplus Amount of surplus (if solvent)
     * @return deficit Amount of deficit (if insolvent)
     */
    function validateSolvency() external view returns (bool isSolvent, uint256 surplus, uint256 deficit) {
        uint256 contractBalance = address(ipb).balance;
        (uint256 totalOffers, uint256 totalRentProposals) = ipb.totalEscrowed();

        uint256 totalCreditsOwed = 0;
        for (uint256 i = 0; i < allUsers.length; i++) {
            totalCreditsOwed += ipb.credits(allUsers[i]);
        }

        uint256 totalLiabilities = totalOffers + totalRentProposals + totalCreditsOwed;

        if (contractBalance >= totalLiabilities) {
            isSolvent = true;
            surplus = contractBalance - totalLiabilities;
        } else {
            isSolvent = false;
            deficit = totalLiabilities - contractBalance;
        }
    }
}

/**
 * @notice Helper contract for forcing funds via selfdestruct
 */
contract ForceFundSender {
    constructor() payable {}

    function forceSend(address payable target) external {
        selfdestruct(target);
    }
}