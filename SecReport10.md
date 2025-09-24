# IPBMax.sol — Time/Block Dependencies Audit (Single-Class)

- Target class: time_block_deps
- Chain: Polygon PoS (native POL)
- solc: 0.8.28
- Proxy pattern: none
- Tokens: Native POL only; ERC721-like storage
- Assumptions: Typical L2 timestamp drift bounds (~±15s); no special miner collusion beyond standard.

---

## Phase 1 — Class-Specific Recon

| Artifact | File:Line(s) | Why relevant |
|---|---|---|
| `deadline` checks in user ops | contracts/IPB_Heavy/IPBMax.sol:634-636, 734-736, 862-864 | Rejects tx if `block.timestamp > deadline`; bounds mempool delay risk. |
| Offer/rent expiry minimum windows | contracts/IPB_Heavy/IPBMax.sol:658-666, 772-780 | `expiry <= block.timestamp + 60` enforces ≥60s validity. |
| Listing expiry computation | contracts/IPB_Heavy/IPBMax.sol:612-617 | `uint64 expiry = uint64(block.timestamp) + duration;` sets listing end. |
| Rental expiry computation | contracts/IPB_Heavy/IPBMax.sol:880-885, 896-899 | `daysCount * 1 days`; overflow guard vs `uint64` then cast. |
| Media request expiry + expire path | contracts/IPB_Heavy/IPBMax.sol:1005-1019, 1122-1131 | 5-minute expiry window; explicit expire function. |
| Pause allowlist (not time-bound) | contracts/IPB_Heavy/IPBMax.sol:72-88 | Safe ops allowed during pause; not time-based but related to liveness. |

---

## Phase 2 — Class Checklist (Time/Block)

- Time/blockstamp reliance; miner manipulation bounds.
  - PASS — All time gates are user-selected (deadlines) or short validity windows (60s minimum); miner drift cannot meaningfully subvert invariant behavior beyond expected boundary conditions.
- Randomness source non-predictable (commit-reveal/VRF).
  - N/A — No randomness used.
- Oracle update cadence, manipulability, and math sanity.
  - N/A — No oracles.

---

## Phase 3 — Findings (This Class Only)

ID | Severity | File:Line | Short Title | Exploitability | Confidence
--- | --- | --- | --- | --- | ---
— | — | — | No time/block FAIL findings | — | —

Notes (informational)
- Small windows: Minimum `expiry > block.timestamp + 60` (offers/rents) is reasonable but may still be tight under network congestion; clients should set larger buffers to reduce timing-related reverts.
- Overflow guards: Rental expiry has explicit guard (880-885). Listing expiry (`uint64(block.timestamp) + duration` at 612) has no explicit overflow check but is practically safe; consider aligning with rental-style guard for consistency.
- Expiration race: Actions that hinge on `<= block.timestamp` edge can be affected by miner-level seconds drift; this is inherent to EVM time semantics and acceptable here given deadlines/buffers.

---

## Phase 4 — Verification Plan (This Class)

- Static checks/tools
  - Grep: `rg -n "block.timestamp|deadline|expiry|days" contracts/IPB_Heavy/IPBMax.sol` to inventory all time uses.
- Dynamic tests (Foundry)
  - `test_Deadlines_Bound_MempoolRisk`: Fuzz `deadline` near `block.timestamp` and assert correct reverts/passes.
  - `test_OfferExpiry_MinWindow`: Fuzz `expiry <= now+60` and assert reverts; `> now+60` passes.
  - `test_RentalExpiry_Guards`: Fuzz `daysCount` near upper bound to trip/avoid overflow guard; assert cast correctness.
  - `test_ListingExpiry_Consistency`: Simulate near-`uint64` wrap (via vm.warp) and assert behavior; optionally add guard if desired.
- Assumptions to validate
  - Client UIs set sufficiently large deadlines; ops teams accept the 60s minimums for validity.

---

## Phase 5 — Confidence & False-Positive Control

- Confidence: 85%
  - Time usage is straightforward; deadlines and expiry windows are explicit. Residual risk is UX timing, not security bypass.
- False-positive review
  - Would change only if a hidden dependency on exact timestamps were introduced; not present now.
- Mitigations in code
  - Uniform deadline checks; explicit overflow guard for rental expiry; persist/expire paths for media requests.

---
