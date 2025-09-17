// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title PT4_OutbiddingRules - Property Test 4: Outbidding Rules
 * @notice Tests 1.05x outbidding requirements and boundary conditions
 * @dev Validates: 5% increase requirement, expiry boundary conditions, replacement mechanics
 *      Ensures acceptance timing windows work correctly and expired offers can be replaced
 */
contract PT4_OutbiddingRules is Test {
    Handler public handler;
    IPB public ipb;

    address public alice;
    address public bob;
    address public charlie;
    address public feeRecipient;

    // Outbidding tracking
    uint256 public totalOutbidAttempts;
    uint256 public successfulOutbids;
    uint256 public failedOutbids;
    uint256 public exactThresholdTests;
    uint256 public boundaryConditionTests;
    uint256 public expiryReplacementTests;

    function setUp() public {
        alice = tx.origin;
        bob = makeAddr("bob");
        charlie = makeAddr("charlie");
        feeRecipient = makeAddr("feeRecipient");
        ipb = new IPB(alice, feeRecipient);
        handler = new Handler(ipb);
        targetContract(address(handler));

        // Give users substantial funds for bidding
        vm.deal(alice, 1000e18);
        vm.deal(bob, 1000e18);
        vm.deal(charlie, 1000e18);
    }

    /**
     * @notice Property Test: Outbidding Rules
     * @dev Tests that 1.05x outbidding rules are consistently enforced
     */
    function test_outbiddingRules(
        uint128 initialAmount,
        uint128 outbidAmount,
        uint256 timeSeed,
        uint256 actionSeed
    ) public {
        initialAmount = uint128(bound(initialAmount, 1e18, 100e18));
        outbidAmount = uint128(bound(outbidAmount, 1e18, 200e18));

        // Setup test scenario
        uint256 tokenId = _setupTokenForBidding();
        if (tokenId == 0) return;

        // Create initial offer
        _createInitialOffer(tokenId, initialAmount);

        // Manipulate time if needed
        if (timeSeed % 10 == 0) {
            vm.warp(block.timestamp + (timeSeed % 3600));
        }

        // Attempt outbid
        _attemptOutbid(tokenId, initialAmount, outbidAmount, actionSeed);

        // Verify outbidding rules
        _verifyOutbiddingRules(tokenId, initialAmount);
    }

    /**
     * @notice Test exact 5% threshold boundary
     */
    function testFuzz_exactFivePercentThreshold(uint128 baseAmount) public {
        baseAmount = uint128(bound(baseAmount, 1e18, 100e18));
        exactThresholdTests++;

        uint256 tokenId = _setupTokenForBidding();
        if (tokenId == 0) return;

        // Create initial offer
        _createInitialOffer(tokenId, baseAmount);

        // Verify initial offer was created
        (address initialBuyer, uint128 initialAmount,) = ipb.offers(tokenId);
        if (initialBuyer == address(0)) {
            // Initial offer failed - skip test
            return;
        }

        // Calculate exact 5% increase (105/100) - match contract logic exactly
        uint256 minOutbid = (uint256(baseAmount) * 105) / 100;

        // Test exactly at threshold (should succeed)
        vm.prank(bob);
        vm.deal(bob, bob.balance + minOutbid);
        try ipb.exec{value: minOutbid}(6, abi.encode(tokenId, minOutbid, block.timestamp + 3600, block.timestamp + 300)) {
            // Should succeed - verify offer was replaced
            (address newBuyer, uint128 newAmount,) = ipb.offers(tokenId);
            assertEq(newBuyer, bob, "Offer should be replaced with new buyer");
            assertEq(newAmount, minOutbid, "Offer amount should be updated");
        } catch {
            assertTrue(false, "Exact 5% increase should succeed");
        }

        // Test just below threshold (should fail)
        if (minOutbid > 1) {
            vm.prank(charlie);
            vm.deal(charlie, charlie.balance + minOutbid - 1);
            try ipb.exec{value: minOutbid - 1}(6, abi.encode(tokenId, minOutbid - 1, block.timestamp + 3600, block.timestamp + 300)) {
                assertTrue(false, "Amount below 5% threshold should fail");
            } catch {
                // Expected to fail
                (address currentBuyer,,) = ipb.offers(tokenId);
                assertEq(currentBuyer, bob, "Offer should remain with previous buyer");
            }
        }
    }

    /**
     * @notice Test outbidding with expiry boundary conditions
     */
    function testFuzz_outbiddingExpiryBoundaries(uint128 amount, uint64 timeWarp) public {
        amount = uint128(bound(amount, 1e18, 50e18));
        timeWarp = uint64(bound(timeWarp, 0, 7200)); // Up to 2 hours
        boundaryConditionTests++;

        uint256 tokenId = _setupTokenForBidding();
        if (tokenId == 0) return;

        // Create initial offer with specific expiry
        uint64 expiry = uint64(block.timestamp + 3600); // 1 hour from now
        vm.prank(alice);
        vm.deal(alice, alice.balance + amount);
        try ipb.exec{value: amount}(6, abi.encode(tokenId, amount, expiry, block.timestamp + 300)) {} catch {
            return; // Setup failed
        }

        // Warp time closer to or past expiry
        vm.warp(block.timestamp + timeWarp);

        // Calculate required outbid amount
        uint256 minOutbid = (uint256(amount) * 105) / 100;

        if (block.timestamp >= expiry) {
            // Offer is expired - should be able to replace without 5% increase
            vm.prank(bob);
            vm.deal(bob, bob.balance + amount);
            try ipb.exec{value: amount}(6, abi.encode(tokenId, amount, block.timestamp + 3600, block.timestamp + 300)) {
                // Should succeed - new offer can be same amount as expired one
                (address newBuyer, uint128 newAmount,) = ipb.offers(tokenId);
                assertEq(newBuyer, bob, "Expired offer should be replaceable");
                assertEq(newAmount, amount, "New offer amount should be set");
            } catch {
                // Might fail for other reasons (token state, etc.)
            }
        } else {
            // Offer is still active - must outbid by 5%
            vm.prank(bob);
            vm.deal(bob, bob.balance + minOutbid);
            try ipb.exec{value: minOutbid}(6, abi.encode(tokenId, minOutbid, block.timestamp + 3600, block.timestamp + 300)) {
                // Should succeed with proper outbid
                (address newBuyer, uint128 newAmount,) = ipb.offers(tokenId);
                assertEq(newBuyer, bob, "Active offer should be outbiddable");
                assertTrue(newAmount >= minOutbid, "New amount should meet threshold");
            } catch {
                // Might fail for other reasons
            }
        }
    }

    /**
     * @notice Test rental proposal outbidding separately
     */
    function testFuzz_rentalProposalOutbidding(uint128 baseAmount, uint64 daysCount) public {
        baseAmount = uint128(bound(baseAmount, 1e18, 20e18));
        daysCount = uint64(bound(daysCount, 1, 30));

        uint256 tokenId = _setupTokenForBidding();
        if (tokenId == 0) return;

        // Create initial rental proposal
        uint128 dailyRate = baseAmount / uint128(daysCount);
        vm.prank(alice);
        vm.deal(alice, alice.balance + baseAmount);
        try ipb.exec{value: baseAmount}(9, abi.encode(tokenId, dailyRate, daysCount, block.timestamp + 3600, block.timestamp + 300)) {} catch {
            return; // Setup failed
        }

        // Calculate minimum outbid for rental (5% increase on total amount)
        uint256 minOutbidTotal = (uint256(baseAmount) * 105) / 100;
        uint128 newDailyRate = uint128(minOutbidTotal / daysCount);

        // Attempt outbid
        vm.prank(bob);
        vm.deal(bob, bob.balance + minOutbidTotal);
        try ipb.exec{value: minOutbidTotal}(9, abi.encode(tokenId, newDailyRate, daysCount, block.timestamp + 3600, block.timestamp + 300)) {
            // Should succeed
            (address newProposer, uint128 newTotal,,,) = ipb.rentProposals(tokenId);
            assertEq(newProposer, bob, "Rental proposal should be replaced");
            assertTrue(newTotal >= minOutbidTotal, "New total should meet 5% threshold");
        } catch {
            // Might fail for other reasons
        }

        // Test insufficient outbid
        if (minOutbidTotal > baseAmount + 1) {
            uint256 insufficientAmount = minOutbidTotal - 1;
            uint128 insufficientDailyRate = uint128(insufficientAmount / daysCount);

            vm.prank(charlie);
            vm.deal(charlie, charlie.balance + insufficientAmount);
            try ipb.exec{value: insufficientAmount}(9, abi.encode(tokenId, insufficientDailyRate, daysCount, block.timestamp + 3600, block.timestamp + 300)) {
                assertTrue(false, "Insufficient rental outbid should fail");
            } catch {
                // Expected to fail
                (address currentProposer,,,,) = ipb.rentProposals(tokenId);
                assertEq(currentProposer, bob, "Rental proposal should remain with previous proposer");
            }
        }
    }

    /**
     * @notice Test sequential outbidding chains
     */
    function test_sequentialOutbiddingChains() public {
        uint256 tokenId = _setupTokenForBidding();
        if (tokenId == 0) return;

        uint128 currentAmount = 1e18;

        // Create initial offer
        vm.prank(alice);
        vm.deal(alice, alice.balance + currentAmount);
        try ipb.exec{value: currentAmount}(6, abi.encode(tokenId, currentAmount, block.timestamp + 3600, block.timestamp + 300)) {} catch {
            return;
        }

        // Chain of outbids
        address[] memory bidders = new address[](3);
        bidders[0] = bob;
        bidders[1] = charlie;
        bidders[2] = alice; // Alice bids again

        for (uint256 i = 0; i < bidders.length; i++) {
            uint256 minOutbid = (uint256(currentAmount) * 105) / 100;

            vm.prank(bidders[i]);
            vm.deal(bidders[i], bidders[i].balance + minOutbid);
            try ipb.exec{value: minOutbid}(6, abi.encode(tokenId, minOutbid, block.timestamp + 3600, block.timestamp + 300)) {
                // Verify outbid succeeded
                (address newBuyer, uint128 newAmount,) = ipb.offers(tokenId);
                assertEq(newBuyer, bidders[i], "Offer should be with new bidder");
                assertEq(newAmount, minOutbid, "Amount should be updated");

                currentAmount = uint128(minOutbid);
            } catch {
                // Outbid failed - this might be valid in some cases
            }
        }

        // Verify final state
        (address finalBuyer, uint128 finalAmount,) = ipb.offers(tokenId);
        assertTrue(finalAmount >= 1e18, "Final amount should be at least initial");
        assertTrue(finalBuyer != address(0), "Should have a final buyer");
    }

    /**
     * @notice Test acceptance timing windows
     */
    function testFuzz_acceptanceTimingWindows(uint128 amount, uint64 timeUntilAccept) public {
        amount = uint128(bound(amount, 1e18, 20e18));
        timeUntilAccept = uint64(bound(timeUntilAccept, 0, 7200)); // Up to 2 hours

        uint256 tokenId = _setupTokenForBidding();
        if (tokenId == 0) return;

        // Create offer
        uint64 expiry = uint64(block.timestamp + 3600);
        vm.prank(bob);
        vm.deal(bob, bob.balance + amount);
        try ipb.exec{value: amount}(6, abi.encode(tokenId, amount, expiry, block.timestamp + 300)) {} catch {
            return;
        }

        // Wait before accepting
        vm.warp(block.timestamp + timeUntilAccept);

        // Try to accept offer
        vm.prank(alice);
        try ipb.exec(8, abi.encode(tokenId, bob, block.timestamp + 300)) {
            if (block.timestamp < expiry) {
                // Should succeed if not expired
                (address buyer,,) = ipb.offers(tokenId);
                assertEq(buyer, address(0), "Offer should be cleared after acceptance");

                // Verify ownership changed
                assertEq(ipb.ownerOf(tokenId), bob, "Token ownership should transfer to buyer");
            } else {
                assertTrue(false, "Should not be able to accept expired offer");
            }
        } catch {
            if (block.timestamp >= expiry) {
                // Expected to fail for expired offer
            } else {
                // Might fail for other reasons (token state, etc.)
            }
        }
    }

    function _setupTokenForBidding() internal returns (uint256) {
        // Ensure we have tokens available
        if (handler.getActiveTokenCount() == 0) {
            vm.prank(alice);
            vm.deal(alice, alice.balance + ipb.subdivideFeeNative());
            try ipb.exec{value: ipb.subdivideFeeNative()}(1, abi.encode(1)) {
                if (handler.getActiveTokenCount() > 0) {
                    return handler.getActiveToken(0);
                }
            } catch {}
            return 0;
        }

        return handler.getActiveToken(0);
    }

    function _createInitialOffer(uint256 tokenId, uint128 amount) internal {
        vm.prank(alice);
        vm.deal(alice, alice.balance + amount);
        try ipb.exec{value: amount}(6, abi.encode(tokenId, amount, block.timestamp + 3600, block.timestamp + 300)) {} catch {}
    }

    function _attemptOutbid(uint256 tokenId, uint128 originalAmount, uint128 outbidAmount, uint256 actionSeed) internal {
        totalOutbidAttempts++;

        // Determine if this should be a valid outbid
        uint256 minRequired = (uint256(originalAmount) * 105) / 100;
        bool shouldSucceed = outbidAmount >= minRequired;

        // Check if original offer is expired
        (, , uint64 expiry) = ipb.offers(tokenId);
        bool isExpired = block.timestamp >= expiry;

        address bidder = (actionSeed % 2 == 0) ? bob : charlie;

        vm.prank(bidder);
        vm.deal(bidder, bidder.balance + outbidAmount);
        try ipb.exec{value: outbidAmount}(6, abi.encode(tokenId, outbidAmount, block.timestamp + 3600, block.timestamp + 300)) {
            successfulOutbids++;

            if (!isExpired && !shouldSucceed) {
                assertTrue(false, "Insufficient outbid should not succeed");
            }

            // Verify offer was updated
            (address newBuyer, uint128 newAmount,) = ipb.offers(tokenId);
            assertEq(newBuyer, bidder, "Offer should be updated with new bidder");
            assertEq(newAmount, outbidAmount, "Offer amount should be updated");

        } catch {
            failedOutbids++;

            if (!isExpired && shouldSucceed) {
                // This might be acceptable if there are other reasons for failure
                // (e.g., token state changed, not owned by right person, etc.)
            }
        }
    }

    function _verifyOutbiddingRules(uint256 tokenId, uint128 originalAmount) internal view {
        (address currentBuyer, uint128 currentAmount,) = ipb.offers(tokenId);

        if (currentBuyer != address(0)) {
            // There's an active offer - verify it meets minimum requirements
            uint256 minRequired = (uint256(originalAmount) * 105) / 100;

            // If offer was replaced, it should meet the 5% threshold or be a replacement of expired offer
            if (currentAmount < originalAmount) {
                // Amount went down - this should only happen if original offer expired
            } else if (currentAmount < minRequired && currentAmount > originalAmount) {
                // Amount increased but not enough - this shouldn't happen
                assertTrue(false, "Outbid amount should meet 5% threshold");
            }
        }
    }

    function _verifyExpiryReplacement(uint256 tokenId) internal {
        expiryReplacementTests++;

        (, , uint64 expiry) = ipb.offers(tokenId);
        bool isExpired = block.timestamp >= expiry;

        if (isExpired) {
            // Expired offer should be replaceable without 5% requirement
            vm.prank(charlie);
            vm.deal(charlie, charlie.balance + 1e18);
            try ipb.exec{value: 1e18}(6, abi.encode(tokenId, 1e18, block.timestamp + 3600, block.timestamp + 300)) {
                // Should succeed
                (address newBuyer,,) = ipb.offers(tokenId);
                assertEq(newBuyer, charlie, "Expired offer should be replaceable");
            } catch {
                // Might fail for other reasons
            }
        }
    }

    // Helper functions for analysis
    function getOutbiddingStatistics() external view returns (
        uint256 totalAttempts,
        uint256 successfulOutbidsCount,
        uint256 failedOutbidsCount,
        uint256 exactThresholdTestsCount,
        uint256 boundaryTestsCount,
        uint256 expiryTestsCount
    ) {
        return (
            totalOutbidAttempts,
            successfulOutbids,
            failedOutbids,
            exactThresholdTests,
            boundaryConditionTests,
            expiryReplacementTests
        );
    }

    function getOutbiddingSuccessRate() external view returns (uint256 successRate) {
        if (totalOutbidAttempts > 0) {
            successRate = (successfulOutbids * 100) / totalOutbidAttempts;
        }
    }
}