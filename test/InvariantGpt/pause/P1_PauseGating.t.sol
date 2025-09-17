// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title P1_PauseGating - Invariant P1: Pause Gating
 * @notice Ensures that when paused, only safe operations are allowed
 * @dev Validates: When paused, only withdrawCredits, cancelOffer, cancelRentProposal are allowed
 *      All other operations should revert when the contract is paused
 */
contract P1_PauseGating is Test {
    Handler public handler;
    IPB public ipb;

    address public alice;
    address public feeRecipient;

    // Operation codes
    uint8 constant OP_SUBDIVIDE = 1;
    uint8 constant OP_LIST_FOR_SALE = 3;
    uint8 constant OP_CANCEL_LISTING = 4;
    uint8 constant OP_BUY_LISTED = 5;
    uint8 constant OP_MAKE_OFFER = 6;
    uint8 constant OP_CANCEL_OFFER = 7;
    uint8 constant OP_ACCEPT_OFFER = 8;
    uint8 constant OP_PROPOSE_RENTAL = 9;
    uint8 constant OP_CANCEL_RENT_PROPOSAL = 10;
    uint8 constant OP_ACCEPT_RENTAL = 11;
    uint8 constant OP_END_RENTAL = 12;
    uint8 constant OP_UPDATE_METADATA = 13;
    uint8 constant OP_WITHDRAW_CREDITS = 15;
    uint8 constant OP_MERGE = 21;

    function setUp() public {
        alice = tx.origin;
        feeRecipient = makeAddr("feeRecipient");
        ipb = new IPB(alice, feeRecipient);
        handler = new Handler(ipb);
        targetContract(address(handler));
    }

    /**
     * @notice Invariant P1: Pause Gating
     * @dev Checks that pause state changes are properly tracked and enforced
     */
    function invariant_pauseGating() public view {
        bool isPaused = ipb.paused();

        // Verify pause state determinism
        bool pauseCheck1 = ipb.paused();
        bool pauseCheck2 = ipb.paused();
        assertEq(pauseCheck1, pauseCheck2, "Pause state should be deterministic");

        // Verify Handler's pause state tracking is consistent
        uint256 pauseChangeCount = handler.getPauseStateChangeCount();

        // If we have pause state changes, verify they are logical
        if (pauseChangeCount > 0) {
            Handler.PauseStateChange memory lastChange = handler.getPauseStateChange(pauseChangeCount - 1);

            // Current pause state should match the last recorded change
            assertEq(
                isPaused, lastChange.nowPaused,
                "Current pause state should match last tracked change"
            );

            // Verify state changes are alternating (paused -> unpaused -> paused, etc.)
            for (uint256 i = 1; i < pauseChangeCount; i++) {
                Handler.PauseStateChange memory prevChange = handler.getPauseStateChange(i - 1);
                Handler.PauseStateChange memory currChange = handler.getPauseStateChange(i);

                assertEq(
                    prevChange.nowPaused, currChange.wasPaused,
                    string(abi.encodePacked(
                        "P1 violated: Pause state transition ", vm.toString(i),
                        " is inconsistent: prev.nowPaused=", prevChange.nowPaused ? "true" : "false",
                        " != curr.wasPaused=", currChange.wasPaused ? "true" : "false"
                    ))
                );

                assertTrue(
                    prevChange.nowPaused != currChange.nowPaused,
                    string(abi.encodePacked(
                        "P1 violated: Pause state change ", vm.toString(i),
                        " should actually change state, but both are ",
                        currChange.nowPaused ? "true" : "false"
                    ))
                );
            }
        }

        // The actual operation gating is tested by Handler.testOperationWhilePaused()
        // which attempts forbidden operations when paused and verifies they revert.
        // This invariant focuses on state consistency and change tracking.
    }

    /**
     * @notice Check current pause status
     * @return isPaused Whether the contract is currently paused
     */
    function getCurrentPauseStatus() external view returns (bool isPaused) {
        return ipb.paused();
    }

    /**
     * @notice Get list of operations that should be allowed when paused
     * @return allowedOps Array of operation codes allowed during pause
     * @return opNames Array of operation names for reference
     */
    function getAllowedOperationsWhenPaused() external pure returns (
        uint8[] memory allowedOps,
        string[] memory opNames
    ) {
        allowedOps = new uint8[](5);
        opNames = new string[](5);

        allowedOps[0] = OP_CANCEL_LISTING;  // op 4
        opNames[0] = "cancelListing";

        allowedOps[1] = OP_CANCEL_OFFER;    // op 7
        opNames[1] = "cancelOffer";

        allowedOps[2] = OP_CANCEL_RENT_PROPOSAL;  // op 10
        opNames[2] = "cancelRentProposal";

        allowedOps[3] = OP_END_RENTAL;      // op 12
        opNames[3] = "endRental";

        allowedOps[4] = OP_WITHDRAW_CREDITS;  // op 15
        opNames[4] = "withdrawCredits";
    }

    /**
     * @notice Get list of operations that should be blocked when paused
     * @return blockedOps Array of operation codes blocked during pause
     * @return opNames Array of operation names for reference
     */
    function getBlockedOperationsWhenPaused() external pure returns (
        uint8[] memory blockedOps,
        string[] memory opNames
    ) {
        blockedOps = new uint8[](9);
        opNames = new string[](9);

        blockedOps[0] = OP_SUBDIVIDE;      // op 1
        opNames[0] = "subdivide";

        blockedOps[1] = OP_LIST_FOR_SALE;  // op 3
        opNames[1] = "listForSale";

        blockedOps[2] = OP_BUY_LISTED;     // op 5
        opNames[2] = "buyListed";

        blockedOps[3] = OP_MAKE_OFFER;     // op 6
        opNames[3] = "makeOffer";

        blockedOps[4] = OP_ACCEPT_OFFER;   // op 8
        opNames[4] = "acceptOffer";

        blockedOps[5] = OP_PROPOSE_RENTAL; // op 9
        opNames[5] = "proposeRental";

        blockedOps[6] = OP_ACCEPT_RENTAL;  // op 11
        opNames[6] = "acceptRental";

        blockedOps[7] = OP_UPDATE_METADATA; // op 13
        opNames[7] = "updateMetadata";

        blockedOps[8] = OP_MERGE;          // op 21
        opNames[8] = "merge";
    }

    /**
     * @notice Test an operation during pause to see if it's blocked
     * @param opCode Operation code to test
     * @param data Operation data
     * @param value ETH value to send
     * @param executor Address executing the operation
     * @return isBlocked Whether the operation was blocked
     * @return errorMessage Error message if blocked
     */
    function testOperationDuringPause(
        uint8 opCode,
        bytes memory data,
        uint256 value,
        address executor
    ) external returns (
        bool isBlocked,
        string memory errorMessage
    ) {
        require(ipb.paused(), "Contract must be paused for this test");

        vm.prank(executor);
        vm.deal(executor, value);

        try ipb.exec{value: value}(opCode, data) {
            isBlocked = false;
            errorMessage = "Operation succeeded unexpectedly";
        } catch Error(string memory reason) {
            isBlocked = true;
            errorMessage = reason;
        } catch (bytes memory) {
            isBlocked = true;
            errorMessage = "Operation reverted with low-level error";
        }
    }

    /**
     * @notice Test all operations during pause to verify gating
     * @return allowedResults Results for allowed operations
     * @return blockedResults Results for blocked operations
     * @return allAllowedWork Whether all allowed operations work
     * @return allBlockedRevert Whether all blocked operations revert
     */
    function testAllOperationsDuringPause() external returns (
        bool[] memory allowedResults,
        bool[] memory blockedResults,
        bool allAllowedWork,
        bool allBlockedRevert
    ) {
        require(ipb.paused(), "Contract must be paused for this test");

        // First create some credits and offers for testing cancellation
        // Note: This requires the contract to be unpaused temporarily
        vm.startPrank(tx.origin, tx.origin);
        ipb.setPaused(false);

        // Create credits by making and canceling an offer
        vm.prank(handler.bob());
        vm.deal(handler.bob(), 50e18);
        ipb.exec{value: 50e18}(OP_MAKE_OFFER, abi.encode(1, 50e18, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Create a rental proposal
        vm.prank(handler.charlie());
        vm.deal(handler.charlie(), 30e18);
        ipb.exec{value: 30e18}(OP_PROPOSE_RENTAL, abi.encode(1, 1e18, 30, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Pause again
        vm.startPrank(tx.origin, tx.origin);
        ipb.setPaused(true);

        // Test allowed operations
        (uint8[] memory allowedOps, ) = this.getAllowedOperationsWhenPaused();
        allowedResults = new bool[](allowedOps.length);
        allAllowedWork = true;

        // Test withdrawCredits (after creating some credits)
        vm.prank(handler.bob());
        ipb.exec(OP_CANCEL_OFFER, abi.encode(1)); // This should work and create credits

        vm.prank(handler.bob());
        try ipb.exec(OP_WITHDRAW_CREDITS, abi.encode(1e18)) {
            allowedResults[0] = true;
        } catch {
            allowedResults[0] = false;
            allAllowedWork = false;
        }

        // Test cancelOffer (create new offer first)
        vm.startPrank(tx.origin, tx.origin);
        ipb.setPaused(false);
        vm.prank(handler.dave());
        vm.deal(handler.dave(), 40e18);
        ipb.exec{value: 40e18}(OP_MAKE_OFFER, abi.encode(1, 40e18, block.timestamp + 1 hours, block.timestamp + 30 minutes));
        vm.startPrank(tx.origin, tx.origin);
        ipb.setPaused(true);

        vm.prank(handler.dave());
        try ipb.exec(OP_CANCEL_OFFER, abi.encode(1)) {
            allowedResults[1] = true;
        } catch {
            allowedResults[1] = false;
            allAllowedWork = false;
        }

        // Test cancelRentProposal
        vm.prank(handler.charlie());
        try ipb.exec(OP_CANCEL_RENT_PROPOSAL, abi.encode(1)) {
            allowedResults[2] = true;
        } catch {
            allowedResults[2] = false;
            allAllowedWork = false;
        }

        // Test blocked operations
        (uint8[] memory blockedOps, ) = this.getBlockedOperationsWhenPaused();
        blockedResults = new bool[](blockedOps.length);
        allBlockedRevert = true;

        for (uint256 i = 0; i < blockedOps.length; i++) {
            uint8 opCode = blockedOps[i];
            bytes memory testData;
            uint256 testValue = 0;

            // Prepare appropriate test data for each operation
            if (opCode == OP_SUBDIVIDE) {
                testData = abi.encode(1);
                testValue = ipb.subdivideFeeNative();
            } else if (opCode == OP_LIST_FOR_SALE) {
                testData = abi.encode(1, 100e18, 30 days, block.timestamp + 1 hours);
            } else if (opCode == OP_MAKE_OFFER) {
                testData = abi.encode(1, 50e18, block.timestamp + 1 hours, block.timestamp + 30 minutes);
                testValue = 50e18;
            } else if (opCode == OP_PROPOSE_RENTAL) {
                testData = abi.encode(1, 1e18, 30, block.timestamp + 1 hours, block.timestamp + 30 minutes);
                testValue = 30e18;
            } else {
                testData = abi.encode(1); // Generic single parameter
            }

            vm.prank(handler.eve());
            vm.deal(handler.eve(), testValue);
            try ipb.exec{value: testValue}(opCode, testData) {
                blockedResults[i] = false; // Operation succeeded (shouldn't during pause)
                allBlockedRevert = false;
            } catch {
                blockedResults[i] = true; // Operation was blocked (expected)
            }
        }
    }

    /**
     * @notice Manual test for pause functionality
     */
    function test_pauseFunctionality() public {
        // Initially should not be paused
        assertFalse(ipb.paused(), "Contract should not be paused initially");

        // Pause the contract
        vm.startPrank(tx.origin, tx.origin);
        ipb.setPaused(true);

        assertTrue(ipb.paused(), "Contract should be paused after pause()");

        // Unpause the contract
        vm.startPrank(tx.origin, tx.origin);
        ipb.setPaused(false);

        assertFalse(ipb.paused(), "Contract should not be paused after unpause()");
    }

    /**
     * @notice Manual test for allowed operations during pause
     */
    function test_allowedOperationsDuringPause() public {
        // Create some credits and offers first
        vm.prank(handler.bob());
        vm.deal(handler.bob(), 50e18);
        ipb.exec{value: 50e18}(OP_MAKE_OFFER, abi.encode(1, 50e18, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Create a rental proposal
        vm.prank(handler.charlie());
        vm.deal(handler.charlie(), 30e18);
        ipb.exec{value: 30e18}(OP_PROPOSE_RENTAL, abi.encode(1, 1e18, 30, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Pause the contract
        vm.startPrank(tx.origin, tx.origin);
        ipb.setPaused(true);

        // Test that cancelOffer works during pause
        vm.prank(handler.bob());
        ipb.exec(OP_CANCEL_OFFER, abi.encode(1));

        // Verify offer was cancelled (should not exist)
        (address offerBuyer, , ) = ipb.offers(1);
        assertEq(offerBuyer, address(0), "Offer should be cancelled");

        // Test that withdrawCredits works during pause
        uint256 bobCredits = ipb.credits(handler.bob());
        assertGt(bobCredits, 0, "Bob should have credits from cancelled offer");

        vm.prank(handler.bob());
        ipb.exec(OP_WITHDRAW_CREDITS, abi.encode(bobCredits));

        uint256 bobCreditsAfter = ipb.credits(handler.bob());
        assertEq(bobCreditsAfter, 0, "Bob should have no credits after withdrawal");

        // Test that cancelRentProposal works during pause
        vm.prank(handler.charlie());
        ipb.exec(OP_CANCEL_RENT_PROPOSAL, abi.encode(1));

        // Verify proposal was cancelled
        (address proposer, , , , ) = ipb.rentProposals(1);
        assertEq(proposer, address(0), "Rental proposal should be cancelled");
    }

    /**
     * @notice Manual test for blocked operations during pause
     */
    function test_blockedOperationsDuringPause() public {
        // Pause the contract
        vm.startPrank(tx.origin, tx.origin);
        ipb.setPaused(true);

        // Test that subdivision is blocked
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, ipb.subdivideFeeNative());
        vm.expectRevert();
        ipb.exec{value: ipb.subdivideFeeNative()}(OP_SUBDIVIDE, abi.encode(1));

        // Test that listing is blocked
        vm.startPrank(tx.origin, tx.origin);
        vm.expectRevert();
        ipb.exec(OP_LIST_FOR_SALE, abi.encode(1, 100e18, 30 days, block.timestamp + 1 hours));

        // Test that making offers is blocked
        vm.prank(handler.bob());
        vm.deal(handler.bob(), 50e18);
        vm.expectRevert();
        ipb.exec{value: 50e18}(OP_MAKE_OFFER, abi.encode(1, 50e18, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Test that rental proposals are blocked
        vm.prank(handler.charlie());
        vm.deal(handler.charlie(), 30e18);
        vm.expectRevert();
        ipb.exec{value: 30e18}(OP_PROPOSE_RENTAL, abi.encode(1, 1e18, 30, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Test that merge is blocked
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, ipb.mergeFeeNative());
        vm.expectRevert();
        ipb.exec{value: ipb.mergeFeeNative()}(OP_MERGE, abi.encode(1, 2, 3, 4));
    }

    /**
     * @notice Manual test for comprehensive pause gating
     */
    function test_comprehensivePauseGating() public {
        // Setup: Create offers and proposals for cancellation testing
        vm.prank(handler.bob());
        vm.deal(handler.bob(), 50e18);
        ipb.exec{value: 50e18}(OP_MAKE_OFFER, abi.encode(1, 50e18, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        vm.prank(handler.charlie());
        vm.deal(handler.charlie(), 30e18);
        ipb.exec{value: 30e18}(OP_PROPOSE_RENTAL, abi.encode(1, 1e18, 30, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Pause the contract
        vm.startPrank(tx.origin, tx.origin);
        ipb.setPaused(true);

        // Test all operations systematically
        (uint8[] memory allowedOps, string[] memory allowedNames) = this.getAllowedOperationsWhenPaused();
        (uint8[] memory blockedOps, string[] memory blockedNames) = this.getBlockedOperationsWhenPaused();

        // All allowed operations should work
        for (uint256 i = 0; i < allowedOps.length; i++) {
            uint8 opCode = allowedOps[i];

            if (opCode == OP_CANCEL_OFFER) {
                // This should work
                vm.prank(handler.bob());
                ipb.exec(OP_CANCEL_OFFER, abi.encode(1));
            } else if (opCode == OP_CANCEL_RENT_PROPOSAL) {
                // This should work
                vm.prank(handler.charlie());
                ipb.exec(OP_CANCEL_RENT_PROPOSAL, abi.encode(1));
            } else if (opCode == OP_WITHDRAW_CREDITS) {
                // Bob should have credits from cancelled offer
                uint256 credits = ipb.credits(handler.bob());
                if (credits > 0) {
                    vm.prank(handler.bob());
                    ipb.exec(OP_WITHDRAW_CREDITS, abi.encode(credits));
                }
            }
        }

        // All blocked operations should revert
        for (uint256 i = 0; i < blockedOps.length; i++) {
            uint8 opCode = blockedOps[i];
            bytes memory testData;
            uint256 testValue = 0;

            // Prepare test data based on operation
            if (opCode == OP_SUBDIVIDE) {
                testData = abi.encode(1);
                testValue = ipb.subdivideFeeNative();
            } else if (opCode == OP_LIST_FOR_SALE) {
                testData = abi.encode(1, 100e18, 30 days, block.timestamp + 1 hours);
            } else if (opCode == OP_MAKE_OFFER) {
                testData = abi.encode(1, 25e18, block.timestamp + 1 hours, block.timestamp + 30 minutes);
                testValue = 25e18;
            } else if (opCode == OP_PROPOSE_RENTAL) {
                testData = abi.encode(1, 1e18, 20, block.timestamp + 1 hours, block.timestamp + 30 minutes);
                testValue = 20e18;
            } else {
                testData = abi.encode(1);
            }

            vm.prank(handler.dave());
            vm.deal(handler.dave(), testValue);
            vm.expectRevert();
            ipb.exec{value: testValue}(opCode, testData);
        }
    }

    /**
     * @notice Test pause/unpause access control
     */
    function test_pauseAccessControl() public {
        // Only admin should be able to pause
        vm.prank(handler.bob());
        vm.expectRevert();
        ipb.setPaused(true);

        vm.prank(handler.bob());
        vm.expectRevert();
        ipb.setPaused(false);

        // Admin should be able to pause/unpause
        vm.startPrank(tx.origin, tx.origin);
        ipb.setPaused(true);
        assertTrue(ipb.paused(), "Admin should be able to pause");

        vm.startPrank(tx.origin, tx.origin);
        ipb.setPaused(false);
        assertFalse(ipb.paused(), "Admin should be able to unpause");
    }

    /**
     * @notice Test that pause state persists across different operations
     */
    function test_pauseStatePersistence() public {
        // Pause and verify multiple times
        vm.startPrank(tx.origin, tx.origin);
        ipb.setPaused(true);
        assertTrue(ipb.paused(), "Should be paused after first pause");

        // Try an operation
        vm.prank(handler.bob());
        vm.deal(handler.bob(), 50e18);
        vm.expectRevert();
        ipb.exec{value: 50e18}(OP_MAKE_OFFER, abi.encode(1, 50e18, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Should still be paused
        assertTrue(ipb.paused(), "Should still be paused after failed operation");

        // Unpause and test operation works
        vm.startPrank(tx.origin, tx.origin);
        ipb.setPaused(false);
        assertFalse(ipb.paused(), "Should not be paused after unpause");

        // Now operation should work
        vm.prank(handler.bob());
        vm.deal(handler.bob(), 50e18);
        ipb.exec{value: 50e18}(OP_MAKE_OFFER, abi.encode(1, 50e18, block.timestamp + 1 hours, block.timestamp + 30 minutes));

        // Verify offer was created
        (address offerBuyer, uint128 amount, ) = ipb.offers(1);
        assertEq(offerBuyer, handler.bob(), "Offer should be created when not paused");
        assertEq(amount, 50e18, "Offer amount should be correct");
    }
}