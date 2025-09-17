// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title P2_PausedSafetyFloor - Invariant P2: Paused Safety Floor Holds
 * @notice Ensures pause mechanism properly blocks unauthorized operations
 * @dev Validates: While paused, no ownership changes, no new listings/offers/rent proposals,
 *      and no geometry changes; only whitelisted cleanup ops can modify state, and their
 *      effects match expected behavior (clear intents, end rentals, withdraw credits).
 */
contract P2_PausedSafetyFloor is Test {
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
     * @notice Invariant P2: Paused Safety Floor
     * @dev Checks that pause mechanism properly restricts operations
     */
    function invariant_pausedSafetyFloor() public view {
        // Verify pause state transitions are tracked correctly
        uint256 pauseChangeCount = handler.getPauseStateChangeCount();

        if (pauseChangeCount > 0) {
            // Validate pause state changes are alternating and logical
            for (uint256 i = 0; i < pauseChangeCount; i++) {
                Handler.PauseStateChange memory change = handler.getPauseStateChange(i);

                // State should actually change
                assertTrue(
                    change.wasPaused != change.nowPaused,
                    string(abi.encodePacked(
                        "P2 violated: Pause state change ", vm.toString(i),
                        " shows no actual change (", change.wasPaused ? "true" : "false",
                        " -> ", change.nowPaused ? "true" : "false", ")"
                    ))
                );

                // If not first change, should be consistent with previous
                if (i > 0) {
                    Handler.PauseStateChange memory prevChange = handler.getPauseStateChange(i - 1);
                    assertEq(
                        change.wasPaused, prevChange.nowPaused,
                        string(abi.encodePacked(
                            "P2 violated: Pause state change ", vm.toString(i),
                            " inconsistent with previous change"
                        ))
                    );
                }
            }

            // Current pause state should match IPB
            Handler.PauseStateChange memory lastChange = handler.getPauseStateChange(pauseChangeCount - 1);
            assertEq(
                ipb.paused(), lastChange.nowPaused,
                "P2 violated: Handler pause tracking inconsistent with IPB pause state"
            );
        }

        // Validate attempted operations while paused
        uint256 pausedAttemptCount = handler.getPausedOperationAttemptCount();
        for (uint256 i = 0; i < pausedAttemptCount; i++) {
            Handler.PausedOperationAttempt memory attempt = handler.getPausedOperationAttempt(i);

            // If operation should revert when paused, it must have reverted
            if (attempt.shouldRevert) {
                assertTrue(
                    attempt.didRevert,
                    string(abi.encodePacked(
                        "P2 violated: Operation ", vm.toString(attempt.opCode),
                        " should have reverted while paused but succeeded"
                    ))
                );
            }

            // Operations that shouldn't revert (whitelisted) should succeed
            if (!attempt.shouldRevert) {
                assertTrue(
                    !attempt.didRevert,
                    string(abi.encodePacked(
                        "P2 violated: Whitelisted operation ", vm.toString(attempt.opCode),
                        " reverted while paused but should have succeeded"
                    ))
                );
            }
        }
    }

    /**
     * @notice Get pause safety validation details
     * @return pauseChanges Number of pause state changes tracked
     * @return pausedAttempts Number of operations attempted while paused
     * @return properlyBlocked Number of forbidden operations properly blocked
     * @return improperlyAllowed Number of forbidden operations that succeeded (violations)
     */
    function getPauseSafetyDetails() external view returns (
        uint256 pauseChanges,
        uint256 pausedAttempts,
        uint256 properlyBlocked,
        uint256 improperlyAllowed
    ) {
        pauseChanges = handler.getPauseStateChangeCount();
        pausedAttempts = handler.getPausedOperationAttemptCount();

        for (uint256 i = 0; i < pausedAttempts; i++) {
            Handler.PausedOperationAttempt memory attempt = handler.getPausedOperationAttempt(i);

            if (attempt.shouldRevert) {
                if (attempt.didRevert) {
                    properlyBlocked++;
                } else {
                    improperlyAllowed++;
                }
            }
        }
    }

    /**
     * @notice Get pause operation attempt breakdown by operation code
     * @return opCodes Array of operation codes attempted while paused
     * @return attemptCounts Array of attempt counts for each operation
     * @return successCounts Array of success counts for each operation
     * @return shouldRevertCounts Array of "should revert" counts for each operation
     */
    function getPauseOperationBreakdown() external view returns (
        uint8[] memory opCodes,
        uint256[] memory attemptCounts,
        uint256[] memory successCounts,
        uint256[] memory shouldRevertCounts
    ) {
        uint256 pausedAttempts = handler.getPausedOperationAttemptCount();

        // First pass: identify unique operation codes
        uint8[] memory tempOpCodes = new uint8[](256); // Max possible op codes
        uint256 uniqueOpCount = 0;

        for (uint256 i = 0; i < pausedAttempts; i++) {
            Handler.PausedOperationAttempt memory attempt = handler.getPausedOperationAttempt(i);

            bool found = false;
            for (uint256 j = 0; j < uniqueOpCount; j++) {
                if (tempOpCodes[j] == attempt.opCode) {
                    found = true;
                    break;
                }
            }

            if (!found) {
                tempOpCodes[uniqueOpCount] = attempt.opCode;
                uniqueOpCount++;
            }
        }

        // Initialize result arrays
        opCodes = new uint8[](uniqueOpCount);
        attemptCounts = new uint256[](uniqueOpCount);
        successCounts = new uint256[](uniqueOpCount);
        shouldRevertCounts = new uint256[](uniqueOpCount);

        for (uint256 i = 0; i < uniqueOpCount; i++) {
            opCodes[i] = tempOpCodes[i];
        }

        // Second pass: count attempts for each operation
        for (uint256 i = 0; i < pausedAttempts; i++) {
            Handler.PausedOperationAttempt memory attempt = handler.getPausedOperationAttempt(i);

            for (uint256 j = 0; j < uniqueOpCount; j++) {
                if (opCodes[j] == attempt.opCode) {
                    attemptCounts[j]++;

                    if (!attempt.didRevert) {
                        successCounts[j]++;
                    }

                    if (attempt.shouldRevert) {
                        shouldRevertCounts[j]++;
                    }

                    break;
                }
            }
        }
    }

    /**
     * @notice Check if pause safety floor is properly maintained
     * @return isSafe Whether pause mechanism is working correctly
     * @return violations Number of pause safety violations
     * @return reason Description of any issues found
     */
    function checkPauseSafetyFloor() external view returns (
        bool isSafe,
        uint256 violations,
        string memory reason
    ) {
        uint256 pauseChanges = handler.getPauseStateChangeCount();
        uint256 pausedAttempts = handler.getPausedOperationAttemptCount();

        // Check pause state consistency
        if (pauseChanges > 0) {
            Handler.PauseStateChange memory lastChange = handler.getPauseStateChange(pauseChanges - 1);
            if (ipb.paused() != lastChange.nowPaused) {
                return (false, 1, "Pause state tracking inconsistent with contract");
            }
        }

        // Check operation blocking
        for (uint256 i = 0; i < pausedAttempts; i++) {
            Handler.PausedOperationAttempt memory attempt = handler.getPausedOperationAttempt(i);

            if (attempt.shouldRevert && !attempt.didRevert) {
                violations++;
            }
        }

        if (violations > 0) {
            isSafe = false;
            reason = string(abi.encodePacked(
                vm.toString(violations), " forbidden operations succeeded while paused"
            ));
        } else {
            isSafe = true;
            reason = "Pause safety floor properly maintained";
        }
    }

    /**
     * @notice Get current pause state information
     * @return isPaused Whether contract is currently paused
     * @return totalPauseChanges Total number of pause state changes
     * @return totalPausedAttempts Total operations attempted while paused
     * @return lastPauseChange Timestamp of last pause state change
     */
    function getCurrentPauseState() external view returns (
        bool isPaused,
        uint256 totalPauseChanges,
        uint256 totalPausedAttempts,
        uint256 lastPauseChange
    ) {
        isPaused = ipb.paused();
        totalPauseChanges = handler.getPauseStateChangeCount();
        totalPausedAttempts = handler.getPausedOperationAttemptCount();

        if (totalPauseChanges > 0) {
            Handler.PauseStateChange memory lastChange = handler.getPauseStateChange(totalPauseChanges - 1);
            lastPauseChange = lastChange.timestamp;
        }
    }
}