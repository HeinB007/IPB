// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title M3_NoOffersWhenForbidden - Invariant M3: No Offers/Proposals When State Forbids Creation
 * @notice Ensures that offers and rent proposals only exist on tokens in permitted states
 * @dev Validates: If state not in {ACTIVE_AVAILABLE, ACTIVE_LISTED}, then offers[tokenId].buyer == 0 and rentProposals[tokenId].proposer == 0
 *      This ensures that market intents are only possible on tokens that allow them
 */
contract M3_NoOffersWhenForbidden is Test {
    Handler public handler;
    IPB public ipb;

    // State constants
    uint8 public constant STATE_NONE = 0;
    uint8 public constant ACTIVE_AVAILABLE = 1;
    uint8 public constant ACTIVE_LISTED = 2;
    uint8 public constant ACTIVE_RENTED = 3;
    uint8 public constant INACTIVE_SUBDIVIDED = 4;
    uint8 public constant INACTIVE_MERGED = 5;

    address public alice;
    address public feeRecipient;

    function setUp() public {
        alice = tx.origin;
        feeRecipient = makeAddr("feeRecipient");
        ipb = new IPB(alice, feeRecipient);
        handler = new Handler(ipb);
        targetContract(address(handler));
    }

    /**
     * @notice Invariant M3: No Offers/Proposals When State Forbids Creation
     * @dev Checks that tokens in forbidden states have no market intents
     */
    function invariant_noOffersWhenForbidden() public view {
        uint256 maxTokenId = ipb.nextTokenId();

        // Check all tokens that could potentially exist
        for (uint256 tokenId = 1; tokenId < maxTokenId; tokenId++) {
            _checkTokenMarketIntentRestrictions(tokenId);
        }
    }

    /**
     * @notice Check market intent restrictions for a single token
     * @param tokenId The token ID to check
     */
    function _checkTokenMarketIntentRestrictions(uint256 tokenId) internal view {
        try ipb.getParcel(tokenId) returns (
            address owner,
            uint32, uint32, uint32, uint32,
            uint8 state,
            address, uint64, uint64, uint120, uint64,
            string memory, string memory, string memory, string memory
        ) {
            // Only check if token exists (has an owner or is in inactive state)
            bool tokenExists = (owner != address(0) || state == INACTIVE_SUBDIVIDED || state == INACTIVE_MERGED);
            if (!tokenExists) return;

            // Check if state allows market intents
            bool stateAllowsIntents = (state == ACTIVE_AVAILABLE || state == ACTIVE_LISTED);

            if (!stateAllowsIntents) {
                _validateNoMarketIntents(tokenId, state);
            }
        } catch {
            // Token doesn't exist or is fully invalid - check for orphaned intents
            _validateNoMarketIntents(tokenId, STATE_NONE);
        }
    }

    /**
     * @notice Validate that a token has no market intents
     * @param tokenId The token ID to validate
     * @param state The token's current state (for error messages)
     */
    function _validateNoMarketIntents(uint256 tokenId, uint8 state) internal view {
        // Check offers
        (address offerBuyer, uint128 offerAmount, uint64 offerExpiry) = ipb.offers(tokenId);
        assertEq(
            offerBuyer, address(0),
            string(abi.encodePacked(
                "M3 violated: Token ", vm.toString(tokenId),
                " in state ", vm.toString(state), " has offer from ", vm.toString(offerBuyer)
            ))
        );

        // Check rent proposals
        (address proposer, uint128 totalAmount, uint128 dailyRate, uint64 daysCount, uint64 proposalExpiry) = ipb.rentProposals(tokenId);
        assertEq(
            proposer, address(0),
            string(abi.encodePacked(
                "M3 violated: Token ", vm.toString(tokenId),
                " in state ", vm.toString(state), " has rent proposal from ", vm.toString(proposer)
            ))
        );

        // Additional validation - if no buyer/proposer, other fields should be zero
        if (offerBuyer == address(0)) {
            assertEq(
                offerAmount, 0,
                string(abi.encodePacked(
                    "M3 violated: Token ", vm.toString(tokenId), " has zero offer buyer but non-zero amount"
                ))
            );
            assertEq(
                offerExpiry, 0,
                string(abi.encodePacked(
                    "M3 violated: Token ", vm.toString(tokenId), " has zero offer buyer but non-zero expiry"
                ))
            );
        }

        if (proposer == address(0)) {
            assertEq(
                totalAmount, 0,
                string(abi.encodePacked(
                    "M3 violated: Token ", vm.toString(tokenId), " has zero proposer but non-zero total amount"
                ))
            );
            assertEq(
                dailyRate, 0,
                string(abi.encodePacked(
                    "M3 violated: Token ", vm.toString(tokenId), " has zero proposer but non-zero daily rate"
                ))
            );
            assertEq(
                daysCount, 0,
                string(abi.encodePacked(
                    "M3 violated: Token ", vm.toString(tokenId), " has zero proposer but non-zero days count"
                ))
            );
            assertEq(
                proposalExpiry, 0,
                string(abi.encodePacked(
                    "M3 violated: Token ", vm.toString(tokenId), " has zero proposer but non-zero proposal expiry"
                ))
            );
        }
    }

    /**
     * @notice Check if a token's state allows market intents
     * @param tokenId The token ID to check
     * @return allowed Whether the token's state allows market intents
     */
    function stateAllowsMarketIntents(uint256 tokenId) public view returns (bool allowed) {
        try ipb.getParcel(tokenId) returns (
            address owner,
            uint32, uint32, uint32, uint32,
            uint8 state,
            address, uint64, uint64, uint120, uint64,
            string memory, string memory, string memory, string memory
        ) {
            // Token must exist and be in an allowed state
            if (owner == address(0)) return false;
            return (state == ACTIVE_AVAILABLE || state == ACTIVE_LISTED);
        } catch {
            return false;
        }
    }

    /**
     * @notice Check if a token complies with market intent state restrictions
     * @param tokenId The token ID to check
     * @return compliant Whether the token complies with restrictions
     */
    function isTokenMarketIntentCompliant(uint256 tokenId) external view returns (bool compliant) {
        bool stateAllows = stateAllowsMarketIntents(tokenId);

        (address offerBuyer, , ) = ipb.offers(tokenId);
        (address proposer, , , , ) = ipb.rentProposals(tokenId);

        bool hasMarketIntents = (offerBuyer != address(0) || proposer != address(0));

        if (hasMarketIntents) {
            // If has market intents, state must allow them
            return stateAllows;
        } else {
            // If no market intents, always compliant
            return true;
        }
    }

    /**
     * @notice Get market intent state restriction statistics
     * @return tokensChecked Total tokens checked
     * @return allowedStateTokens Tokens in states that allow market intents
     * @return forbiddenStateTokens Tokens in states that forbid market intents
     * @return violatingTokens Tokens in forbidden states with market intents
     * @return offersInForbiddenStates Offers on tokens in forbidden states
     * @return proposalsInForbiddenStates Proposals on tokens in forbidden states
     */
    function getMarketIntentStateStatistics() external view returns (
        uint256 tokensChecked,
        uint256 allowedStateTokens,
        uint256 forbiddenStateTokens,
        uint256 violatingTokens,
        uint256 offersInForbiddenStates,
        uint256 proposalsInForbiddenStates
    ) {
        uint256 maxTokenId = ipb.nextTokenId();

        for (uint256 tokenId = 1; tokenId < maxTokenId; tokenId++) {
            tokensChecked++;

            bool stateAllows = stateAllowsMarketIntents(tokenId);
            (address offerBuyer, , ) = ipb.offers(tokenId);
            (address proposer, , , , ) = ipb.rentProposals(tokenId);

            try ipb.getParcel(tokenId) returns (
                address owner, uint32, uint32, uint32, uint32, uint8,
                address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                if (owner == address(0)) continue; // Skip non-existent tokens

                if (stateAllows) {
                    allowedStateTokens++;
                } else {
                    forbiddenStateTokens++;

                    bool hasMarketIntents = (offerBuyer != address(0) || proposer != address(0));
                    if (hasMarketIntents) {
                        violatingTokens++;

                        if (offerBuyer != address(0)) {
                            offersInForbiddenStates++;
                        }
                        if (proposer != address(0)) {
                            proposalsInForbiddenStates++;
                        }
                    }
                }
            } catch {
                // Token might not exist
                continue;
            }
        }
    }

    /**
     * @notice Find all tokens violating market intent state restrictions
     * @return violatingTokens Array of token IDs violating the restrictions
     */
    function findMarketIntentStateViolations() external view returns (uint256[] memory violatingTokens) {
        uint256 maxTokenId = ipb.nextTokenId();

        // First pass: count violations
        uint256 violationCount = 0;
        for (uint256 tokenId = 1; tokenId < maxTokenId; tokenId++) {
            if (!this.isTokenMarketIntentCompliant(tokenId)) {
                violationCount++;
            }
        }

        // Second pass: collect violations
        violatingTokens = new uint256[](violationCount);
        uint256 index = 0;

        for (uint256 tokenId = 1; tokenId < maxTokenId && index < violationCount; tokenId++) {
            if (!this.isTokenMarketIntentCompliant(tokenId)) {
                violatingTokens[index] = tokenId;
                index++;
            }
        }
    }

    /**
     * @notice Get detailed state and market intent information for a token
     * @param tokenId The token ID to examine
     * @return exists Whether the token exists
     * @return state The token's state
     * @return stateAllowsIntents Whether the state allows market intents
     * @return hasOffer Whether the token has an offer
     * @return hasProposal Whether the token has a rent proposal
     * @return compliant Whether the token is compliant with restrictions
     */
    function examineTokenMarketIntentState(uint256 tokenId) external view returns (
        bool exists,
        uint8 state,
        bool stateAllowsIntents,
        bool hasOffer,
        bool hasProposal,
        bool compliant
    ) {
        try ipb.getParcel(tokenId) returns (
            address owner,
            uint32, uint32, uint32, uint32,
            uint8 tokenState,
            address, uint64, uint64, uint120, uint64,
            string memory, string memory, string memory, string memory
        ) {
            exists = (owner != address(0) || tokenState == INACTIVE_SUBDIVIDED || tokenState == INACTIVE_MERGED);
            state = tokenState;
            stateAllowsIntents = (owner != address(0) && (tokenState == ACTIVE_AVAILABLE || tokenState == ACTIVE_LISTED));
        } catch {
            exists = false;
            state = STATE_NONE;
            stateAllowsIntents = false;
        }

        (address offerBuyer, , ) = ipb.offers(tokenId);
        (address proposer, , , , ) = ipb.rentProposals(tokenId);

        hasOffer = (offerBuyer != address(0));
        hasProposal = (proposer != address(0));

        compliant = this.isTokenMarketIntentCompliant(tokenId);
    }

    /**
     * @notice Manual test for market intents on available tokens
     */
    function test_marketIntentsOnAvailableTokens() public {
        // Genesis token starts as AVAILABLE
        assertTrue(stateAllowsMarketIntents(1), "AVAILABLE token should allow market intents");
        assertTrue(this.isTokenMarketIntentCompliant(1), "AVAILABLE token should be compliant");

        // Create an offer on available token
        uint128 offerAmount = 50e18;
        vm.prank(handler.bob());
        vm.deal(handler.bob(), offerAmount);
        ipb.exec{value: offerAmount}(6, abi.encode(1, offerAmount, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        assertTrue(this.isTokenMarketIntentCompliant(1), "AVAILABLE token with offer should be compliant");

        // Create a rent proposal
        uint256 rentTotal = 30e18;
        vm.prank(handler.charlie());
        vm.deal(handler.charlie(), rentTotal);
        ipb.exec{value: rentTotal}(9, abi.encode(1, 1e18, 30, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        assertTrue(this.isTokenMarketIntentCompliant(1), "AVAILABLE token with both intents should be compliant");
    }

    /**
     * @notice Manual test for market intents on listed tokens
     */
    function test_marketIntentsOnListedTokens() public {
        // List the token
        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(3, abi.encode(1, 100e18, 30 days, block.timestamp + 1 hours));

        assertTrue(stateAllowsMarketIntents(1), "LISTED token should allow market intents");
        assertTrue(this.isTokenMarketIntentCompliant(1), "LISTED token should be compliant");

        // Create an offer on listed token
        uint128 offerAmount = 50e18;
        vm.prank(handler.bob());
        vm.deal(handler.bob(), offerAmount);
        ipb.exec{value: offerAmount}(6, abi.encode(1, offerAmount, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        assertTrue(this.isTokenMarketIntentCompliant(1), "LISTED token with offer should be compliant");
    }

    /**
     * @notice Manual test for market intents on rented tokens
     */
    function test_marketIntentsOnRentedTokens() public {
        // Create and accept a rental (this clears existing intents)
        uint256 rentTotal = 30e18;
        vm.prank(handler.bob());
        vm.deal(handler.bob(), rentTotal);
        ipb.exec{value: rentTotal}(9, abi.encode(1, 1e18, 30, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(11, abi.encode(1, block.timestamp + 30 minutes));

        // Rented token should not allow market intents
        assertFalse(stateAllowsMarketIntents(1), "RENTED token should not allow market intents");
        assertTrue(this.isTokenMarketIntentCompliant(1), "RENTED token with no intents should be compliant");

        // Attempting to create intents should fail (tested in contract level)
        // The invariant assumes the contract prevents creation correctly
    }

    /**
     * @notice Manual test for market intents on burned tokens
     */
    function test_marketIntentsOnBurnedTokens() public {
        // Create an offer first
        uint128 offerAmount = 50e18;
        vm.prank(handler.bob());
        vm.deal(handler.bob(), offerAmount);
        ipb.exec{value: offerAmount}(6, abi.encode(1, offerAmount, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Subdivide to burn the token (this should clear intents)
        uint256 fee = ipb.subdivideFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1));

        // Burned token should not allow market intents and should be compliant
        assertFalse(stateAllowsMarketIntents(1), "Burned token should not allow market intents");
        assertTrue(this.isTokenMarketIntentCompliant(1), "Burned token should be compliant (no intents)");

        // Check detailed state
        (bool exists, uint8 state, bool stateAllows, bool hasOffer, bool hasProposal, bool compliant) = this.examineTokenMarketIntentState(1);

        assertTrue(exists, "Burned token should still exist in data");
        assertEq(state, INACTIVE_SUBDIVIDED, "Should be in SUBDIVIDED state");
        assertFalse(stateAllows, "Should not allow market intents");
        assertFalse(hasOffer, "Should have no offer");
        assertFalse(hasProposal, "Should have no proposal");
        assertTrue(compliant, "Should be compliant");
    }

    /**
     * @notice Test market intent state statistics
     */
    function test_marketIntentStateStatistics() public {
        // Initially one available token
        (uint256 tokensChecked, uint256 allowedStateTokens, uint256 forbiddenStateTokens, uint256 violatingTokens, uint256 offersInForbiddenStates, uint256 proposalsInForbiddenStates) = this.getMarketIntentStateStatistics();

        assertGt(tokensChecked, 0, "Should have checked some tokens");
        assertEq(allowedStateTokens, 1, "Should have 1 token in allowed state initially");
        assertEq(forbiddenStateTokens, 0, "Should have no tokens in forbidden states initially");
        assertEq(violatingTokens, 0, "Should have no violations initially");

        // Create intents on available token
        uint128 offerAmount = 50e18;
        vm.prank(handler.bob());
        vm.deal(handler.bob(), offerAmount);
        ipb.exec{value: offerAmount}(6, abi.encode(1, offerAmount, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        uint256 rentTotal = 30e18;
        vm.prank(handler.charlie());
        vm.deal(handler.charlie(), rentTotal);
        ipb.exec{value: rentTotal}(9, abi.encode(1, 1e18, 30, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Statistics should show no violations
        (tokensChecked, allowedStateTokens, forbiddenStateTokens, violatingTokens, offersInForbiddenStates, proposalsInForbiddenStates) = this.getMarketIntentStateStatistics();

        assertEq(violatingTokens, 0, "Should have no violations with intents on allowed state");

        // Find violations (should be empty)
        uint256[] memory violations = this.findMarketIntentStateViolations();
        assertEq(violations.length, 0, "Should find no violations");
    }

    /**
     * @notice Test edge cases for market intent state restrictions
     */
    function test_marketIntentStateEdgeCases() public {
        // Test with non-existent token
        assertFalse(stateAllowsMarketIntents(999999), "Non-existent token should not allow market intents");
        assertTrue(this.isTokenMarketIntentCompliant(999999), "Non-existent token should be compliant");

        // Test examination of non-existent token
        (bool exists, uint8 state, bool stateAllows, bool hasOffer, bool hasProposal, bool compliant) = this.examineTokenMarketIntentState(999999);

        assertFalse(exists, "Non-existent token should not exist");
        assertEq(state, STATE_NONE, "Non-existent token should have NONE state");
        assertFalse(stateAllows, "Non-existent token should not allow intents");
        assertFalse(hasOffer, "Non-existent token should have no offer");
        assertFalse(hasProposal, "Non-existent token should have no proposal");
        assertTrue(compliant, "Non-existent token should be compliant");
    }
}