# IPB Invariant Test Suite - Comprehensive Checklist

## Overview
This checklist tracks the implementation and testing of all critical invariants for the IPBMax smart contract. Each invariant is designed to prevent catastrophic failures and ensure system integrity.

## Implementation Progress

### A. Geometry and Partition Invariants
- [ ] **G1. Canonical Geometry for Every Active Token**
  - File: `geometry/G1_CanonicalGeometry.t.sol`
  - Checks: x1 < x2, y1 < y2, coordinates ≤ MAX_COORD, square power-of-two dimensions, grid alignment
  - Implementation: Iterate all active tokens, validate getParcel() results
  - Status: ❌ Not Started

- [ ] **G2. No Overlaps Between Active Tokens**
  - File: `geometry/G2_NoOverlaps.t.sol`
  - Checks: No two active parcels overlap in coordinate space
  - Implementation: O(n²) pairwise comparison of active tokens
  - Status: ❌ Not Started

- [ ] **G3. Area Conservation (World Coverage)**
  - File: `geometry/G3_AreaConservation.t.sol`
  - Checks: Sum of active parcel areas equals MAX_COORD * MAX_COORD
  - Implementation: Accumulate areas of all active tokens
  - Status: ❌ Not Started

- [ ] **G4. Uniqueness of Geometry Among Active Tokens**
  - File: `geometry/G4_UniqueGeometry.t.sol`
  - Checks: No duplicate (x1,y1,x2,y2) coordinates
  - Implementation: Hash geometry and check uniqueness
  - Status: ❌ Not Started

### B. Per-Token State Machine Invariants
- [ ] **S1. State/Fields Coherence**
  - File: `state/S1_StateFieldCoherence.t.sol`
  - Checks: Field combinations match state requirements
  - Implementation: Validate field constraints per state
  - Status: ❌ Not Started

- [ ] **S2. Inactive States Imply Burned**
  - File: `state/S2_InactiveStatesBurned.t.sol`
  - Checks: INACTIVE states ⟺ ownerOf == 0
  - Implementation: Bidirectional state/ownership validation
  - Status: ❌ Not Started

- [ ] **S3. Rented Tokens Have No Open Market Intents**
  - File: `state/S3_RentedNoMarketIntents.t.sol`
  - Checks: RENTED state → no offers/proposals
  - Implementation: Check mappings for rented tokens
  - Status: ❌ Not Started

- [ ] **S4. Burn Clears Intents**
  - File: `state/S4_BurnClearsIntents.t.sol`
  - Checks: ownerOf == 0 → no offers/proposals
  - Implementation: Check mappings for burned tokens
  - Status: ❌ Not Started

### C. Marketplace Invariants
- [ ] **M1. Single Offer and Single Rent Proposal Per Token**
  - File: `marketplace/M1_SingleOfferRentProposal.t.sol`
  - Checks: Mapping structural correctness, ownership restrictions
  - Implementation: Validate offer/proposal fields and constraints
  - Status: ❌ Not Started

- [ ] **M2. Listing Field Sanity**
  - File: `marketplace/M2_ListingFieldSanity.t.sol`
  - Checks: Listed state → valid price/expiry
  - Implementation: Validate listing fields for listed tokens
  - Status: ❌ Not Started

- [ ] **M3. No Offers/Proposals When State Forbids Creation**
  - File: `marketplace/M3_NoOffersWhenForbidden.t.sol`
  - Checks: Only AVAILABLE/LISTED states can have offers
  - Implementation: Check state restrictions on offers/proposals
  - Status: ❌ Not Started

### D. Accounting and Solvency Invariants
- [ ] **A1. Escrow Accounting Equals Live Sums**
  - File: `accounting/A1_EscrowAccounting.t.sol`
  - Checks: totalOffersEscrowed/totalRentEscrowed match calculated sums
  - Implementation: Accumulate from mappings, compare to stored totals
  - Status: ❌ Not Started

- [ ] **A2. Contract Solvency (No Deficit)**
  - File: `accounting/A2_ContractSolvency.t.sol`
  - Checks: balance ≥ totalCredits + totalEscrows
  - Implementation: Track credit holders, sum all liabilities
  - Status: ❌ Not Started

- [ ] **A3. Fee Calculation Never Exceeds Amount**
  - File: `accounting/A3_FeeCalculation.t.sol`
  - Checks: _calculateFinalFee(amount, bps) ≤ amount
  - Implementation: Test fee function with various inputs
  - Status: ❌ Not Started

### E. ERC721 and Supply Invariants
- [ ] **N1. Supply/Balances Consistency**
  - File: `erc721/N1_SupplyBalanceConsistency.t.sol`
  - Checks: Sum of balanceOf == active token count
  - Implementation: Accumulate balances from all owners
  - Status: ❌ Not Started

- [ ] **N2. NextTokenId Monotonic and Consistent**
  - File: `erc721/N2_NextTokenIdMonotonic.t.sol`
  - Checks: nextTokenId == 1 + maxTokenIdEverMinted
  - Implementation: Track max minted ID from Transfer events
  - Status: ❌ Not Started

- [ ] **N3. External Transfers and Approvals Disabled**
  - File: `erc721/N3_TransfersDisabled.t.sol`
  - Checks: All transfer/approval functions revert
  - Implementation: Call functions expecting revert
  - Status: ❌ Not Started

### F. Locking and Pause Invariants
- [ ] **L1. Locks Cleared at Rest**
  - File: `locking/L1_LocksClearedAtRest.t.sol`
  - Checks: All userActiveOp/assetLocks cleared when idle
  - Implementation: Check lock states for all known entities
  - Status: ❌ Not Started

- [ ] **P1. Pause Gating**
  - File: `locking/P1_PauseGating.t.sol`
  - Checks: Only safe operations allowed during pause
  - Implementation: Test operation whitelist during pause
  - Status: ❌ Not Started

### G. Event-Coupled Geometry Checks
- [ ] **E1. Subdivide Event Correctness**
  - File: `events/E1_SubdivideEventCorrectness.t.sol`
  - Checks: Children geometry matches parent subdivision
  - Implementation: Capture events, verify geometry post-subdivide
  - Status: ❌ Not Started

- [ ] **E2. Merge Event Correctness**
  - File: `events/E2_MergeEventCorrectness.t.sol`
  - Checks: Parent geometry matches 4-child merge
  - Implementation: Cache pre-merge data, verify post-merge
  - Status: ❌ Not Started

## Support Infrastructure

### Handler Contract
- [ ] **Enhanced Handler with Comprehensive State Tracking**
  - File: `Handler.sol`
  - Features: Active token tracking, credit holder registry, event monitoring
  - Status: ❌ Not Started

### Test Utilities
- [ ] **Test Runner Script**
  - File: `RunAllInvariants.sh`
  - Purpose: Execute all invariant tests with proper profiling
  - Status: ❌ Not Started

## Testing Configuration
- **Foundry Profile**: Use `invariant` profile (256 runs, 128 depth)
- **Deep Testing**: Use `deep` profile for final validation (1024 runs, 256 depth)
- **Performance Target**: < 5 minutes for full suite execution
- **Coverage Goal**: 100% of critical state transitions

## Validation Checklist
- [ ] All invariants pass with default profile (256 runs)
- [ ] All invariants pass with deep profile (1024 runs)
- [ ] No false positive violations
- [ ] Clear error messages on actual violations
- [ ] Performance meets targets
- [ ] Code coverage analysis complete

## Notes
- Each invariant test is self-contained and can run independently
- Handler provides unified state management across all tests
- O(n²) operations are bounded to reasonable token counts
- Try/catch used throughout for robustness with burned tokens
- Event monitoring enables transitional invariant validation

## Risk Mitigation
This suite protects against:
✅ Geometric corruption (overlaps, invalid dimensions)
✅ Unauthorized ownership/state transitions
✅ Accounting insolvency
✅ Access control violations
✅ State machine violations
✅ Escrow/fee calculation errors
✅ Transfer surface exploits