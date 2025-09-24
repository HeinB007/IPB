# IPBMax.sol — DoS/Gas/Grief Audit (Single-Class)

- Target class: dos_gas_grief
- Chain: Polygon PoS (native POL)
- solc: 0.8.28
- Proxy pattern: none
- Tokens: Native POL only; internal ERC721-like ownership; pull-payments via `credits`
- Assumptions: Public mempool; typical Polygon gas limits; users call via `exec`.

---

## Phase 1 — Class-Specific Recon

| Artifact | File:Line(s) | Why relevant |
|---|---|---|
| Bounded loops in merge/subdivide | contracts/IPB_Heavy/IPBMax.sol:548-577, 569-577, 522-531 | Loops are fixed over 4 items; gas bounded. |
| Refund helpers (`_refundAndClear*`) | contracts/IPB_Heavy/IPBMax.sol:1201-1225 | No external calls; credit reclassification only. |
| Withdrawals (`_withdrawCredits` → `_pushNative`) | contracts/IPB_Heavy/IPBMax.sol:1136-1150, 1382-1385 | External call site; CEI and revert-on-failure. |
| Receive handler | contracts/IPB_Heavy/IPBMax.sol:1388-1394 | Forced sends credited to `feeRecipient`; event emitted. |
| Pause gating (`notPaused(op)`) | contracts/IPB_Heavy/IPBMax.sol:72-88 | Allows safe cleanup ops during pause to avoid lock-in. |
| Media request persistent lock | contracts/IPB_Heavy/IPBMax.sol:1005-1019 | 5-minute lock blocks withLock ops; owner/tenant/admin can clear. |
| Cancel vs accept paths | contracts/IPB_Heavy/IPBMax.sol:713-760, 862-906 | Potential cross-tx contention; no unbounded work. |

---

## Phase 2 — Class Checklist (DoS/Gas/Grief)

- Unbounded loops over user-controlled sets; events; external calls in loops.
  - PASS — All loops are over fixed-size arrays (≤4) or absent; no external calls in loops.
- Gas-dependent logic; refunds assumed; transfer/stipend pitfalls.
  - PASS — Uses low-level `call` for native sends; no 2300-stipend assumptions; withdraw reverts on failure.
- Withdrawal patterns susceptible to griefing.
  - PASS — Pull-payments to `msg.sender`; `exec` is `onlyEOA` so withdraw target lacks fallback reverts; failure handled by revert.
- External calls in state-changing flows that can be abused to run out of gas.
  - PASS — Marketplace/offer/rent flows have no external calls; only credits accounting.
- Contract pause/unpause can trap funds or state.
  - PASS — Safe-op allowlist (cancel/withdraw/end rental) works under pause (72-88), enabling cleanup and withdrawals.

---

## Phase 3 — Findings (This Class Only)

ID | Severity | File:Line | Short Title | Exploitability | Confidence
--- | --- | --- | --- | --- | ---
— | — | — | No DoS/Gas/Grief FAIL findings | — | —

Notes (non-fail, informational)
- Media lock window: A media update request sets a 5-minute asset lock (1005-1019), blocking other withLock ops. This is intentional and mitigated by owner/tenant cancel (1102-1116) and admin expire/reject (1056-1097, 1122-1131).
- Cancel vs accept contention: Cancel paths don’t use `withLock` while accept paths do (713, 841 vs 734, 862). Cross-tx races may cause occasional reverts but not state corruption; consider respecting asset locks in cancel paths for smoother UX.

---

## Phase 4 — Verification Plan (This Class)

- Static checks/tools
  - Slither: `calls-in-loop`, `events-access`, `unchecked-send` (none), `reentrancy-*` (sanity).
  - Grep: `rg -n "for \(|while \(|withLock\(|AssetLocked\(" contracts/IPB_Heavy/IPBMax.sol`.
- Dynamic tests (Foundry)
  - `test_MediaLock_Duration_AndClear`: Request, then cancel/expire; assert other ops are blocked then unblocked.
  - `test_Pause_SafeOps`: Pause and attempt all safe ops; assert they succeed; unsafe ops revert with `ContractPaused()`.
  - `test_CancelVsAccept_Contention`: Simulate interleaving; measure revert rate and assert no accounting mismatch.
- Assumptions to validate
  - Media lock duration (5 minutes) acceptable for product UX.
  - No need for bulk-cancel loops that could introduce gas spikes.

---

## Phase 5 — Confidence & False-Positive Control

- Confidence: 85%
  - Code has minimal external calls and bounded loops; residual risk is UX contention, not a gas or DoS exploit.
- False-positive review
  - Would change if new loops over dynamic user sets or external calls inside loops were added.
- Mitigations in code
  - CEI on withdrawals; safe-op allowlist during pause; no token integrations; transfers disabled.

---
