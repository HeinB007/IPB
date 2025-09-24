# IPBMax.sol — Logic/State Audit (Single-Class)

- Target class: logic_state
- Chain: Polygon PoS (native POL)
- solc: 0.8.28
- Proxy pattern: none
- Tokens: Internal ERC721-like ownership (external transfers disabled); native POL pull-payments
- Assumptions: All user operations route via `exec`; no external admin wrapper beyond what’s in-contract

---

## Phase 1 — Class-Specific Recon

| Artifact | File:Line(s) | Why relevant |
|---|---|---|
| `enum State { NONE, ACTIVE_AVAILABLE, ACTIVE_LISTED, ACTIVE_RENTED, INACTIVE_SUBDIVIDED, INACTIVE_MERGED }` | contracts/IPB_Heavy/IPBMax.sol:115-116 | Core parcel lifecycle states. |
| `exec(uint8,bytes)` entrypoint | contracts/IPB_Heavy/IPBMax.sol:376 | Centralized dispatcher; `onlyEOA`, `nonReentrant`, `notPaused(op)`. |
| State transitions: `_list/_cancelListing/_buyListed` | contracts/IPB_Heavy/IPBMax.sol:600-666 | Listing lifecycle, expiry handling, eventing. |
| State transitions: Offers (`_makeOffer/_cancelOffer/_acceptOffer`) | contracts/IPB_Heavy/IPBMax.sol:669-744 | Offer creation/acceptance; escrow-to-credits. |
| State transitions: Rentals (`_proposeRent/_cancelRentProposal/_acceptRentProposal/_endRental`) | contracts/IPB_Heavy/IPBMax.sol:746-928 | Rental lifecycle, expiry, escrow, tenant assignment. |
| Concurrency locks: `withLock`, `assetLocks`, `userActiveOp` | contracts/IPB_Heavy/IPBMax.sol:66-70,178-186 | Prevent self-conflicting ops; persistent locks used by media flow. |
| Pause gate: `notPaused(op)` | contracts/IPB_Heavy/IPBMax.sol:72-88 | Allows a safe subset (cancel/withdraw/cleanup) during pause. |
| ERC721 external transfers disabled | contracts/IPB_Heavy/IPBMax.sol:1152-1158 | Prevents external transfer paths; only internal `_transfer`. |
| Constructor mint to `playerOne` | contracts/IPB_Heavy/IPBMax.sol:282-329 | Initial ownership; no EOA requirement; interacts with `onlyEOA` policy. |
| Media locks/workflow | contracts/IPB_Heavy/IPBMax.sol:952-1129 | Persistent asset lock; resolution/cancel/expire paths. |

---

## Phase 2 — Class Checklist (Logic/State)

- State machines complete (no stuck states); invariants enforced.
  - FAIL — Genesis can be minted to a contract (`playerOne` not constrained to EOA, 282-289) while all state-changing ops require `onlyEOA` (376) and ERC721 transfers are disabled (1152-1158), creating a permanently stuck parcel.
- Race windows (TOCTOU) between approvals or multi-step actions.
  - FAIL (Low) — Cancellation ops do not respect `assetLocks` (`_cancelOffer` at 713 and `_cancelRentProposal` at 841 lack `withLock`/lock checks) while acceptance paths do (734, 862), permitting conflicting cross-tx races; primarily self-DoS for the owner.
- Edge cases (zero amounts, same address, paused state, under-collateral).
  - PASS — Zero amount checks present; paused gate permits only safe ops; self-purchase prevented; escrow accounting consistent with checks.
- Monotonic counters & nonces: uniqueness and wrap checks.
  - PASS — `nextTokenId` overflow guarded (519-520, 581-583); `nextProposalId` monotonic; `totalBurned` increments on burns.

---

## Phase 3 — Findings (This Class Only)

ID | Severity | File:Line | Short Title | Exploitability | Confidence
--- | --- | --- | --- | --- | ---
LS-01 | High | 282-289, 376, 1152-1158 | Genesis can be stuck if minted to contract | Config/ops | High
LS-02 | Low | 713, 841, 66-70, 734, 862 | Cancel ops ignore asset lock; TOCTOU race | Public (owner-initiated) | Medium

Detailed items

LS-01 — Genesis can be stuck if minted to contract (High)
- Code refs:
  - contracts/IPB_Heavy/IPBMax.sol:282-289 — constructor accepts `playerOne` (no EOA check).
  - contracts/IPB_Heavy/IPBMax.sol:376 — `exec(...)` enforces `onlyEOA`; all state-changing user ops route here.
  - contracts/IPB_Heavy/IPBMax.sol:1152-1158 — External transfer/approval functions revert (`TransfersDisabled`).
- Why exploitable: If `playerOne` is a contract (multisig/smart wallet), it cannot call `exec` due to `onlyEOA`, and there is no external transfer path to move the token. No admin function can transfer ownership. The genesis parcel (and any subsequently minted via merges/subdivides owned by a contract) becomes permanently non-operable.
- Exploit path:
  1) Deploy contract with `playerOne` set to a contract address.
  2) The contract becomes owner of tokenId 1.
  3) Any attempt to list/sell/subdivide/merge fails because `exec` is `onlyEOA` and external transfers are disabled.
- Technical impact: The parcel is stuck; no lifecycle actions possible; economic value locked.
- Business impact: Project launch failure or permanently immobilized asset, reputational damage, legal and user claims risk.
- Remediation (concrete):
  - Enforce EOA at construction: `require(_isEOA(playerOne))`.
  - Alternatively, remove `onlyEOA` or provide a safe admin escape hatch (e.g., one-time emergency transfer callable by admin before first listing), with strict controls.
- Residual risk & trade-offs: Enforcing EOA reduces flexibility (no contract treasuries at genesis); adding an escape hatch introduces governance risk.
- Tags: SWC-124 (Authorization), CWE-670 (Stuck Condition)

LS-02 — Cancel ops ignore asset lock; TOCTOU race (Low)
- Code refs:
  - contracts/IPB_Heavy/IPBMax.sol:713 — `_cancelOffer` lacks `withLock` or asset lock checks.
  - contracts/IPB_Heavy/IPBMax.sol:841 — `_cancelRentProposal` same.
  - contracts/IPB_Heavy/IPBMax.sol:66-70 — `withLock` sets `assetLocks[tokenId]`.
  - contracts/IPB_Heavy/IPBMax.sol:734, 862 — `_acceptOffer`/`_acceptRentProposal` use `withLock`.
- Why exploitable: Acceptance acquires an asset lock; cancellation paths do not respect it. Cross-transaction interleaving can cause an acceptance to revert mid-flight (e.g., totals underflow protection or missing offer/proposal), leading to owner self-DoS or brittle UX around “click race”. Third-party DoS is limited by auth checks (makers cannot cancel pre-expiry; owners would be racing themselves).
- Exploit path:
  1) Owner starts `acceptOffer` (locks asset).
  2) Concurrently, owner (or proposer post-expiry) calls cancel on the same asset.
  3) Depending on ordering, acceptance may revert after partial computations; no state corruption occurs due to checked arithmetic, but UX/API sees sporadic failures.
- Technical impact: Inconsistent UX; occasional revert spikes under contention; no state loss.
- Business impact: User frustration; potential support load.
- Remediation (concrete):
  - Add a lightweight lock respect in cancel paths: `if (assetLocks[tokenId].holder != address(0)) revert AssetLocked();` (or wrap cancels with `withLock(tokenId, ...)`).
- Residual risk & trade-offs: Adds minor friction to cancels during simultaneous actions; improves determinism.
- Tags: CWE-362 (Race Condition)

---

## Phase 4 — Verification Plan (Logic/State)

- Static checks/tools
  - Slither: `locked-ether` (N/A), `reentrancy-*` (sanity), `tx-origin` (context), custom rules for lock-respecting cancels.
  - Grep: `rg -n "withLock\(|AssetLocked\(|_cancelOffer\(|_cancelRentProposal\(" contracts/IPB_Heavy/IPBMax.sol`.
- Dynamic tests (Foundry)
  - `test_GenesisContractOwner_Stuck`: Deploy with `playerOne` as a contract; assert all `exec` ops revert with `EOAOnly()` and no transfer path exists.
  - `test_CancelVsAccept_Race`: Spawn two txs: owner accept and owner cancel; assert one reverts; after remediation, cancels revert with `AssetLocked()` when acceptance holds the lock.
  - `invariant_NoStateCorruption_OnRaces`: Fuzz interleavings; assert `totalOffersEscrowed`/`totalRentEscrowed` remain consistent.
- Assumptions to validate
  - Launch process always sets `playerOne` to an EOA OR governance wants contract ownership at genesis (then remove `onlyEOA` for ops).
  - Desired behavior for cancel/accept interleavings.

---

## Phase 5 — Confidence & False-Positive Control

- Confidence
  - LS-01: 90% — Directly observable from constructor, `onlyEOA`, and disabled transfers.
  - LS-02: 70% — Impact mostly UX/DoS; arithmetic checks prevent corruption; still worth hardening.
- False-positive review
  - LS-01 invalidated if deployment playbook guarantees EOA and is enforced pre-deploy (yet codifying it is safer).
  - LS-02 invalidated if UX accepts occasional reverts and cancel/accept races are intentionally permitted.
- Mitigations in code
  - Concurrency locking present for most ops; escrow accounting uses checked math; pause gate allows safe cleanup.

---

## Out-of-Scope Hints

- Access control: Fee/timelock governance and `tx.origin` EOA gating risks (see SecReport2.md).
- Arithmetic: Outbid rounding permits <5% raises at tiny amounts (see SecReport4.md).

---
