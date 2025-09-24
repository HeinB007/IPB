# Final Synthesis & Prioritization — IPBMax.sol

## Findings Table (Deduplicated)

ID | Severity | File:Line | Short Title | Exploitability | Confidence
--- | --- | --- | --- | --- | ---
AC-01 | High | contracts/IPB_Heavy/IPBMax.sol:420,431,454,1229-1235 | Unbounded admin fee control; no timelock | Admin-only | High
LS-01 | High | contracts/IPB_Heavy/IPBMax.sol:282-289,376,1152-1158 | Contract-owned genesis can be stuck (EOA-only + transfers disabled) | Config/ops | High
AC-04 | Medium | contracts/IPB_Heavy/IPBMax.sol:476-479 | Single-step admin transfer (no accept) | Operator error | Medium
AC-02 | Medium | contracts/IPB_Heavy/IPBMax.sol:55,376,1056,1087,1102,1122 | `tx.origin` EOA gating harms security/composability | Broad (availability) | High
AR-01 | Medium | contracts/IPB_Heavy/IPBMax.sol:682-683,807-808 | Outbid thresholds allow <5% raise (floor division) | Public (grief/fairness) | High
LS-02 | Low | contracts/IPB_Heavy/IPBMax.sol:713,841,66-70,734,862 | Cancel ops ignore asset lock; TOCTOU race vs accept | Public (owner-initiated) | Medium
AC-03 | Low | contracts/IPB_Heavy/IPBMax.sol:440,1056,1087 | Media admin settable to contract but actions are EOA-only | Config-dependent | Medium
AR-02 | Info | contracts/IPB_Heavy/IPBMax.sol:93 | MAX_PRICE_NATIVE comment/value mismatch | Config/ops | Medium
SA-01 | Info | contracts/IPB_Heavy/IPBMax.sol:55,376,41 | No EIP-712/meta-tx; `onlyEOA` blocks relayers | UX/Integration | High


## Executive Summary

- Severity counts: 2 High, 3 Medium, 2 Low, 2 Info
- Estimated funds at risk:
  - AC-01 can confiscate up to 100% of sale/rent consideration via admin-set fees.
  - LS-01 can immobilize the genesis asset (and any contract-owned parcels), stranding economic value.
- Top 3 must-fix:
  1) AC-01: Add fee caps and timelock/multisig control to fee changes.
  2) LS-01: Enforce EOA for `playerOne` or add safe escape hatch; reassess `onlyEOA` policy.
  3) AC-04: Implement two-step admin transfer (accept pattern) to prevent misassignment.
- Overall security grade: B
  - Rationale: Core CEI and reentrancy posture is strong; no external protocol risk. However, governance centralization and EOA/transfer design create high-impact operational risks. Medium issues affect fairness and operability.


## Prioritized Fix List (Owners + Pre‑Merge Tests)

### CRITICAL (now)

- AC-01 — Fee caps + change control
  - Code changes:
    - Enforce upper bounds: `require(_saleFeeBps <= 1000)`, `require(_rentFeeBps <= 1000)` in `setFees` (contracts/IPB_Heavy/IPBMax.sol:420).
    - Cap `minFeeNative` to a sane maximum (e.g., `<= 1e18`) in `setMinFee` (contracts/IPB_Heavy/IPBMax.sol:454).
    - Gate `setFees`, `setMinFee`, `setOfferCreationFee` behind an on-chain timelock/multisig exec path (governance wrapper) or document operational SLOs and alarms.
  - Tests:
    - `test_FeeBps_Capped` (Foundry): setting > cap reverts; boundary passes.
    - `test_MinFee_Capped` (Foundry): setting > cap reverts.
    - `invariant_FeeNeverExceedsAmount`: `_calculateFinalFee` ≤ `amount` for any inputs.
  - Owner: Protocol governance / core devs.

- LS-01 — Genesis stuck prevention
  - Code changes:
    - Add `require(_isEOA(playerOne))` in constructor (contracts/IPB_Heavy/IPBMax.sol:282-289), or
    - Provide a one-time admin rescue transfer callable only before any stateful actions, or
    - Relax `onlyEOA` on `exec` (selected ops) with `nonReentrant` retained, if contract ownership is desired.
  - Tests:
    - `test_PlayerOne_MustBeEOA`: deploying with contract `playerOne` reverts.
    - `test_RescueTransfer_OnlyBeforeUse`: if adding rescue, verify constraints and events.
  - Owner: Protocol governance / core devs.

- AC-04 — Two-step admin transfer
  - Code changes:
    - Replace `transferAdmin(address)` (contracts/IPB_Heavy/IPBMax.sol:476-479) with two-step: `transferAdmin(newAdmin)` sets `pendingAdmin`; `acceptAdmin()` by `pendingAdmin` finalizes.
  - Tests:
    - `test_AdminTransfer_TwoStep`: only pending admin can accept; wrong address cannot seize control; original admin retains until accept.
  - Owner: Protocol governance / core devs.

### HIGH (before mainnet)

- AC-02 — `tx.origin` EOA gating risks
  - Code changes:
    - Remove/relax `onlyEOA` (contracts/IPB_Heavy/IPBMax.sol:55) for user/admin paths where multisig/AA support is needed; keep `nonReentrant` and CEI.
    - If EOA-only is policy, codify it in deployment docs and ensure genesis, `feeRecipient`, and `mediaUpdateAdmin` are EOAs.
  - Tests:
    - `test_Exec_ContractCaller_Policy`: document expected behavior (revert or allow) and assert accordingly.
  - Owner: Protocol governance / core devs.

- AR-01 — Strict 5% outbid thresholds
  - Code changes:
    - Replace `minNext = (old * 105) / 100` with rounding-up: `minNext = (old * 105 + 99) / 100` at contracts/IPB_Heavy/IPBMax.sol:682-683,807-808; or compare on cross-multiply to avoid division.
  - Tests:
    - `test_Outbid_RoundingUp`: `old=1` requires `new=2` (or `>= ceil(1.05)`), not `1`.
  - Owner: Core devs.

### MEDIUM

- LS-02 — Respect asset lock on cancel paths
  - Code changes:
    - In `_cancelOffer` (contracts/IPB_Heavy/IPBMax.sol:713) and `_cancelRentProposal` (contracts/IPB_Heavy/IPBMax.sol:841), add `if (assetLocks[tokenId].holder != address(0)) revert AssetLocked();` or wrap with `withLock`.
  - Tests:
    - `test_CancelVsAccept_Race`: during accept (lock held), cancel reverts with `AssetLocked()`.
  - Owner: Core devs.

- AC-03 — Media admin EOA enforcement (or support multisigs)
  - Code changes:
    - Either enforce EOA in `setMediaUpdateAdmin` (contracts/IPB_Heavy/IPBMax.sol:440) with `require(_isEOA(newAdmin))`, or remove `onlyEOA` from media admin functions to allow multisigs.
  - Tests:
    - `test_MediaAdmin_ContractPolicy`: verify expected behavior for contract admins (revert or allow).
  - Owner: Core devs.

### LOW / INFO

- AR-02 — MAX_PRICE_NATIVE comment/value mismatch
  - Action: Align comment with value at contracts/IPB_Heavy/IPBMax.sol:93 (value is `5_000_000e18`, comment says “1 Million POL”).
  - Owner: Core devs / docs.

- SA-01 — Meta‑tx/EIP‑712 not supported (by design)
  - Action: Document explicitly; if adding later, implement EIP‑712 domain, nonces, and replay protection; revisit `onlyEOA`.
  - Owner: Protocol governance / core devs.


## Regression Plan (Invariants & Test IDs)

- Invariants
  - Escrow accounting: Sum of active offers/rents equals `totalOffersEscrowed`/`totalRentEscrowed` at all times.
  - Fees: For any sale/rent, `fee <= amount` and respects configured caps post-fix.
  - Locks: When `assetLocks[tokenId]` is nonzero, conflicting ops revert with `AssetLocked()`.
  - Rental/listing expiry: No overflow on `uint64` casts; post-fix fuzz proves bounds.
- Tests
  - Fee caps: `test_FeeBps_Capped`, `test_MinFee_Capped`, `invariant_FeeNeverExceedsAmount`.
  - Admin transfer: `test_AdminTransfer_TwoStep`.
  - Genesis owner policy: `test_PlayerOne_MustBeEOA` (or rescue path tests).
  - Outbid rounding: `test_Outbid_RoundingUp` (offers and rents).
  - Lock contention: `test_CancelVsAccept_Race`.


## Residual Risk & Monitoring

- Residual risks
  - Open outbid design enables mempool competition (product trade‑off); mitigated by 5% step and deadlines.
  - EOA-only policy reduces composability; ensure it aligns with long‑term strategy.
- Monitoring/alerting
  - Watch admin events: `FeesUpdated` (contracts/IPB_Heavy/IPBMax.sol:253), `OfferCreationFeeUpdated` (260), `FeeRecipientUpdated` (254), `Paused` (256), `AdminTransferred` (189).
  - Alert on fee changes > expected bands; alert on pause toggles; alert on admin transfer.

