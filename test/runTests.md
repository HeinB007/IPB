# IPB Invariant Tests - Test Runner Guide

This document provides commands to run all the invariant tests for the IPB (Infinite Parcel Blockchain) smart contract system.

## 📋 Test Categories Overview

The invariant tests are organized into 6 categories:
- **Escrow** - Tests for offer and rental bid management
- **Geometry** - Tests for parcel coordinate and area properties  
- **Ownership** - Tests for token ownership and permission rules
- **State** - Tests for parcel state transitions and persistence
- **System** - Tests for overall system integrity
- **Transactional** - Tests for fee conservation and token supply

## 🚀 Run All Tests

### Run All Invariant Tests
```bash
forge test --match-path "test/invariants/**/*.t.sol" -vv
```

### Run All Tests (Quick - No Verbose Output)
```bash
forge test --match-path "test/invariants/**/*.t.sol"
```

### Run All Tests (With Gas Report)
```bash
forge test --match-path "test/invariants/**/*.t.sol" --gas-report
```

## 📂 Category-Based Test Commands

### Escrow Tests
Tests for inactive parcel bid management and token existence validation.

```bash
# Run all escrow tests
forge test --match-path "test/invariants/escrow/*.t.sol" -vv

# Individual tests
forge test --match-contract "EscrowReleaseInvariant" -vv     # Invariant #2
forge test --match-contract "BidTokenExistenceInvariant" -vv # Invariant #13
```

### Geometry Tests  
Tests for parcel area conservation, overlap detection, and algebraic properties.

```bash
# Run all geometry tests
forge test --match-path "test/invariants/geometry/*.t.sol" -vv

# Individual tests
forge test --match-contract "AreaConservationInvariant" -vv    # Invariant #4
forge test --match-contract "NonOverlappingInvariant" -vv      # Invariant #5 (⚠️ Long running)
forge test --match-contract "ParcelAlgebraicInvariant" -vv     # Invariant #6
```

### Ownership Tests
Tests for token ownership rules, permissions, and tracking.

```bash
# Run all ownership tests
forge test --match-path "test/invariants/ownership/*.t.sol" -vv

# Individual tests
forge test --match-contract "OwnershipBalanceInvariant" -vv    # Invariant #11
forge test --match-contract "OwnerActionInvariant" -vv         # Invariant #14
forge test --match-contract "SelfActionInvariant" -vv          # Invariant #15
forge test --match-contract "TenantRightsInvariant" -vv        # Invariant #16
```

### State Tests
Tests for parcel state transitions, properties, and persistence.

```bash
# Run all state tests
forge test --match-path "test/invariants/state/*.t.sol" -vv

# Individual tests
forge test --match-contract "LifecycleInvariant" -vv           # Invariant #7
forge test --match-contract "StateTransitionInvariant" -vv     # Invariant #8
forge test --match-contract "StatePropertyInvariant" -vv       # Invariant #9
forge test --match-contract "BurnStateInvariant" -vv           # Invariant #10
```

### System Tests
Tests for overall system integrity and zero address validation.

```bash
# Run all system tests
forge test --match-path "test/invariants/system/*.t.sol" -vv

# Individual tests
forge test --match-contract "ZeroAddressInvariant" -vv         # Invariant #17
```

### Transactional Tests
Tests for fee conservation and token supply monotonicity.

```bash
# Run all transactional tests
forge test --match-path "test/invariants/transactional/*.t.sol" -vv

# Individual tests
forge test --match-contract "FeeConservationInvariant" -vv     # Invariant #3 ✅
forge test --match-contract "TokenSupplyInvariant" -vv         # Invariant #12 ✅
```

## 🔍 Individual Test Commands

### Escrow Tests
```bash
forge test --match-contract "EscrowReleaseInvariant" -vv
forge test --match-contract "BidTokenExistenceInvariant" -vv
```

### Geometry Tests
```bash
forge test --match-contract "AreaConservationInvariant" -vv
forge test --match-contract "NonOverlappingInvariant" -vv      # ⚠️ May take 2+ minutes
forge test --match-contract "ParcelAlgebraicInvariant" -vv
```

### Ownership Tests
```bash
forge test --match-contract "OwnershipBalanceInvariant" -vv
forge test --match-contract "OwnerActionInvariant" -vv
forge test --match-contract "SelfActionInvariant" -vv
forge test --match-contract "TenantRightsInvariant" -vv
```

### State Tests
```bash
forge test --match-contract "LifecycleInvariant" -vv
forge test --match-contract "StateTransitionInvariant" -vv
forge test --match-contract "StatePropertyInvariant" -vv
forge test --match-contract "BurnStateInvariant" -vv
```

### System Tests
```bash
forge test --match-contract "ZeroAddressInvariant" -vv
```

### Transactional Tests
```bash
forge test --match-contract "FeeConservationInvariant" -vv
forge test --match-contract "TokenSupplyInvariant" -vv
```

## 🛠️ Advanced Test Commands

### Run Specific Test Functions
```bash
# Run only invariant functions (excludes manual unit tests)
forge test --match-test "invariant_*" -vv

# Run specific invariant
forge test --match-test "invariant_transactionalFeeConservation" -vv
```

### Debugging Options
```bash
# Extra verbose output
forge test --match-contract "TestContractName" -vvv

# Show trace for failed tests
forge test --match-contract "TestContractName" -vvv --show-trace

# Run with specific number of iterations
forge test --match-contract "TestContractName" --fuzz-runs 1000 -vv
```

### Performance Testing
```bash
# Run with gas reporting
forge test --match-path "test/invariants/**/*.t.sol" --gas-report

# Quick smoke test (fewer iterations)
forge test --match-path "test/invariants/**/*.t.sol" --fuzz-runs 50
```

## ⏱️ Expected Runtime

| Test Category | Approx. Time | Notes |
|---------------|-------------|--------|
| Escrow | 10-30s | Fast, simple validation |
| Geometry | 2-10min | NonOverlapping is computationally heavy |
| Ownership | 30s-2min | Balance calculations can be intensive |
| State | 1-3min | Multiple state validation checks |
| System | 10-30s | Simple system checks |
| Transactional | 30s-1min | Fee and supply calculations |
| **All Tests** | **5-15min** | Depends on system performance |

## 🔧 Troubleshooting

### Common Issues

1. **Test Timeout**: Some geometry tests (especially NonOverlapping) may timeout
   ```bash
   # Reduce fuzz runs for faster execution
   forge test --match-contract "NonOverlappingInvariant" --fuzz-runs 10
   ```

2. **Hidden macOS Files**: Clean before running if you see UTF-8 errors
   ```bash
   find /Volumes/Ventoy/T2/GrokCodeFastTests -name "._*" -delete && forge test
   ```

3. **Memory Issues**: For large test runs, increase iterations gradually
   ```bash
   forge test --match-path "test/invariants/**/*.t.sol" --fuzz-runs 100
   ```

### Test Status Legend
- ✅ **Verified Working** - Test has been confirmed to pass
- ⚠️ **Long Running** - May take several minutes to complete
- 🔧 **In Development** - May need additional refinement

## 📊 Test Coverage

The invariant tests cover:
- **17 Total Invariants** (excluding golden rule #1)
- **16 Test Contracts** implemented
- **6 Categories** of testing
- **Handler-based Fuzzing** with comprehensive state tracking
- **Manual Unit Tests** for specific scenarios

For more details on individual invariants, see the test files in `/test/invariants/`.