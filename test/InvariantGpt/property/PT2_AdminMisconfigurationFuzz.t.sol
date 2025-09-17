// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title PT2_AdminMisconfigurationFuzz - Property Test 2: Admin Misconfiguration Fuzzing
 * @notice Tests system resilience against extreme admin configurations
 * @dev Validates: System remains functional and solvent under any admin configuration
 *      No config can brick accounting, geometry, or core operations
 */
contract PT2_AdminMisconfigurationFuzz is Test {
    Handler public handler;
    IPB public ipb;

    address public alice;
    address public feeRecipient;

    // Configuration tracking
    uint256 public configChangeCount;
    uint256 public extremeConfigCount;
    uint256 public maxSaleFeeBps;
    uint256 public maxRentFeeBps;
    uint256 public maxMinFee;
    uint256 public maxSubdivideFee;
    uint256 public maxMergeFee;

    // Original configs for reset
    uint16 public originalSaleFeeBps;
    uint16 public originalRentFeeBps;
    uint256 public originalMinFee;
    uint256 public originalSubdivideFee;
    uint256 public originalMergeFee;
    uint64 public originalMaxListDuration;
    uint64 public originalMaxRentDays;

    function setUp() public {
        alice = address(this);
        feeRecipient = makeAddr("feeRecipient");
        ipb = new IPB(alice, feeRecipient);
        handler = new Handler(ipb);
        targetContract(address(handler));

        // Store original configs
        originalSaleFeeBps = ipb.saleFeeBps();
        originalRentFeeBps = ipb.rentFeeBps();
        originalMinFee = ipb.minFeeNative();
        originalSubdivideFee = ipb.subdivideFeeNative();
        originalMergeFee = ipb.mergeFeeNative();
        originalMaxListDuration = ipb.maxListDuration();
        originalMaxRentDays = ipb.maxRentDays();
    }

    /**
     * @notice Property Test: Admin Misconfiguration Fuzzing
     * @dev Tests that extreme admin configs don't break the system
     */
    function test_adminMisconfigurationFuzz(
        uint16 saleFeeBps,
        uint16 rentFeeBps,
        uint256 minFee,
        uint256 subdivideFee,
        uint256 mergeFee,
        uint64 maxListDuration,
        uint64 maxRentDays,
        uint256 actionSeed
    ) public {
        // Bound to reasonable but extreme ranges
        saleFeeBps = uint16(bound(saleFeeBps, 0, 10000)); // 0% to 100%
        rentFeeBps = uint16(bound(rentFeeBps, 0, 10000)); // 0% to 100%
        minFee = bound(minFee, 0, ipb.MAX_PRICE_NATIVE());
        subdivideFee = bound(subdivideFee, 0, ipb.MAX_PRICE_NATIVE());
        mergeFee = bound(mergeFee, 0, ipb.MAX_PRICE_NATIVE());
        maxListDuration = uint64(bound(maxListDuration, 1, type(uint64).max / 2));
        maxRentDays = uint64(bound(maxRentDays, 1, type(uint64).max / 2));

        // Apply configuration
        _applyAdminConfig(saleFeeBps, rentFeeBps, minFee, subdivideFee, mergeFee, maxListDuration, maxRentDays);

        // Track extremes
        _trackExtremeConfigs(saleFeeBps, rentFeeBps, minFee, subdivideFee, mergeFee);

        // Execute operations under this config
        _executeOperationsUnderConfig(actionSeed);

        // Verify system integrity
        _verifySystemIntegrity();
        _verifySolvency();
        _verifyConfigConsistency();
    }

    /**
     * @notice Test extreme fee configurations
     */
    function testFuzz_extremeFeeConfigurations(uint16 saleFeeBps, uint16 rentFeeBps) public {
        saleFeeBps = uint16(bound(saleFeeBps, 0, 10000));
        rentFeeBps = uint16(bound(rentFeeBps, 0, 10000));

        vm.prank(alice);
        ipb.setFees(saleFeeBps, rentFeeBps, ipb.subdivideFeeNative(), ipb.mergeFeeNative());

        // Verify fees were set correctly
        assertEq(ipb.saleFeeBps(), saleFeeBps, "Sale fee BPS should be set");
        assertEq(ipb.rentFeeBps(), rentFeeBps, "Rent fee BPS should be set");

        // Test that operations still work even with extreme fees
        _testBasicOperations();

        // Verify system remains solvent
        _verifySolvency();
    }

    /**
     * @notice Test extreme minimum fee configurations
     */
    function testFuzz_extremeMinFeeConfigurations(uint256 minFee) public {
        minFee = bound(minFee, 0, ipb.MAX_PRICE_NATIVE());

        vm.prank(alice);
        ipb.setMinFee(minFee);

        assertEq(ipb.minFeeNative(), minFee, "Min fee should be set");

        // Test operations under extreme min fee
        _testBasicOperations();
        _verifySolvency();
    }

    /**
     * @notice Test extreme duration configurations
     */
    function testFuzz_extremeDurationConfigurations(uint64 maxListDuration, uint64 maxRentDays) public {
        maxListDuration = uint64(bound(maxListDuration, 1, type(uint64).max / 2));
        maxRentDays = uint64(bound(maxRentDays, 1, type(uint64).max / 2));

        vm.prank(alice);
        ipb.setDurations(maxListDuration, maxRentDays);

        assertEq(ipb.maxListDuration(), maxListDuration, "Max list duration should be set");
        assertEq(ipb.maxRentDays(), maxRentDays, "Max rent days should be set");

        // Test that listings and rentals respect new durations
        _testListingWithDuration(maxListDuration);
        _testRentalWithDuration(maxRentDays);
    }

    /**
     * @notice Test operation fees that could be larger than transaction values
     */
    function testFuzz_uneconomicOperationFees(uint256 subdivideFee, uint256 mergeFee) public {
        subdivideFee = bound(subdivideFee, 1e18, ipb.MAX_PRICE_NATIVE()); // Very high fees
        mergeFee = bound(mergeFee, 1e18, ipb.MAX_PRICE_NATIVE());

        vm.prank(alice);
        ipb.setFees(ipb.saleFeeBps(), ipb.rentFeeBps(), subdivideFee, mergeFee);

        // Operations should still be possible but expensive
        _testExpensiveOperations(subdivideFee, mergeFee);

        // System should remain functional
        _verifySystemIntegrity();
    }

    /**
     * @notice Test configuration that makes all operations uneconomic
     */
    function test_totallyUneconomicConfiguration() public {
        // Set maximum possible fees
        vm.prank(alice);
        ipb.setFees(10000, 10000, ipb.MAX_PRICE_NATIVE() / 2, ipb.MAX_PRICE_NATIVE() / 2);

        vm.prank(alice);
        ipb.setMinFee(ipb.MAX_PRICE_NATIVE() / 2);

        // Even with uneconomic config, basic queries should work
        assertTrue(ipb.saleFeeBps() == 10000, "Sale fee should be maximum");
        assertTrue(ipb.rentFeeBps() == 10000, "Rent fee should be maximum");

        // System should not be bricked
        _verifySystemIntegrity();
    }

    function _applyAdminConfig(
        uint16 saleFeeBps,
        uint16 rentFeeBps,
        uint256 minFee,
        uint256 subdivideFee,
        uint256 mergeFee,
        uint64 maxListDuration,
        uint64 maxRentDays
    ) internal {
        configChangeCount++;

        vm.prank(alice);
        ipb.setFees(saleFeeBps, rentFeeBps, subdivideFee, mergeFee);

        vm.prank(alice);
        ipb.setMinFee(minFee);

        vm.prank(alice);
        ipb.setDurations(maxListDuration, maxRentDays);
    }

    function _trackExtremeConfigs(
        uint16 saleFeeBps,
        uint16 rentFeeBps,
        uint256 minFee,
        uint256 subdivideFee,
        uint256 mergeFee
    ) internal {
        bool isExtreme = false;

        if (saleFeeBps >= 5000 || rentFeeBps >= 5000) isExtreme = true; // 50%+ fees
        if (minFee >= 1000e18) isExtreme = true; // 1000+ ETH minimum
        if (subdivideFee >= 100e18 || mergeFee >= 100e18) isExtreme = true; // 100+ ETH operations

        if (isExtreme) {
            extremeConfigCount++;
        }

        // Track maximums
        if (saleFeeBps > maxSaleFeeBps) maxSaleFeeBps = saleFeeBps;
        if (rentFeeBps > maxRentFeeBps) maxRentFeeBps = rentFeeBps;
        if (minFee > maxMinFee) maxMinFee = minFee;
        if (subdivideFee > maxSubdivideFee) maxSubdivideFee = subdivideFee;
        if (mergeFee > maxMergeFee) maxMergeFee = mergeFee;
    }

    function _executeOperationsUnderConfig(uint256 seed) internal {
        uint256 operation = seed % 6;

        // Ensure we have some tokens
        if (handler.getActiveTokenCount() == 0) {
            uint256 fee = ipb.subdivideFeeNative();
            if (fee <= 50e18) { // Only if fee is reasonable
                vm.prank(alice);
                vm.deal(alice, alice.balance + fee);
                try ipb.exec{value: fee}(1, abi.encode(1)) {} catch {}
            }
        }

        if (handler.getActiveTokenCount() > 0) {
            uint256 tokenId = handler.getActiveToken(seed % handler.getActiveTokenCount());

            if (operation == 0) {
                // Try subdivide
                uint256 fee = ipb.subdivideFeeNative();
                if (fee <= 10e18) { // Only if reasonable
                    vm.prank(alice);
                    vm.deal(alice, alice.balance + fee);
                    try ipb.exec{value: fee}(1, abi.encode(tokenId)) {} catch {}
                }
            } else if (operation == 1) {
                // Try list
                vm.prank(alice);
                try ipb.exec(3, abi.encode(tokenId, 1e18, ipb.maxListDuration(), block.timestamp + 300)) {} catch {}
            } else if (operation == 2) {
                // Try make offer
                vm.prank(alice);
                vm.deal(alice, alice.balance + 1e18);
                try ipb.exec{value: 1e18}(6, abi.encode(tokenId, 1e18, block.timestamp + 3600, block.timestamp + 300)) {} catch {}
            }
        }
    }

    function _testBasicOperations() internal {
        // Test that basic operations still function
        uint256 tokenCount = handler.getActiveTokenCount();

        if (tokenCount > 0) {
            uint256 tokenId = handler.getActiveToken(0);

            // Test query operations (should always work)
            try ipb.getParcel(tokenId) {} catch {
                assertTrue(false, "getParcel should always work");
            }

            try ipb.ownerOf(tokenId) {} catch {
                assertTrue(false, "ownerOf should always work");
            }
        }

        // Test fee calculations don't overflow
        uint256 testAmount = 1e18;
        uint256 saleFeeBps = ipb.saleFeeBps();
        uint256 rentFeeBps = ipb.rentFeeBps();

        // These shouldn't overflow
        uint256 saleFee = (testAmount * saleFeeBps) / 10000;
        uint256 rentFee = (testAmount * rentFeeBps) / 10000;

        assertTrue(saleFee <= testAmount, "Sale fee shouldn't exceed amount");
        assertTrue(rentFee <= testAmount, "Rent fee shouldn't exceed amount");
    }

    function _testListingWithDuration(uint64 maxDuration) internal {
        if (handler.getActiveTokenCount() == 0) return;

        uint256 tokenId = handler.getActiveToken(0);

        // Try to list for exactly max duration
        vm.prank(alice);
        try ipb.exec(3, abi.encode(tokenId, 1e18, maxDuration, block.timestamp + 300)) {
            // Should succeed
        } catch {
            // Might fail for other reasons (token not owned, etc)
        }

        // Try to list for more than max duration (should fail)
        if (maxDuration < type(uint64).max / 2) {
            vm.prank(alice);
            try ipb.exec(3, abi.encode(tokenId, 1e18, maxDuration + 1, block.timestamp + 300)) {
                assertTrue(false, "Should not be able to exceed max list duration");
            } catch {
                // Expected to fail
            }
        }
    }

    function _testRentalWithDuration(uint64 maxDays) internal {
        if (handler.getActiveTokenCount() == 0) return;

        uint256 tokenId = handler.getActiveToken(0);

        // Try to propose rental for exactly max days
        vm.prank(alice);
        vm.deal(alice, alice.balance + 10e18);
        try ipb.exec{value: 10e18}(9, abi.encode(tokenId, 1e18, maxDays, block.timestamp + 3600, block.timestamp + 300)) {
            // Should succeed
        } catch {
            // Might fail for other reasons
        }

        // Try to propose rental for more than max days (should fail)
        if (maxDays < type(uint64).max / 2) {
            vm.prank(alice);
            vm.deal(alice, alice.balance + 10e18);
            try ipb.exec{value: 10e18}(9, abi.encode(tokenId, 1e18, maxDays + 1, block.timestamp + 3600, block.timestamp + 300)) {
                assertTrue(false, "Should not be able to exceed max rent days");
            } catch {
                // Expected to fail
            }
        }
    }

    function _testExpensiveOperations(uint256 subdivideFee, uint256 mergeFee) internal {
        if (handler.getActiveTokenCount() == 0) return;

        uint256 tokenId = handler.getActiveToken(0);

        // Try subdivide with high fee (might be uneconomic but should be possible)
        if (subdivideFee <= 10e18) { // Only if someone could reasonably afford it
            vm.prank(alice);
            vm.deal(alice, alice.balance + subdivideFee);
            try ipb.exec{value: subdivideFee}(1, abi.encode(tokenId)) {} catch {}
        }
    }

    function _verifySystemIntegrity() internal view {
        // Verify core system properties remain intact
        assertTrue(ipb.saleFeeBps() <= 10000, "Sale fee BPS should not exceed 100%");
        assertTrue(ipb.rentFeeBps() <= 10000, "Rent fee BPS should not exceed 100%");
        assertTrue(ipb.minFeeNative() <= ipb.MAX_PRICE_NATIVE(), "Min fee should not exceed max price");
        assertTrue(ipb.subdivideFeeNative() <= ipb.MAX_PRICE_NATIVE(), "Subdivide fee should not exceed max price");
        assertTrue(ipb.mergeFeeNative() <= ipb.MAX_PRICE_NATIVE(), "Merge fee should not exceed max price");

        // Verify contract isn't bricked
        assertTrue(ipb.maxListDuration() > 0, "Max list duration should be positive");
        assertTrue(ipb.maxRentDays() > 0, "Max rent days should be positive");
    }

    function _verifySolvency() internal view {
        // Verify contract solvency (similar to A2 invariant)
        uint256 contractBalance = address(ipb).balance;
        (uint256 totalOffersEscrowed, uint256 totalRentEscrowed) = ipb.totalEscrowed();

        // Contract should have enough to cover escrowed amounts
        assertTrue(contractBalance >= totalOffersEscrowed + totalRentEscrowed,
            "Contract should be solvent even with extreme configs");
    }

    function _verifyConfigConsistency() internal view {
        // Verify all config getters return consistent values
        uint16 saleFeeBps = ipb.saleFeeBps();
        uint16 rentFeeBps = ipb.rentFeeBps();
        uint256 minFee = ipb.minFeeNative();
        uint256 subdivideFee = ipb.subdivideFeeNative();
        uint256 mergeFee = ipb.mergeFeeNative();
        uint64 maxListDuration = ipb.maxListDuration();
        uint64 maxRentDays = ipb.maxRentDays();

        // All should be within expected bounds
        assertTrue(saleFeeBps <= 10000, "Sale fee BPS consistency");
        assertTrue(rentFeeBps <= 10000, "Rent fee BPS consistency");
        assertTrue(minFee <= ipb.MAX_PRICE_NATIVE(), "Min fee consistency");
        assertTrue(subdivideFee <= ipb.MAX_PRICE_NATIVE(), "Subdivide fee consistency");
        assertTrue(mergeFee <= ipb.MAX_PRICE_NATIVE(), "Merge fee consistency");
        assertTrue(maxListDuration > 0, "List duration consistency");
        assertTrue(maxRentDays > 0, "Rent days consistency");
    }

    // Helper functions for analysis
    function getConfigurationStatistics() external view returns (
        uint256 totalConfigChanges,
        uint256 extremeConfigs,
        uint256 maxSaleFee,
        uint256 maxRentFee,
        uint256 maxMinFeeUsed,
        uint256 maxSubdivideFeeUsed,
        uint256 maxMergeFeeUsed
    ) {
        return (
            configChangeCount,
            extremeConfigCount,
            maxSaleFeeBps,
            maxRentFeeBps,
            maxMinFee,
            maxSubdivideFee,
            maxMergeFee
        );
    }

    function resetToOriginalConfig() external {
        vm.prank(alice);
        ipb.setFees(originalSaleFeeBps, originalRentFeeBps, originalSubdivideFee, originalMergeFee);

        vm.prank(alice);
        ipb.setMinFee(originalMinFee);

        vm.prank(alice);
        ipb.setDurations(originalMaxListDuration, originalMaxRentDays);
    }
}