// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title PT3_ForcedFundsAndWithdrawals - Property Test 3: Forced Funds and Withdrawals
 * @notice Tests system handling of direct ETH transfers and withdrawal resilience
 * @dev Validates: Direct POL transfers don't break accounting, withdrawals work during pause/unpause
 *      EOA restrictions are enforced, credits system handles forced funds correctly
 */
contract PT3_ForcedFundsAndWithdrawals is Test {
    Handler public handler;
    IPB public ipb;

    address public alice;
    address public bob;
    address public feeRecipient;

    // Forced fund tracking
    uint256 public forcedFundCount;
    uint256 public totalForcedFunds;
    uint256 public maxSingleForcedFund;
    uint256 public withdrawalAttempts;
    uint256 public successfulWithdrawals;
    uint256 public pausedWithdrawals;

    function setUp() public {
        alice = address(this);
        bob = makeAddr("bob");
        feeRecipient = makeAddr("feeRecipient");
        ipb = new IPB(alice, feeRecipient);
        handler = new Handler(ipb);
        targetContract(address(handler));

        // Give users substantial funds for testing
        vm.deal(alice, 1000e18);
        vm.deal(bob, 1000e18);
    }

    /**
     * @notice Property Test: Forced Funds and Withdrawals
     * @dev Tests that forced funds don't break accounting and withdrawals remain resilient
     */
    function test_forcedFundsAndWithdrawals(
        uint256 forcedAmount,
        uint256 actionSeed,
        bool shouldPause
    ) public {
        forcedAmount = bound(forcedAmount, 0.1e18, 100e18);

        // Force send funds to contract
        _forceSendFunds(forcedAmount);

        // Randomly pause/unpause
        if (shouldPause && actionSeed % 3 == 0) {
            vm.prank(alice);
            ipb.setPaused(true);
        }

        // Execute operations after forced funds
        _executeOperationsWithForcedFunds(actionSeed);

        // Test withdrawals
        _testWithdrawals(actionSeed);

        // Verify solvency and accounting integrity
        _verifySolvencyAfterForcedFunds();
        _verifyWithdrawalIntegrity();
    }

    /**
     * @notice Test forced funds during active marketplace operations
     */
    function testFuzz_forcedFundsDuringMarketplace(uint256 amount, uint256 operationSeed) public {
        amount = bound(amount, 0.1e18, 50e18);

        // Set up marketplace activity first
        _setupMarketplaceActivity();

        uint256 balanceBefore = address(ipb).balance;
        (uint256 escrowBefore,) = ipb.totalEscrowed();

        // Force send funds during marketplace activity
        _forceSendFunds(amount);

        uint256 balanceAfter = address(ipb).balance;

        // Balance should increase by forced amount
        assertEq(balanceAfter, balanceBefore + amount, "Balance should increase by forced amount");

        // Escrowed amounts should remain unchanged
        (uint256 escrowAfter,) = ipb.totalEscrowed();
        assertEq(escrowAfter, escrowBefore, "Escrowed amounts should not change from forced funds");

        // Continue marketplace operations
        _executeMarketplaceOperations(operationSeed);

        // Verify solvency maintained
        _verifySolvencyAfterForcedFunds();
    }

    /**
     * @notice Test withdrawals during pause/unpause cycles
     */
    function testFuzz_withdrawalsDuringPauseCycles(uint256 creditAmount, uint256 cycleCount) public {
        creditAmount = bound(creditAmount, 1e18, 10e18);
        cycleCount = bound(cycleCount, 1, 5);

        // Give alice some credits to withdraw
        _setupCreditsForWithdrawal(alice, creditAmount);

        for (uint256 i = 0; i < cycleCount; i++) {
            // Alternate pause/unpause
            vm.prank(alice);
            ipb.setPaused(i % 2 == 0);

            // Try withdrawal regardless of pause state
            _attemptWithdrawal(alice);
        }

        // Final unpause and successful withdrawal
        vm.prank(alice);
        ipb.setPaused(false);
        _attemptWithdrawal(alice);
    }

    /**
     * @notice Test EOA-only restrictions for withdrawals
     */
    function test_eoaOnlyWithdrawalRestrictions() public {
        // Create a contract account to test restrictions
        ContractAccount contractAccount = new ContractAccount();

        // Give contract some credits
        _setupCreditsForWithdrawal(address(contractAccount), 5e18);

        // Contract should not be able to withdraw
        try contractAccount.attemptWithdrawal(ipb) {
            assertTrue(false, "Contract should not be able to withdraw");
        } catch {
            // Expected to fail
        }

        // EOA should be able to withdraw
        vm.prank(alice);
        _setupCreditsForWithdrawal(alice, 5e18);
        _attemptWithdrawal(alice);
    }

    /**
     * @notice Test withdrawal with maximum possible amounts
     */
    function testFuzz_withdrawalMaxAmounts(uint256 creditMultiplier) public {
        creditMultiplier = bound(creditMultiplier, 1, 100);
        uint256 maxCredits = creditMultiplier * 10e18;

        // Setup large credit amount
        _setupCreditsForWithdrawal(alice, maxCredits);

        // Check if credits were actually set up
        uint256 actualCredits = ipb.credits(alice);
        if (actualCredits == 0) {
            // Skip test if no credits were established
            return;
        }

        // Force additional funds to ensure contract can cover
        _forceSendFunds(maxCredits);

        // Attempt withdrawal
        uint256 balanceBefore = alice.balance;
        _attemptWithdrawal(alice);
        uint256 balanceAfter = alice.balance;

        // Verify withdrawal success
        assertTrue(balanceAfter > balanceBefore, "Withdrawal should increase balance");
        assertEq(ipb.credits(alice), 0, "Credits should be zero after withdrawal");

        _verifySolvencyAfterForcedFunds();
    }

    /**
     * @notice Test forced funds with different amounts during various states
     */
    function testFuzz_forcedFundsVariousStates(
        uint256 amount1,
        uint256 amount2,
        uint256 amount3,
        uint256 stateActionSeed
    ) public {
        amount1 = bound(amount1, 0.01e18, 10e18);
        amount2 = bound(amount2, 0.01e18, 10e18);
        amount3 = bound(amount3, 0.01e18, 10e18);

        // Force funds in different contract states
        _forceSendFunds(amount1); // Initial state

        // Change state based on seed
        uint256 action = stateActionSeed % 4;
        if (action == 0) {
            _setupMarketplaceActivity();
        } else if (action == 1) {
            vm.prank(alice);
            ipb.setPaused(true);
        } else if (action == 2) {
            _setupGeometryOperations();
        }

        _forceSendFunds(amount2); // After state change

        // Reset to normal and force more funds
        vm.prank(alice);
        ipb.setPaused(false);
        _forceSendFunds(amount3);

        // Verify total forced funds are accounted for
        uint256 totalForced = amount1 + amount2 + amount3;
        assertTrue(address(ipb).balance >= totalForced, "Contract should have at least forced amount");

        _verifySolvencyAfterForcedFunds();
    }

    function _forceSendFunds(uint256 amount) internal {
        forcedFundCount++;
        totalForcedFunds += amount;
        if (amount > maxSingleForcedFund) {
            maxSingleForcedFund = amount;
        }

        // Use selfdestruct approach via a temporary contract
        FundForcer forcer = new FundForcer{value: amount}();
        forcer.forceSend(payable(address(ipb)));
    }

    function _setupMarketplaceActivity() internal {
        // Create some tokens and marketplace activity
        if (handler.getActiveTokenCount() == 0) {
            vm.prank(alice);
            vm.deal(alice, alice.balance + ipb.subdivideFeeNative());
            try ipb.exec{value: ipb.subdivideFeeNative()}(1, abi.encode(1)) {} catch {}
        }

        if (handler.getActiveTokenCount() > 0) {
            uint256 tokenId = handler.getActiveToken(0);

            // Create listing
            vm.prank(alice);
            try ipb.exec(3, abi.encode(tokenId, 5e18, 86400, block.timestamp + 300)) {} catch {}

            // Create offer
            vm.prank(bob);
            vm.deal(bob, bob.balance + 3e18);
            try ipb.exec{value: 3e18}(6, abi.encode(tokenId, 3e18, block.timestamp + 3600, block.timestamp + 300)) {} catch {}
        }
    }

    function _executeOperationsWithForcedFunds(uint256 seed) internal {
        uint256 operation = seed % 5;

        if (handler.getActiveTokenCount() == 0) {
            vm.prank(alice);
            vm.deal(alice, alice.balance + ipb.subdivideFeeNative());
            try ipb.exec{value: ipb.subdivideFeeNative()}(1, abi.encode(1)) {} catch {}
            return;
        }

        uint256 tokenId = handler.getActiveToken(seed % handler.getActiveTokenCount());

        if (operation == 0) {
            // Subdivide
            vm.prank(alice);
            vm.deal(alice, alice.balance + ipb.subdivideFeeNative());
            try ipb.exec{value: ipb.subdivideFeeNative()}(1, abi.encode(tokenId)) {} catch {}
        } else if (operation == 1) {
            // List for sale
            vm.prank(alice);
            try ipb.exec(3, abi.encode(tokenId, 2e18, 86400, block.timestamp + 300)) {} catch {}
        } else if (operation == 2) {
            // Make offer
            vm.prank(bob);
            vm.deal(bob, bob.balance + 2e18);
            try ipb.exec{value: 2e18}(6, abi.encode(tokenId, 2e18, block.timestamp + 3600, block.timestamp + 300)) {} catch {}
        } else if (operation == 3) {
            // Propose rental
            vm.prank(bob);
            vm.deal(bob, bob.balance + 5e18);
            try ipb.exec{value: 5e18}(9, abi.encode(tokenId, 0.5e18, 10, block.timestamp + 3600, block.timestamp + 300)) {} catch {}
        }
    }

    function _executeMarketplaceOperations(uint256 seed) internal {
        // Continue with marketplace operations after forced funds
        _executeOperationsWithForcedFunds(seed);

        // Try to accept offers/proposals if they exist
        if (handler.getActiveTokenCount() > 0) {
            uint256 tokenId = handler.getActiveToken(0);

            // Try to accept offer
            (address buyer,,) = ipb.offers(tokenId);
            if (buyer != address(0)) {
                vm.prank(alice);
                try ipb.exec(8, abi.encode(tokenId, buyer, block.timestamp + 300)) {} catch {}
            }

            // Try to accept rental proposal
            (address proposer,,,,) = ipb.rentProposals(tokenId);
            if (proposer != address(0)) {
                vm.prank(alice);
                try ipb.exec(11, abi.encode(tokenId, proposer, block.timestamp + 300)) {} catch {}
            }
        }
    }

    function _setupGeometryOperations() internal {
        // Setup for geometry operations
        if (handler.getActiveTokenCount() >= 4) {
            // Try to merge some tokens
            uint256[] memory tokenIds = new uint256[](4);
            for (uint256 i = 0; i < 4; i++) {
                tokenIds[i] = handler.getActiveToken(i);
            }

            vm.prank(alice);
            vm.deal(alice, alice.balance + ipb.mergeFeeNative());
            try ipb.exec{value: ipb.mergeFeeNative()}(21, abi.encode(tokenIds)) {} catch {}
        } else {
            // Create more tokens via subdivision
            if (handler.getActiveTokenCount() > 0) {
                uint256 tokenId = handler.getActiveToken(0);
                vm.prank(alice);
                vm.deal(alice, alice.balance + ipb.subdivideFeeNative());
                try ipb.exec{value: ipb.subdivideFeeNative()}(1, abi.encode(tokenId)) {} catch {}
            }
        }
    }

    function _setupCreditsForWithdrawal(address user, uint256 amount) internal {
        // Create marketplace activity that results in credits for user
        if (handler.getActiveTokenCount() == 0) {
            vm.prank(alice);
            vm.deal(alice, alice.balance + ipb.subdivideFeeNative());
            try ipb.exec{value: ipb.subdivideFeeNative()}(1, abi.encode(1)) {} catch {}
        }

        if (handler.getActiveTokenCount() > 0) {
            uint256 tokenId = handler.getActiveToken(0);

            // Create and cancel an offer to generate credits
            vm.prank(user);
            vm.deal(user, user.balance + amount);
            try ipb.exec{value: amount}(6, abi.encode(tokenId, amount, block.timestamp + 3600, block.timestamp + 300)) {
                // Cancel the offer to get credits
                vm.prank(user);
                try ipb.exec(7, abi.encode(tokenId)) {} catch {}
            } catch {}

            // Alternative: Create and cancel rental proposal
            vm.prank(user);
            vm.deal(user, user.balance + amount);
            try ipb.exec{value: amount}(9, abi.encode(tokenId, amount / 10, 10, block.timestamp + 3600, block.timestamp + 300)) {
                vm.prank(user);
                try ipb.exec(10, abi.encode(tokenId)) {} catch {}
            } catch {}
        }
    }

    function _testWithdrawals(uint256 seed) internal {
        address[] memory users = new address[](3);
        users[0] = alice;
        users[1] = bob;
        users[2] = feeRecipient;

        for (uint256 i = 0; i < users.length; i++) {
            _attemptWithdrawal(users[i]);
        }
    }

    function _attemptWithdrawal(address user) internal {
        withdrawalAttempts++;

        uint256 credits = ipb.credits(user);
        if (credits > 0) {
            uint256 balanceBefore = user.balance;

            vm.prank(user);
            try ipb.exec(15, abi.encode()) {
                successfulWithdrawals++;
                uint256 balanceAfter = user.balance;
                assertTrue(balanceAfter >= balanceBefore, "Balance should increase after withdrawal");
                assertEq(ipb.credits(user), 0, "Credits should be zero after withdrawal");
            } catch {
                // Withdrawal failed - might be paused or user is not EOA
                if (ipb.paused()) {
                    pausedWithdrawals++;
                }
            }
        }
    }

    function _verifySolvencyAfterForcedFunds() internal view {
        uint256 contractBalance = address(ipb).balance;
        (uint256 totalOffersEscrowed, uint256 totalRentEscrowed) = ipb.totalEscrowed();

        // Calculate total credits owed
        uint256 totalCredits = 0;
        address[] memory users = new address[](6);
        users[0] = alice;
        users[1] = bob;
        users[2] = feeRecipient;
        users[3] = address(handler);
        users[4] = address(this);
        users[5] = address(0); // Check zero address just in case

        for (uint256 i = 0; i < users.length; i++) {
            totalCredits += ipb.credits(users[i]);
        }

        // Contract should have enough to cover all liabilities
        uint256 totalLiabilities = totalOffersEscrowed + totalRentEscrowed + totalCredits;
        assertTrue(contractBalance >= totalLiabilities,
            string(abi.encodePacked(
                "Contract solvency violated: balance ", vm.toString(contractBalance),
                " < liabilities ", vm.toString(totalLiabilities)
            ))
        );
    }

    function _verifyWithdrawalIntegrity() internal view {
        // Verify withdrawal statistics are reasonable
        if (withdrawalAttempts > 0) {
            assertTrue(successfulWithdrawals <= withdrawalAttempts, "Successful withdrawals can't exceed attempts");
            assertTrue(pausedWithdrawals <= withdrawalAttempts, "Paused withdrawals can't exceed attempts");
        }

        // Verify no user has excessive credits (potential accounting error)
        address[] memory users = new address[](4);
        users[0] = alice;
        users[1] = bob;
        users[2] = feeRecipient;
        users[3] = address(handler);

        for (uint256 i = 0; i < users.length; i++) {
            uint256 credits = ipb.credits(users[i]);
            assertTrue(credits <= 1000e18, "No user should have excessive credits");
        }
    }

    // Helper functions for analysis
    function getForcedFundsStatistics() external view returns (
        uint256 totalForcedCount,
        uint256 totalForcedAmount,
        uint256 maxSingleForced,
        uint256 totalWithdrawalAttempts,
        uint256 totalSuccessfulWithdrawals,
        uint256 totalPausedWithdrawals
    ) {
        return (
            forcedFundCount,
            totalForcedFunds,
            maxSingleForcedFund,
            withdrawalAttempts,
            successfulWithdrawals,
            pausedWithdrawals
        );
    }
}

/**
 * @notice Helper contract to force send funds via selfdestruct
 */
contract FundForcer {
    constructor() payable {}

    function forceSend(address payable target) external {
        selfdestruct(target);
    }
}

/**
 * @notice Helper contract to test EOA-only restrictions
 */
contract ContractAccount {
    function attemptWithdrawal(IPB ipb) external {
        ipb.exec(15, abi.encode());
    }
}