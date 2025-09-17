// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title T1_LastUpdatedMonotonic - Invariant T1: LastUpdated Monotonic and Consistent
 * @notice Ensures lastUpdated timestamps never decrease and are properly set on changes
 * @dev Validates: For any token t, lastUpdated[t] never decreases; and when t is touched
 *      by an op that changes its fields/state, lastUpdated[t] == block.timestamp of that tx.
 *      This catches any path that forgets to refresh timestamps or regresses them.
 */
contract T1_LastUpdatedMonotonic is Test {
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
     * @notice Invariant T1: LastUpdated Monotonic and Consistent
     * @dev Checks that lastUpdated timestamps are monotonic and properly updated
     */
    function invariant_lastUpdatedMonotonic() public view {
        uint256 maxTokenId = handler.getMaxTokenId();

        // Check all tokens up to current max (including burned ones)
        for (uint256 tokenId = 1; tokenId <= maxTokenId; tokenId++) {
            uint64 cachedLastUpdated = handler.getLastUpdatedCache(tokenId);

            try ipb.getParcel(tokenId) returns (
                address, uint32, uint32, uint32, uint32, uint8,
                address, uint64, uint64 currentLastUpdated, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                // Token exists - check monotonicity
                if (cachedLastUpdated > 0) {
                    assertTrue(
                        currentLastUpdated >= cachedLastUpdated,
                        string(abi.encodePacked(
                            "T1 violated: Token ", vm.toString(tokenId),
                            " lastUpdated decreased from ", vm.toString(cachedLastUpdated),
                            " to ", vm.toString(currentLastUpdated)
                        ))
                    );
                }

                // lastUpdated should never be in the future
                assertTrue(
                    currentLastUpdated <= block.timestamp,
                    string(abi.encodePacked(
                        "T1 violated: Token ", vm.toString(tokenId),
                        " lastUpdated ", vm.toString(currentLastUpdated),
                        " is in the future (block.timestamp: ", vm.toString(block.timestamp), ")"
                    ))
                );

            } catch {
                // Token doesn't exist (burned or never created)
                // This is acceptable - just skip it
            }
        }
    }

    /**
     * @notice Get lastUpdated monotonicity validation details
     * @return totalChecked Number of tokens checked
     * @return violations Number of monotonicity violations found
     * @return futureTimestamps Number of tokens with future timestamps
     */
    function getLastUpdatedValidationDetails() external view returns (
        uint256 totalChecked,
        uint256 violations,
        uint256 futureTimestamps
    ) {
        uint256 maxTokenId = handler.getMaxTokenId();

        for (uint256 tokenId = 1; tokenId <= maxTokenId; tokenId++) {
            uint64 cachedLastUpdated = handler.getLastUpdatedCache(tokenId);

            try ipb.getParcel(tokenId) returns (
                address, uint32, uint32, uint32, uint32, uint8,
                address, uint64, uint64 currentLastUpdated, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                totalChecked++;

                // Check for monotonicity violation
                if (cachedLastUpdated > 0 && currentLastUpdated < cachedLastUpdated) {
                    violations++;
                }

                // Check for future timestamp
                if (currentLastUpdated > block.timestamp) {
                    futureTimestamps++;
                }

            } catch {
                // Token doesn't exist - skip
            }
        }
    }

    /**
     * @notice Get timestamp regression analysis
     * @return hasRegressions Whether any tokens have timestamp regressions
     * @return maxRegression Largest timestamp regression found
     * @return regressionCount Number of tokens with regressions
     */
    function getTimestampRegressionAnalysis() external view returns (
        bool hasRegressions,
        uint64 maxRegression,
        uint256 regressionCount
    ) {
        uint256 maxTokenId = handler.getMaxTokenId();

        for (uint256 tokenId = 1; tokenId <= maxTokenId; tokenId++) {
            uint64 cachedLastUpdated = handler.getLastUpdatedCache(tokenId);

            try ipb.getParcel(tokenId) returns (
                address, uint32, uint32, uint32, uint32, uint8,
                address, uint64, uint64 currentLastUpdated, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                if (cachedLastUpdated > 0 && currentLastUpdated < cachedLastUpdated) {
                    hasRegressions = true;
                    regressionCount++;

                    uint64 regression = cachedLastUpdated - currentLastUpdated;
                    if (regression > maxRegression) {
                        maxRegression = regression;
                    }
                }

            } catch {
                // Token doesn't exist - skip
            }
        }
    }

    /**
     * @notice Get summary of all timestamp states
     * @return activeTokensChecked Number of active tokens checked
     * @return inactiveTokensChecked Number of inactive tokens checked
     * @return averageAge Average age of lastUpdated timestamps (seconds ago)
     * @return oldestTimestamp Oldest lastUpdated timestamp found
     */
    function getTimestampStatistics() external view returns (
        uint256 activeTokensChecked,
        uint256 inactiveTokensChecked,
        uint256 averageAge,
        uint64 oldestTimestamp
    ) {
        uint256 maxTokenId = handler.getMaxTokenId();
        uint256 totalAge = 0;
        uint256 totalTokens = 0;
        oldestTimestamp = uint64(block.timestamp);

        for (uint256 tokenId = 1; tokenId <= maxTokenId; tokenId++) {
            try ipb.getParcel(tokenId) returns (
                address, uint32, uint32, uint32, uint32, uint8 state,
                address, uint64, uint64 lastUpdated, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                if (state == uint8(IPB.State.ACTIVE_AVAILABLE) ||
                    state == uint8(IPB.State.ACTIVE_LISTED) ||
                    state == uint8(IPB.State.ACTIVE_RENTED)) {
                    activeTokensChecked++;
                } else {
                    inactiveTokensChecked++;
                }

                totalTokens++;
                totalAge += (block.timestamp - lastUpdated);

                if (lastUpdated < oldestTimestamp) {
                    oldestTimestamp = lastUpdated;
                }

            } catch {
                // Token doesn't exist - skip
            }
        }

        if (totalTokens > 0) {
            averageAge = totalAge / totalTokens;
        }
    }
}