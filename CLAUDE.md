# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Core Contract

The primary focus of this codebase is `contracts/IPB_Heavy/IPBMax.sol` - an Interplanetary Billboard smart contract that implements a coordinate-based parcel system with state transitions, rentals, sales, and geometric operations.

## Essential Commands

### Foundry Binary Path
Foundry is installed at `/Users/heinbezuidenhout/.foundry/bin/forge` - use the full path if forge is not in PATH.

### Build and Compilation
```bash
/Users/heinbezuidenhout/.foundry/bin/forge build
/Users/heinbezuidenhout/.foundry/bin/forge compile
```

### Running Tests

#### All Tests
```bash
/Users/heinbezuidenhout/.foundry/bin/forge test -vv
```

#### Invariant Tests (Primary Focus)
```bash
# All invariant tests
/Users/heinbezuidenhout/.foundry/bin/forge test --match-path "test/invariants/**/*.t.sol" -vv

# Specific categories
/Users/heinbezuidenhout/.foundry/bin/forge test --match-path "test/invariants/escrow/*.t.sol" -vv
/Users/heinbezuidenhout/.foundry/bin/forge test --match-path "test/invariants/geometry/*.t.sol" -vv
/Users/heinbezuidenhout/.foundry/bin/forge test --match-path "test/invariants/ownership/*.t.sol" -vv
/Users/heinbezuidenhout/.foundry/bin/forge test --match-path "test/invariants/state/*.t.sol" -vv
/Users/heinbezuidenhout/.foundry/bin/forge test --match-path "test/invariants/transactional/*.t.sol" -vv
/Users/heinbezuidenhout/.foundry/bin/forge test --match-path "test/invariants/system/*.t.sol" -vv
```

#### Single Test Contract
```bash
/Users/heinbezuidenhout/.foundry/bin/forge test --match-contract "TestContractName" -vv
```

#### Individual Test Function
```bash
/Users/heinbezuidenhout/.foundry/bin/forge test --match-test "test_functionName" -vv
```

#### With Gas Reporting
```bash
/Users/heinbezuidenhout/.foundry/bin/forge test --match-path "test/invariants/**/*.t.sol" --gas-report
```

### Performance and Debugging
```bash
# Extra verbose for debugging
/Users/heinbezuidenhout/.foundry/bin/forge test --match-contract "TestName" -vvv

# Show execution traces
/Users/heinbezuidenhout/.foundry/bin/forge test --match-contract "TestName" -vvv --show-trace

# Custom fuzz runs
/Users/heinbezuidenhout/.foundry/bin/forge test --match-contract "TestName" --fuzz-runs 1000
```

## Contract Architecture

### IPBMax.sol Core Components

1. **State Machine**: Parcels have 6 states: NONE, ACTIVE_AVAILABLE, ACTIVE_LISTED, ACTIVE_RENTED, INACTIVE_SUBDIVIDED, INACTIVE_MERGED

2. **Coordinate System**: 2D grid system with (x1,y1) to (x2,y2) rectangles, max coordinates 8192x8192

3. **Operations**: Single entrypoint `exec(uint8 op, bytes calldata data)` with operation codes:
   - 1: Subdivide parcel
   - 3: List for sale
   - 4: Cancel listing
   - 5: Buy listed parcel
   - 6: Make offer
   - 7: Cancel offer
   - 8: Accept offer
   - 9: Propose rental
   - 10: Cancel rental proposal
   - 11: Accept rental proposal
   - 12: End rental
   - 13: Update metadata
   - 15: Withdraw credits
   - 21: Merge parcels

4. **Access Control**: Admin functions, EOA-only restrictions, concurrency controls via locking mechanism

5. **Native Currency**: Uses POL (Polygon native token) for all payments and fees

### Key Data Structures
- `ParcelData`: Contains coordinates, state, metadata, rental info, listing info
- `OfferData`: Tracks purchase offers with expiry and amounts
- `RentProposalData`: Tracks rental proposals with daily rates and duration

## Testing Framework

### Invariant Testing Setup
The codebase uses a sophisticated invariant testing framework with:

1. **Handler Pattern**: `test/invariants/Handler.sol` provides centralized state tracking for fuzzing
2. **17 Invariants**: Organized into 6 categories (escrow, geometry, ownership, state, system, transactional)
3. **State Mirroring**: Handler tracks users, token IDs, and state transitions for comprehensive validation

### Test Categories
- **Escrow**: Bid management and token existence validation
- **Geometry**: Area conservation, overlap detection, algebraic properties
- **Ownership**: Token ownership rules and permissions
- **State**: Parcel state transitions and persistence
- **System**: Overall system integrity
- **Transactional**: Fee conservation and token supply

### Testing Profiles
```toml
[profile.default.fuzz]
runs = 256

[profile.invariant]
invariant_runs = 256
invariant_depth = 128

[profile.deep]
invariant_runs = 1024
invariant_depth = 256
```

## Important Implementation Notes

### Contract Testing Principles
- Tests should be functional and unbiased - if a test is failing but objective, there may be a contract issue
- The contract should not be altered without involvement when tests reveal objective issues
- Handler pattern enables comprehensive state validation across multiple contract interactions

### Key Patterns from Invariant Testing
- **MockDAI Pattern**: Simple ERC20 mocks work better than mainnet forks for focused testing
- **Event-Based State Mirroring**: Mirror critical contract state for accounting verification
- **Transitional Invariants**: Some invariants require before/after state comparison within Handler
- **Robust Error Handling**: Always use try/catch when iterating over token IDs (tokens can be burned/subdivided)

### Security Considerations
- EOA-only restrictions on sensitive functions
- Reentrancy guards and concurrency controls
- Pause mechanism with safe operations allowed during pause
- Fee recipient must be EOA to prevent fund trapping

## Development Workflow

1. **Contract Changes**: Focus on `contracts/IPB_Heavy/IPBMax.sol`
2. **Testing**: Run relevant invariant test categories after changes
3. **Validation**: Ensure state machine rules are preserved
4. **Debugging**: Use Handler state tracking functions for test analysis

## File Structure Priority

- **Primary**: `contracts/IPB_Heavy/IPBMax.sol` (99% of focus)
- **Testing**: `test/invariants/` directory structure
- **Configuration**: `foundry.toml` for test parameters
- **Documentation**: `test/runTests.md` for detailed test commands