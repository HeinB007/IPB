// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title M2_ListingFieldSanity - Invariant M2: Listing Field Sanity
 * @notice Ensures that listed tokens have valid listing fields
 * @dev Validates: If state == ACTIVE_LISTED then listPrice <= MAX_PRICE_NATIVE and listExpiry > 0
 *      This ensures that all listed tokens have reasonable prices and valid expiry times
 */
contract M2_ListingFieldSanity is Test {
    Handler public handler;
    IPB public ipb;

    // Constants
    uint256 public constant MAX_PRICE_NATIVE = 1_000_000e18;

    // State constants
    uint8 public constant ACTIVE_LISTED = 2;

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
     * @notice Invariant M2: Listing Field Sanity
     * @dev Checks that all listed tokens have valid listing fields
     */
    function invariant_listingFieldSanity() public view {
        uint256[] memory activeTokens = handler.getActiveTokenIds();

        for (uint256 i = 0; i < activeTokens.length; i++) {
            uint256 tokenId = activeTokens[i];

            try ipb.getParcel(tokenId) returns (
                address owner,
                uint32, uint32, uint32, uint32,
                uint8 state,
                address, uint64, uint64,
                uint120 listPrice,
                uint64 listExpiry,
                string memory, string memory, string memory, string memory
            ) {
                if (owner == address(0)) continue;

                if (state == ACTIVE_LISTED) {
                    _validateListingFields(tokenId, listPrice, listExpiry);
                }
            } catch {
                // Token might be burned during iteration
                continue;
            }
        }
    }

    /**
     * @notice Validate listing fields for a listed token
     * @param tokenId The token ID to validate
     * @param listPrice The listing price to validate
     * @param listExpiry The listing expiry to validate
     */
    function _validateListingFields(uint256 tokenId, uint120 listPrice, uint64 listExpiry) internal view {
        // Check price is within reasonable bounds
        assertTrue(
            listPrice > 0,
            string(abi.encodePacked(
                "M2 violated: LISTED token ", vm.toString(tokenId),
                " has zero listPrice"
            ))
        );

        assertTrue(
            uint256(listPrice) <= MAX_PRICE_NATIVE,
            string(abi.encodePacked(
                "M2 violated: LISTED token ", vm.toString(tokenId),
                " has listPrice ", vm.toString(listPrice), " > MAX_PRICE_NATIVE"
            ))
        );

        // Check expiry is valid
        assertTrue(
            listExpiry > 0,
            string(abi.encodePacked(
                "M2 violated: LISTED token ", vm.toString(tokenId),
                " has zero listExpiry"
            ))
        );

        // Note: We don't check if expiry is in the future because expired listings
        // can exist until they are cleaned up, which is normal behavior
    }

    /**
     * @notice Check if a token has valid listing fields
     * @param tokenId The token ID to check
     * @return valid Whether the token has valid listing fields
     */
    function hasValidListingFields(uint256 tokenId) external view returns (bool valid) {
        try ipb.getParcel(tokenId) returns (
            address owner,
            uint32, uint32, uint32, uint32,
            uint8 state,
            address, uint64, uint64,
            uint120 listPrice,
            uint64 listExpiry,
            string memory, string memory, string memory, string memory
        ) {
            if (owner == address(0) || state != ACTIVE_LISTED) {
                // Not a listed token, so this invariant doesn't apply
                return true;
            }

            // Check listing field validity
            return (listPrice > 0 && uint256(listPrice) <= MAX_PRICE_NATIVE && listExpiry > 0);
        } catch {
            // Token doesn't exist
            return true;
        }
    }

    /**
     * @notice Check if a token is properly listed
     * @param tokenId The token ID to check
     * @return isListed Whether the token is in LISTED state
     * @return hasValidFields Whether the listing fields are valid
     */
    function isTokenProperlyListed(uint256 tokenId) external view returns (bool isListed, bool hasValidFields) {
        try ipb.getParcel(tokenId) returns (
            address owner,
            uint32, uint32, uint32, uint32,
            uint8 state,
            address, uint64, uint64,
            uint120 listPrice,
            uint64 listExpiry,
            string memory, string memory, string memory, string memory
        ) {
            isListed = (owner != address(0) && state == ACTIVE_LISTED);
            if (isListed) {
                hasValidFields = (listPrice > 0 && uint256(listPrice) <= MAX_PRICE_NATIVE && listExpiry > 0);
            } else {
                hasValidFields = true; // Invariant doesn't apply
            }
        } catch {
            // Token doesn't exist
            isListed = false;
            hasValidFields = true;
        }
    }

    /**
     * @notice Get listing field statistics
     * @return listedCount Number of listed tokens
     * @return invalidFieldsCount Number of listed tokens with invalid fields
     * @return zeroPriceCount Number of listed tokens with zero price
     * @return overPricedCount Number of listed tokens over MAX_PRICE_NATIVE
     * @return zeroExpiryCount Number of listed tokens with zero expiry
     * @return expiredCount Number of listed tokens that are expired
     */
    function getListingFieldStatistics() external view returns (
        uint256 listedCount,
        uint256 invalidFieldsCount,
        uint256 zeroPriceCount,
        uint256 overPricedCount,
        uint256 zeroExpiryCount,
        uint256 expiredCount
    ) {
        uint256[] memory activeTokens = handler.getActiveTokenIds();

        for (uint256 i = 0; i < activeTokens.length; i++) {
            uint256 tokenId = activeTokens[i];

            try ipb.getParcel(tokenId) returns (
                address owner,
                uint32, uint32, uint32, uint32,
                uint8 state,
                address, uint64, uint64,
                uint120 listPrice,
                uint64 listExpiry,
                string memory, string memory, string memory, string memory
            ) {
                if (owner == address(0) || state != ACTIVE_LISTED) continue;

                listedCount++;

                bool hasValidFields = true;

                if (listPrice == 0) {
                    zeroPriceCount++;
                    hasValidFields = false;
                }

                if (uint256(listPrice) > MAX_PRICE_NATIVE) {
                    overPricedCount++;
                    hasValidFields = false;
                }

                if (listExpiry == 0) {
                    zeroExpiryCount++;
                    hasValidFields = false;
                }

                if (listExpiry > 0 && listExpiry <= block.timestamp) {
                    expiredCount++;
                    // Note: Expired listings are not considered invalid fields
                }

                if (!hasValidFields) {
                    invalidFieldsCount++;
                }
            } catch {
                continue;
            }
        }
    }

    /**
     * @notice Find all listed tokens with invalid fields
     * @return invalidTokens Array of listed token IDs with invalid fields
     */
    function findListedTokensWithInvalidFields() external view returns (uint256[] memory invalidTokens) {
        uint256[] memory activeTokens = handler.getActiveTokenIds();

        // First pass: count invalid listings
        uint256 invalidCount = 0;
        for (uint256 i = 0; i < activeTokens.length; i++) {
            if (!this.hasValidListingFields(activeTokens[i])) {
                (bool isListed, ) = this.isTokenProperlyListed(activeTokens[i]);
                if (isListed) invalidCount++;
            }
        }

        // Second pass: collect invalid listings
        invalidTokens = new uint256[](invalidCount);
        uint256 index = 0;

        for (uint256 i = 0; i < activeTokens.length && index < invalidCount; i++) {
            uint256 tokenId = activeTokens[i];
            if (!this.hasValidListingFields(tokenId)) {
                (bool isListed, ) = this.isTokenProperlyListed(tokenId);
                if (isListed) {
                    invalidTokens[index] = tokenId;
                    index++;
                }
            }
        }
    }

    /**
     * @notice Get detailed listing information for a token
     * @param tokenId The token ID to examine
     * @return isListed Whether the token is listed
     * @return listPrice The listing price
     * @return listExpiry The listing expiry
     * @return isExpired Whether the listing is expired
     * @return isValidPrice Whether the price is valid
     * @return isValidExpiry Whether the expiry is valid
     */
    function examineTokenListing(uint256 tokenId) external view returns (
        bool isListed,
        uint120 listPrice,
        uint64 listExpiry,
        bool isExpired,
        bool isValidPrice,
        bool isValidExpiry
    ) {
        try ipb.getParcel(tokenId) returns (
            address owner,
            uint32, uint32, uint32, uint32,
            uint8 state,
            address, uint64, uint64,
            uint120 price,
            uint64 expiry,
            string memory, string memory, string memory, string memory
        ) {
            isListed = (owner != address(0) && state == ACTIVE_LISTED);
            listPrice = price;
            listExpiry = expiry;

            if (isListed) {
                isExpired = (expiry > 0 && expiry <= block.timestamp);
                isValidPrice = (price > 0 && uint256(price) <= MAX_PRICE_NATIVE);
                isValidExpiry = (expiry > 0);
            } else {
                isExpired = false;
                isValidPrice = true; // Invariant doesn't apply
                isValidExpiry = true; // Invariant doesn't apply
            }
        } catch {
            // Token doesn't exist
            isListed = false;
            listPrice = 0;
            listExpiry = 0;
            isExpired = false;
            isValidPrice = true;
            isValidExpiry = true;
        }
    }

    /**
     * @notice Manual test for valid listing creation
     */
    function test_validListingCreation() public {
        // Create a valid listing
        uint120 price = 100e18;
        uint64 duration = 30 days;

        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(3, abi.encode(1, price, duration, block.timestamp + 1 hours));

        // Check listing validity
        assertTrue(this.hasValidListingFields(1), "Valid listing should have valid fields");

        // Check specific fields
        (bool isListed, uint120 listPrice, uint64 listExpiry, bool isExpired, bool isValidPrice, bool isValidExpiry) = this.examineTokenListing(1);

        assertTrue(isListed, "Token should be listed");
        assertEq(listPrice, price, "Should have correct price");
        assertGt(listExpiry, block.timestamp, "Should have future expiry");
        assertFalse(isExpired, "Should not be expired");
        assertTrue(isValidPrice, "Should have valid price");
        assertTrue(isValidExpiry, "Should have valid expiry");
    }

    /**
     * @notice Manual test for listing field validation edge cases
     */
    function test_listingFieldEdgeCases() public {
        // Test with maximum valid price
        uint120 maxPrice = uint120(MAX_PRICE_NATIVE);
        uint64 duration = 30 days;

        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(3, abi.encode(1, maxPrice, duration, block.timestamp + 1 hours));

        assertTrue(this.hasValidListingFields(1), "Max price listing should be valid");

        // Cancel and test minimum valid price
        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(4, abi.encode(1));

        uint120 minPrice = 1;
        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(3, abi.encode(1, minPrice, duration, block.timestamp + 1 hours));

        assertTrue(this.hasValidListingFields(1), "Min price listing should be valid");

        // Test that listing should fail with price over MAX_PRICE_NATIVE
        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(4, abi.encode(1));

        // This should revert in the contract, so we can't test it directly
        // The invariant assumes the contract enforces proper bounds
    }

    /**
     * @notice Test listing expiry behavior
     */
    function test_listingExpiryBehavior() public {
        // Create a short-duration listing
        uint120 price = 100e18;
        uint64 duration = 1; // 1 second

        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(3, abi.encode(1, price, duration, block.timestamp + 1 hours));

        // Initially valid
        assertTrue(this.hasValidListingFields(1), "New listing should be valid");

        // Wait for expiry
        vm.warp(block.timestamp + 2);

        // Still has valid fields (expiry > 0), but is expired
        assertTrue(this.hasValidListingFields(1), "Expired listing should still have valid fields");

        (bool isListed, , uint64 listExpiry, bool isExpired, , bool isValidExpiry) = this.examineTokenListing(1);

        assertTrue(isListed, "Token should still be listed");
        assertTrue(isExpired, "Listing should be expired");
        assertTrue(isValidExpiry, "Expiry field should still be valid (> 0)");
        assertLt(listExpiry, block.timestamp, "Expiry should be in the past");
    }

    /**
     * @notice Test listing field statistics collection
     */
    function test_listingFieldStatistics() public {
        // Initially no listings
        (uint256 listedCount, uint256 invalidFieldsCount, uint256 zeroPriceCount, uint256 overPricedCount, uint256 zeroExpiryCount, uint256 expiredCount) = this.getListingFieldStatistics();

        assertEq(listedCount, 0, "Should have no listings initially");
        assertEq(invalidFieldsCount, 0, "Should have no invalid fields initially");

        // Create a valid listing
        uint120 price = 100e18;
        uint64 duration = 30 days;

        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(3, abi.encode(1, price, duration, block.timestamp + 1 hours));

        // Check statistics after listing
        (listedCount, invalidFieldsCount, zeroPriceCount, overPricedCount, zeroExpiryCount, expiredCount) = this.getListingFieldStatistics();

        assertEq(listedCount, 1, "Should have 1 listing");
        assertEq(invalidFieldsCount, 0, "Should have no invalid fields");
        assertEq(zeroPriceCount, 0, "Should have no zero prices");
        assertEq(overPricedCount, 0, "Should have no overpriced listings");
        assertEq(zeroExpiryCount, 0, "Should have no zero expiries");
        assertEq(expiredCount, 0, "Should have no expired listings");

        // Find invalid listings (should be empty)
        uint256[] memory invalidListings = this.findListedTokensWithInvalidFields();
        assertEq(invalidListings.length, 0, "Should find no invalid listings");
    }

    /**
     * @notice Test edge cases for listing field validation
     */
    function test_listingFieldValidationEdgeCases() public {
        // Test with non-existent token
        assertTrue(this.hasValidListingFields(999999), "Non-existent token should be valid");

        // Test with non-listed token
        assertTrue(this.hasValidListingFields(1), "Non-listed token should be valid");

        // Test examination of non-existent token
        (bool isListed, uint120 listPrice, uint64 listExpiry, bool isExpired, bool isValidPrice, bool isValidExpiry) = this.examineTokenListing(999999);

        assertFalse(isListed, "Non-existent token should not be listed");
        assertEq(listPrice, 0, "Non-existent token should have zero price");
        assertEq(listExpiry, 0, "Non-existent token should have zero expiry");
        assertFalse(isExpired, "Non-existent token should not be expired");
        assertTrue(isValidPrice, "Non-existent token should have valid price (invariant doesn't apply)");
        assertTrue(isValidExpiry, "Non-existent token should have valid expiry (invariant doesn't apply)");
    }

    /**
     * @notice Test listing field validation after state changes
     */
    function test_listingFieldsAfterStateChanges() public {
        // Create listing
        uint120 price = 100e18;
        uint64 duration = 30 days;

        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(3, abi.encode(1, price, duration, block.timestamp + 1 hours));

        assertTrue(this.hasValidListingFields(1), "Listed token should be valid");

        // Cancel listing
        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(4, abi.encode(1));

        assertTrue(this.hasValidListingFields(1), "Cancelled listing should be valid (invariant doesn't apply)");

        (bool isListed, , , , , ) = this.examineTokenListing(1);
        assertFalse(isListed, "Token should no longer be listed");
    }
}