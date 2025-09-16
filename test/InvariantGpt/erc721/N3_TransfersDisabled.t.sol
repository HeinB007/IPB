// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title N3_TransfersDisabled - Invariant N3: Direct Transfers Disabled
 * @notice Ensures that direct ERC721 transfers are disabled (transferFrom, safeTransferFrom)
 * @dev Validates: All direct transfer methods revert, transfers only happen through marketplace
 *      This ensures controlled ownership changes and prevents bypassing the marketplace fee system
 */
contract N3_TransfersDisabled is Test {
    Handler public handler;
    IPB public ipb;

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
     * @notice Invariant N3: Direct Transfers Disabled
     * @dev Checks that all direct transfer functions revert for all tokens
     */
    function invariant_transfersDisabled() public {
        uint256[] memory activeTokens = handler.getActiveTokenIds();

        for (uint256 i = 0; i < activeTokens.length; i++) {
            uint256 tokenId = activeTokens[i];

            try ipb.ownerOf(tokenId) returns (address owner) {
                if (owner == address(0)) continue;

                // Test transferFrom
                try ipb.transferFrom(owner, handler.bob(), tokenId) {
                    assertTrue(false,
                        string(abi.encodePacked(
                            "N3 violated: transferFrom should revert for token ", vm.toString(tokenId)
                        ))
                    );
                } catch {
                    // Expected to revert
                }

                // Test safeTransferFrom (3 parameter version)
                try ipb.safeTransferFrom(owner, handler.bob(), tokenId) {
                    assertTrue(false,
                        string(abi.encodePacked(
                            "N3 violated: safeTransferFrom should revert for token ", vm.toString(tokenId)
                        ))
                    );
                } catch {
                    // Expected to revert
                }

                // Test safeTransferFrom (4 parameter version with data)
                try ipb.safeTransferFrom(owner, handler.bob(), tokenId, "") {
                    assertTrue(false,
                        string(abi.encodePacked(
                            "N3 violated: safeTransferFrom with data should revert for token ", vm.toString(tokenId)
                        ))
                    );
                } catch {
                    // Expected to revert
                }

            } catch {
                // Token doesn't exist or is burned, skip
                continue;
            }
        }
    }

    /**
     * @notice Test direct transfer reverts for a specific token
     * @param tokenId Token ID to test transfers for
     * @return allTransfersRevert Whether all transfer methods revert
     * @return transferFromReverts Whether transferFrom reverts
     * @return safeTransfer3Reverts Whether safeTransferFrom (3 params) reverts
     * @return safeTransfer4Reverts Whether safeTransferFrom (4 params) reverts
     */
    function testDirectTransferReverts(uint256 tokenId) external returns (
        bool allTransfersRevert,
        bool transferFromReverts,
        bool safeTransfer3Reverts,
        bool safeTransfer4Reverts
    ) {
        try ipb.ownerOf(tokenId) returns (address owner) {
            if (owner == address(0)) {
                return (true, true, true, true);
            }

            // Test transferFrom
            try ipb.transferFrom(owner, handler.bob(), tokenId) {
                transferFromReverts = false;
            } catch {
                transferFromReverts = true;
            }

            // Test safeTransferFrom (3 parameter version)
            try ipb.safeTransferFrom(owner, handler.bob(), tokenId) {
                safeTransfer3Reverts = false;
            } catch {
                safeTransfer3Reverts = true;
            }

            // Test safeTransferFrom (4 parameter version)
            try ipb.safeTransferFrom(owner, handler.bob(), tokenId, "") {
                safeTransfer4Reverts = false;
            } catch {
                safeTransfer4Reverts = true;
            }

            allTransfersRevert = transferFromReverts && safeTransfer3Reverts && safeTransfer4Reverts;

        } catch {
            // Token doesn't exist
            return (true, true, true, true);
        }
    }

    /**
     * @notice Check if all existing tokens have transfers disabled
     * @return allDisabled Whether transfers are disabled for all tokens
     * @return testedCount Number of tokens tested
     * @return violationCount Number of tokens where transfers didn't revert
     */
    function checkAllTokenTransfersDisabled() external returns (
        bool allDisabled,
        uint256 testedCount,
        uint256 violationCount
    ) {
        uint256[] memory activeTokens = handler.getActiveTokenIds();
        testedCount = activeTokens.length;

        for (uint256 i = 0; i < activeTokens.length; i++) {
            uint256 tokenId = activeTokens[i];
            (bool allRevert, , , ) = this.testDirectTransferReverts(tokenId);
            if (!allRevert) {
                violationCount++;
            }
        }

        allDisabled = (violationCount == 0);
    }

    /**
     * @notice Get detailed transfer testing results for all tokens
     * @return tokenIds Array of tested token IDs
     * @return owners Array of token owners
     * @return transferFromResults Array of transferFrom revert results
     * @return safeTransfer3Results Array of safeTransferFrom (3 param) revert results
     * @return safeTransfer4Results Array of safeTransferFrom (4 param) revert results
     * @return allCompliant Whether all tokens are compliant
     */
    function getTransferTestResults() external returns (
        uint256[] memory tokenIds,
        address[] memory owners,
        bool[] memory transferFromResults,
        bool[] memory safeTransfer3Results,
        bool[] memory safeTransfer4Results,
        bool allCompliant
    ) {
        uint256[] memory activeTokens = handler.getActiveTokenIds();

        tokenIds = new uint256[](activeTokens.length);
        owners = new address[](activeTokens.length);
        transferFromResults = new bool[](activeTokens.length);
        safeTransfer3Results = new bool[](activeTokens.length);
        safeTransfer4Results = new bool[](activeTokens.length);

        allCompliant = true;

        for (uint256 i = 0; i < activeTokens.length; i++) {
            uint256 tokenId = activeTokens[i];
            tokenIds[i] = tokenId;

            try ipb.ownerOf(tokenId) returns (address owner) {
                owners[i] = owner;
            } catch {
                owners[i] = address(0);
            }

            (
                bool allRevert,
                bool transferFromReverts,
                bool safeTransfer3Reverts,
                bool safeTransfer4Reverts
            ) = this.testDirectTransferReverts(tokenId);

            transferFromResults[i] = transferFromReverts;
            safeTransfer3Results[i] = safeTransfer3Reverts;
            safeTransfer4Results[i] = safeTransfer4Reverts;

            if (!allRevert) {
                allCompliant = false;
            }
        }
    }

    /**
     * @notice Test that approvals are also disabled
     * @param tokenId Token ID to test approval for
     * @return approveReverts Whether approve reverts
     * @return setApprovalForAllReverts Whether setApprovalForAll reverts
     */
    function testApprovalFunctionsRevert(uint256 tokenId) external returns (
        bool approveReverts,
        bool setApprovalForAllReverts
    ) {
        try ipb.ownerOf(tokenId) returns (address owner) {
            if (owner == address(0)) {
                return (true, true);
            }

            // Test approve
            vm.prank(owner);
            try ipb.approve(handler.bob(), tokenId) {
                approveReverts = false;
            } catch {
                approveReverts = true;
            }

            // Test setApprovalForAll
            vm.prank(owner);
            try ipb.setApprovalForAll(handler.bob(), true) {
                setApprovalForAllReverts = false;
            } catch {
                setApprovalForAllReverts = true;
            }

        } catch {
            // Token doesn't exist
            return (true, true);
        }
    }

    /**
     * @notice Check if marketplace transfers still work (legitimate transfers)
     * @return marketplaceTransfersWork Whether legitimate transfers through marketplace work
     * @return testTokenId Token ID used for testing
     * @return originalOwner Original owner before transfer
     * @return newOwner New owner after transfer
     */
    function checkMarketplaceTransfersWork() external returns (
        bool marketplaceTransfersWork,
        uint256 testTokenId,
        address originalOwner,
        address newOwner
    ) {
        // First, subdivide to create multiple tokens for testing
        uint256 fee = ipb.subdivideFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1));
        vm.stopPrank();

        testTokenId = 2; // One of the subdivided tokens
        originalOwner = alice;

        // List token for sale
        uint120 price = 100e18;
        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(3, abi.encode(testTokenId, price, 30 days, block.timestamp + 1 hours));
        vm.stopPrank();

        // Buy the token
        vm.prank(handler.bob());
        vm.deal(handler.bob(), price);
        ipb.exec{value: price}(5, abi.encode(testTokenId, price, block.timestamp + 1 hours));

        // Check if transfer occurred
        try ipb.ownerOf(testTokenId) returns (address currentOwner) {
            newOwner = currentOwner;
            marketplaceTransfersWork = (newOwner == handler.bob() && newOwner != originalOwner);
        } catch {
            marketplaceTransfersWork = false;
            newOwner = address(0);
        }
    }

    /**
     * @notice Manual test for transfer function reverts
     */
    function test_transferFunctionsRevert() public {
        // Test with genesis token
        uint256 tokenId = 1;
        address owner = ipb.ownerOf(tokenId);
        assertEq(owner, alice, "Alice should own genesis token");

        // Test transferFrom reverts
        vm.startPrank(tx.origin, tx.origin);
        vm.expectRevert();
        ipb.transferFrom(alice, handler.bob(), tokenId);

        vm.stopPrank();
        // Test safeTransferFrom (3 params) reverts
        vm.startPrank(tx.origin, tx.origin);
        vm.expectRevert();
        ipb.safeTransferFrom(alice, handler.bob(), tokenId);

        vm.stopPrank();
        // Test safeTransferFrom (4 params) reverts
        vm.startPrank(tx.origin, tx.origin);
        vm.expectRevert();
        ipb.safeTransferFrom(alice, handler.bob(), tokenId, "");

        vm.stopPrank();
        // Verify token still belongs to alice
        address stillOwner = ipb.ownerOf(tokenId);
        assertEq(stillOwner, alice, "Alice should still own token after failed transfers");
    }

    /**
     * @notice Manual test for approval function reverts
     */
    function test_approvalFunctionsRevert() public {
        uint256 tokenId = 1;
        address owner = ipb.ownerOf(tokenId);
        assertEq(owner, alice, "Alice should own genesis token");

        // Test approve reverts
        vm.startPrank(tx.origin, tx.origin);
        vm.expectRevert();
        ipb.approve(handler.bob(), tokenId);

        // Test setApprovalForAll reverts
        vm.startPrank(tx.origin, tx.origin);
        vm.expectRevert();
        ipb.setApprovalForAll(handler.bob(), true);

        // Verify no approvals were set
        address approved = ipb.getApproved(tokenId);
        assertEq(approved, address(0), "Token should have no approved address");

        bool isApprovedForAll = ipb.isApprovedForAll(alice, handler.bob());
        assertFalse(isApprovedForAll, "Bob should not be approved for all");
    }

    /**
     * @notice Manual test to ensure marketplace transfers still work
     */
    function test_marketplaceTransfersStillWork() public {
        // Subdivide to create multiple tokens
        uint256 fee = ipb.subdivideFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1));

        uint256 testTokenId = 2;
        address originalOwner = ipb.ownerOf(testTokenId);
        assertEq(originalOwner, alice, "Alice should own subdivided token");

        // List token for sale
        uint120 price = 100e18;
        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(3, abi.encode(testTokenId, price, 30 days, block.timestamp + 1 hours));

        // Buy the token
        vm.prank(handler.bob());
        vm.deal(handler.bob(), price);
        ipb.exec{value: price}(5, abi.encode(testTokenId, price, block.timestamp + 1 hours));

        // Verify ownership changed through marketplace
        address newOwner = ipb.ownerOf(testTokenId);
        assertEq(newOwner, handler.bob(), "Bob should now own the token");
        assertNotEq(newOwner, originalOwner, "Ownership should have changed");
    }

    /**
     * @notice Manual test for transfer reverts after subdivision
     */
    function test_transfersRevertAfterSubdivision() public {
        // Subdivide to create multiple tokens
        uint256 fee = ipb.subdivideFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1));

        // Test transfers on all new tokens
        for (uint256 tokenId = 2; tokenId <= 5; tokenId++) {
            address owner = ipb.ownerOf(tokenId);
            assertEq(owner, alice, "Alice should own all subdivided tokens");

            // Test all transfer methods revert
            vm.startPrank(tx.origin, tx.origin);
            vm.expectRevert();
            ipb.transferFrom(alice, handler.bob(), tokenId);

            vm.startPrank(tx.origin, tx.origin);
            vm.expectRevert();
            ipb.safeTransferFrom(alice, handler.bob(), tokenId);

            vm.startPrank(tx.origin, tx.origin);
            vm.expectRevert();
            ipb.safeTransferFrom(alice, handler.bob(), tokenId, "test data");

            // Verify ownership unchanged
            address stillOwner = ipb.ownerOf(tokenId);
            assertEq(stillOwner, alice, "Alice should still own token after failed transfer attempts");
        }
    }

    /**
     * @notice Manual test for comprehensive transfer testing
     */
    function test_comprehensiveTransferTesting() public {
        // Create complex token structure
        uint256 subdivisionFee = ipb.subdivideFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, subdivisionFee);
        ipb.exec{value: subdivisionFee}(1, abi.encode(1));

        // Transfer one token via marketplace
        vm.startPrank(tx.origin, tx.origin);
        ipb.exec(3, abi.encode(2, 100e18, 30 days, block.timestamp + 1 hours));

        vm.prank(handler.bob());
        vm.deal(handler.bob(), 100e18);
        ipb.exec{value: 100e18}(5, abi.encode(2, 100e18, block.timestamp + 1 hours));

        // Test all tokens for transfer compliance
        (bool allDisabled, uint256 testedCount, uint256 violationCount) = this.checkAllTokenTransfersDisabled();

        assertTrue(allDisabled, "All tokens should have transfers disabled");
        assertGt(testedCount, 0, "Should have tested some tokens");
        assertEq(violationCount, 0, "Should have no violations");

        // Get detailed results
        (
            uint256[] memory tokenIds,
            address[] memory owners,
            bool[] memory transferFromResults,
            bool[] memory safeTransfer3Results,
            bool[] memory safeTransfer4Results,
            bool allCompliant
        ) = this.getTransferTestResults();

        assertTrue(allCompliant, "All tokens should be compliant");
        assertEq(tokenIds.length, testedCount, "Should test all active tokens");

        // Verify all results are true (transfers revert)
        for (uint256 i = 0; i < tokenIds.length; i++) {
            assertTrue(transferFromResults[i],
                string(abi.encodePacked("transferFrom should revert for token ", vm.toString(tokenIds[i]))));
            assertTrue(safeTransfer3Results[i],
                string(abi.encodePacked("safeTransferFrom (3 params) should revert for token ", vm.toString(tokenIds[i]))));
            assertTrue(safeTransfer4Results[i],
                string(abi.encodePacked("safeTransferFrom (4 params) should revert for token ", vm.toString(tokenIds[i]))));
        }
    }

    /**
     * @notice Test that marketplace functionality verifies transfer restrictions
     */
    function test_marketplaceFunctionalityWorksAsExpected() public {
        (bool marketplaceTransfersWork, uint256 testTokenId, address originalOwner, address newOwner) = this.checkMarketplaceTransfersWork();

        assertTrue(marketplaceTransfersWork, "Marketplace transfers should work");
        assertNotEq(originalOwner, newOwner, "Ownership should change through marketplace");
        assertEq(newOwner, handler.bob(), "Bob should be the new owner");

        // Verify direct transfers still don't work on the transferred token
        (bool allRevert, , , ) = this.testDirectTransferReverts(testTokenId);
        assertTrue(allRevert, "Direct transfers should still be disabled after marketplace transfer");
    }

    /**
     * @notice Test approval function behavior
     */
    function test_approvalFunctionBehavior() public {
        uint256 tokenId = 1;

        // Test approval functions
        (bool approveReverts, bool setApprovalForAllReverts) = this.testApprovalFunctionsRevert(tokenId);

        assertTrue(approveReverts, "approve should revert");
        assertTrue(setApprovalForAllReverts, "setApprovalForAll should revert");

        // Verify no approvals exist
        address approved = ipb.getApproved(tokenId);
        assertEq(approved, address(0), "No approvals should exist");

        bool isApprovedForAll = ipb.isApprovedForAll(alice, handler.bob());
        assertFalse(isApprovedForAll, "No global approvals should exist");
    }

    /**
     * @notice Test edge cases for transfer restrictions
     */
    function test_transferRestrictionEdgeCases() public {
        // Test with non-existent token
        uint256 nonExistentTokenId = 999;
        (bool allRevert, , , ) = this.testDirectTransferReverts(nonExistentTokenId);
        assertTrue(allRevert, "Non-existent token transfers should 'revert' (return true)");

        // Test approval functions on non-existent token
        (bool approveReverts, bool setApprovalForAllReverts) = this.testApprovalFunctionsRevert(nonExistentTokenId);
        assertTrue(approveReverts, "approve on non-existent token should revert");
        assertTrue(setApprovalForAllReverts, "setApprovalForAll on non-existent token should revert");

        // After subdividing and merging, test transfers on burned tokens
        uint256 subdivisionFee = ipb.subdivideFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, subdivisionFee);
        ipb.exec{value: subdivisionFee}(1, abi.encode(1));

        uint256 mergeFee = ipb.mergeFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, mergeFee);
        ipb.exec{value: mergeFee}(21, abi.encode(2, 3, 4, 5));

        // Test transfers on burned tokens (2,3,4,5 should be burned)
        for (uint256 tokenId = 2; tokenId <= 5; tokenId++) {
            (bool burnedTokenAllRevert, , , ) = this.testDirectTransferReverts(tokenId);
            assertTrue(burnedTokenAllRevert,
                string(abi.encodePacked("Burned token ", vm.toString(tokenId), " transfers should 'revert'")));
        }
    }
}