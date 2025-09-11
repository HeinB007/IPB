# Best Practices for Maximizing Foundry Invariant Testing Efficacy

## Executive Summary
This document outlines comprehensive strategies to maximize the effectiveness of invariant testing in Foundry, based on analysis of your existing test suite and current best practices.

## 1. Configuration Optimization

### Current Configuration Analysis
Your `foundry.toml` currently defines three profiles:
- **default**: `invariant_runs = 256`, `invariant_depth = 128`
- **invariant**: Same as default
- **deep**: `invariant_runs = 1024`, `invariant_depth = 256`

### Recommended Configuration Tiers

```toml
# Quick feedback during development
[profile.quick]
invariant_runs = 100
invariant_depth = 50
invariant_fail_on_revert = false
invariant_call_override = false

# Standard testing
[profile.default.invariant]
invariant_runs = 500
invariant_depth = 128
invariant_fail_on_revert = true
invariant_call_override = false
invariant_shrink_run_limit = 5000

# Thorough testing
[profile.thorough]
invariant_runs = 2000
invariant_depth = 256
invariant_fail_on_revert = true
invariant_call_override = false
invariant_shrink_run_limit = 10000
invariant_preserve_state = true

# Maximum coverage (CI/nightly)
[profile.max]
invariant_runs = 10000
invariant_depth = 500
invariant_fail_on_revert = true
invariant_call_override = false
invariant_shrink_run_limit = 50000
invariant_preserve_state = true
invariant_dictionary_weight = 80
```

## 2. Advanced Invariant Testing Parameters

### Key Parameters Explained

1. **invariant_runs**: Number of times to run invariant tests
   - Development: 100-500
   - CI: 1000-5000
   - Nightly: 10000+

2. **invariant_depth**: Number of calls to make in each run
   - Simple contracts: 50-128
   - Complex state machines: 256-500
   - Deep exploration: 1000+

3. **invariant_fail_on_revert**: Whether to fail tests on reverts
   - Set to `false` during development for faster iteration
   - Set to `true` in CI to catch all issues

4. **invariant_shrink_run_limit**: Maximum attempts to shrink failing sequences
   - Higher values = simpler counterexamples
   - Trade-off: computation time vs clarity

5. **invariant_preserve_state**: Preserve state between runs
   - Enables deeper state exploration
   - Useful for testing complex state transitions

6. **invariant_dictionary_weight**: Weight for dictionary strategies (0-100)
   - Higher = more targeted fuzzing using known values
   - Lower = more random exploration

## 3. Seed Management for Deterministic Testing

### Reproducible Test Failures
```bash
# Run with specific seed
forge test --match-contract ".*Invariant" --seed 0x123456

# Save failing seed for reproduction
FOUNDRY_FUZZ_SEED=0x123456 forge test --match-contract ".*Invariant"

# Use seed file for CI
echo "0x123456" > .failing_seeds
forge test --match-contract ".*Invariant" --seed-file .failing_seeds
```

### Seed Rotation Strategy
```bash
# Generate random seeds for comprehensive coverage
for i in {1..10}; do
  SEED=$(openssl rand -hex 32)
  echo "Testing with seed: $SEED"
  forge test --match-contract ".*Invariant" --seed $SEED || echo $SEED >> .failing_seeds
done
```

## 4. Parallel Execution Strategies

### Local Parallel Testing
```bash
# Run different test categories in parallel
forge test --match-contract "EscrowInvariant" &
forge test --match-contract "GeometryInvariant" &
forge test --match-contract "StateInvariant" &
forge test --match-contract "OwnershipInvariant" &
forge test --match-contract "TransactionalInvariant" &
forge test --match-contract "SystemInvariant" &
wait
```

### Profile-Based Parallel Testing
```bash
# Run multiple profiles simultaneously
FOUNDRY_PROFILE=quick forge test --match-contract ".*Invariant" &
FOUNDRY_PROFILE=thorough forge test --match-contract ".*Invariant" &
FOUNDRY_PROFILE=max forge test --match-contract ".*Invariant" &
wait
```

## 5. Coverage-Guided Fuzzing

### Enable Coverage Collection
```toml
[profile.coverage]
invariant_runs = 5000
invariant_depth = 256
# Coverage-guided fuzzing automatically enabled in Foundry v1.3.0+
fuzz_coverage = true
```

### Analyze Coverage
```bash
# Generate coverage report
forge coverage --match-contract ".*Invariant" --report lcov

# Generate HTML report
genhtml lcov.info -o coverage-report
```

## 6. Handler Optimization Strategies

### Weighted Action Selection
```solidity
function setUp() public {
    // Weight critical actions higher
    targetSelector(FuzzSelector({
        addr: address(handler),
        selectors: [
            (Handler.mintParcel.selector, 30),  // 30% weight
            (Handler.subdivideParcel.selector, 20),  // 20% weight
            (Handler.mergeParcel.selector, 10),  // 10% weight
            (Handler.burnParcel.selector, 5),  // 5% weight
            // ... other actions
        ]
    }));
}
```

### Stateful Fuzzing Improvements
```solidity
// Track action sequences for better reporting
struct ActionSequence {
    string actionName;
    bytes params;
    uint256 timestamp;
}

ActionSequence[] public actionHistory;

modifier trackAction(string memory name) {
    actionHistory.push(ActionSequence(name, msg.data, block.timestamp));
    _;
}
```

## 7. CI/CD Integration

### GitHub Actions Workflow
```yaml
name: Invariant Testing Matrix

on: [push, pull_request]

jobs:
  quick-invariants:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3
      - uses: foundry-rs/foundry-toolchain@v1
      - run: forge test --match-contract ".*Invariant" --profile quick

  thorough-invariants:
    runs-on: ubuntu-latest
    strategy:
      matrix:
        seed: [0x1234, 0x5678, 0x9ABC, 0xDEF0]
    steps:
      - uses: actions/checkout@v3
      - uses: foundry-rs/foundry-toolchain@v1
      - run: forge test --match-contract ".*Invariant" --profile thorough --seed ${{ matrix.seed }}

  nightly-max-invariants:
    runs-on: ubuntu-latest
    if: github.event_name == 'schedule'
    steps:
      - uses: actions/checkout@v3
      - uses: foundry-rs/foundry-toolchain@v1
      - run: forge test --match-contract ".*Invariant" --profile max
```

## 8. Test Execution Commands

### Comprehensive Test Suite
```bash
# Development - Quick feedback
forge test --match-contract ".*Invariant" --profile quick -vv

# Pre-commit - Standard validation  
forge test --match-contract ".*Invariant" -vv

# CI - Thorough testing
FOUNDRY_PROFILE=thorough forge test --match-contract ".*Invariant" -vvv

# Nightly - Maximum coverage
FOUNDRY_PROFILE=max forge test --match-contract ".*Invariant" -vvvv

# Debug specific invariant
forge test --match-test "invariant_nonOverlapping" -vvvv --profile deep

# Test with gas report
forge test --match-contract ".*Invariant" --gas-report

# Test with coverage
forge coverage --match-contract ".*Invariant" --report summary
```

### Makefile Integration
```makefile
# Quick invariant tests
test-invariants-quick:
	@echo "Running quick invariant tests..."
	@FOUNDRY_PROFILE=quick forge test --match-contract ".*Invariant" -vv

# Standard invariant tests
test-invariants:
	@echo "Running standard invariant tests..."
	@forge test --match-contract ".*Invariant" -vv

# Thorough invariant tests with multiple seeds
test-invariants-thorough:
	@echo "Running thorough invariant tests..."
	@for seed in 0x1 0x42 0x123 0x1337; do \
		echo "Testing with seed: $$seed"; \
		FOUNDRY_PROFILE=thorough forge test --match-contract ".*Invariant" --seed $$seed -vv || exit 1; \
	done

# Maximum invariant testing
test-invariants-max:
	@echo "Running maximum invariant tests..."
	@FOUNDRY_PROFILE=max forge test --match-contract ".*Invariant" -vvv

# Test specific category
test-invariants-%:
	@echo "Testing $* invariants..."
	@forge test --match-contract "$*Invariant" -vvv

# Run all profiles in parallel
test-invariants-all:
	@echo "Running all invariant test profiles..."
	@$(MAKE) test-invariants-quick & \
	$(MAKE) test-invariants & \
	$(MAKE) test-invariants-thorough & \
	wait
```

## 9. Monitoring and Metrics

### Test Performance Tracking
```bash
# Measure execution time
time forge test --match-contract ".*Invariant" --profile thorough

# Generate detailed JSON report
forge test --match-contract ".*Invariant" --json > invariant-results.json

# Track gas usage trends
forge test --match-contract ".*Invariant" --gas-report > gas-report.txt
```

### Failure Analysis Script
```bash
#!/bin/bash
# analyze-failures.sh

echo "Analyzing invariant test failures..."

# Run tests and capture output
forge test --match-contract ".*Invariant" -vvv 2>&1 | tee test-output.log

# Extract failure patterns
grep -E "invariant_.*failed" test-output.log | sort | uniq -c | sort -rn

# Find most common revert reasons
grep -E "revert|panic" test-output.log | sort | uniq -c | sort -rn
```

## 10. Advanced Testing Patterns

### Multi-Profile Sequential Testing
```bash
# Start with quick tests, progressively increase depth
forge test --match-contract ".*Invariant" --profile quick && \
forge test --match-contract ".*Invariant" && \
forge test --match-contract ".*Invariant" --profile thorough && \
forge test --match-contract ".*Invariant" --profile max
```

### Targeted Invariant Testing
```bash
# Test high-risk invariants more thoroughly
CRITICAL_INVARIANTS="EscrowReleaseInvariant|NonOverlappingInvariant|FeeConservationInvariant"
forge test --match-contract "$CRITICAL_INVARIANTS" --profile max

# Test other invariants normally
forge test --match-contract ".*Invariant" --no-match-contract "$CRITICAL_INVARIANTS"
```

### Chaos Testing
```bash
# Run with extreme parameters to find edge cases
FOUNDRY_INVARIANT_RUNS=100000 \
FOUNDRY_INVARIANT_DEPTH=1000 \
FOUNDRY_INVARIANT_SHRINK_RUN_LIMIT=100000 \
forge test --match-contract ".*Invariant" -vvvv
```

## 11. Debugging Failed Invariants

### Shrinking Strategies
```toml
[profile.debug]
invariant_runs = 1
invariant_depth = 10
invariant_shrink_run_limit = 100000  # Maximum shrinking
invariant_preserve_state = true
verbosity = 4  # Maximum verbosity
```

### Reproduction Commands
```bash
# Reproduce with specific seed
forge test --match-test "invariant_specificTest" --seed 0xfailed_seed -vvvv

# Debug with single run
FOUNDRY_INVARIANT_RUNS=1 forge test --match-test "invariant_specificTest" -vvvv

# Trace execution
forge test --match-test "invariant_specificTest" --debug
```

## 12. Performance Benchmarking

### Baseline Establishment
```bash
# Create performance baseline
for i in {1..10}; do
  time forge test --match-contract ".*Invariant" --profile thorough 2>&1 | grep "real"
done | awk '{sum+=$2; count++} END {print "Average time:", sum/count}'
```

### Optimization Validation
```bash
# Compare different configurations
echo "Testing configuration impact..."
for profile in quick default thorough max; do
  echo "Profile: $profile"
  time FOUNDRY_PROFILE=$profile forge test --match-contract ".*Invariant" 2>&1 | grep "real"
done
```

## Summary Recommendations

1. **Use Multiple Profiles**: Quick for development, thorough for CI, max for nightly
2. **Implement Seed Rotation**: Test with different seeds to increase coverage
3. **Leverage Parallel Execution**: Run tests in parallel when possible
4. **Monitor Performance**: Track execution time and gas usage
5. **Progressive Testing**: Start quick, increase depth for critical paths
6. **Weighted Actions**: Prioritize critical operations in Handler
7. **Coverage Analysis**: Use coverage reports to identify untested paths
8. **Failure Reproduction**: Save failing seeds for debugging
9. **CI/CD Integration**: Automate different test levels
10. **Regular Benchmarking**: Ensure optimizations don't degrade performance

## Next Steps

1. Implement the recommended configuration tiers in `foundry.toml`
2. Create Makefile targets for different test scenarios
3. Set up CI/CD workflows with matrix testing
4. Establish performance baselines
5. Document failing seeds and their fixes
6. Regular review and adjustment of test parameters based on findings