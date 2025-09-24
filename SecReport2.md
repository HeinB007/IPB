# IPBMax.sol — Access Control Audit (Single-Class)

- Target class: access_control (SWC-105/124)
- Chain: Polygon PoS (native POL)
- solc: 0.8.28
- Proxy pattern: none (direct deployment)
- Tokens: Minimal ERC-721-like ownership (transfers disabled); native POL pull-payments via `credits`
- Assumptions: Admin is controlled by a trusted ops entity; no external timelock/multisig contract enforced by code.

---

## Phase 1 — Class-Specific Recon

Artifacts intersecting access control and why they matter.

| Artifact | File:Line | Why relevant |
|---|---|---|
| `admin` storage var | contracts/IPB_Heavy/IPBMax.sol:53 | Root privileged account. |
| `onlyAdmin` modifier | contracts/IPB_Heavy/IPBMax.sol:54 | Gating for config functions. |
| `onlyEOA` (uses `tx.origin`) | contracts/IPB_Heavy/IPBMax.sol:55 | EOA-only gate; impacts composability and multisig usage. |
| `exec(uint8,bytes)` | contracts/IPB_Heavy/IPBMax.sol:376 | Single entrypoint for user actions; gated by `onlyEOA`. |
| Fee/param setters (`setFees`, `setMinFee`, `setOfferCreationFee`) | contracts/IPB_Heavy/IPBMax.sol:420,454,431 | Admin can change fee economics with no bounds/timelock. |
| `setFeeRecipient` | contracts/IPB_Heavy/IPBMax.sol:405 | Admin can redirect fees/credits; migrates balances. |
| `setPaused` | contracts/IPB_Heavy/IPBMax.sol:465 | Global pause by admin; some ops still allowed. |
| `transferAdmin` | contracts/IPB_Heavy/IPBMax.sol:476 | Single-step admin transfer; no accept phase. |
| `mediaUpdateAdmin` storage var | contracts/IPB_Heavy/IPBMax.sol:99 | Separate privileged EOA for media approvals. |
| `approveMediaUpdate` | contracts/IPB_Heavy/IPBMax.sol:1056 | Requires `onlyEOA` and `msg.sender==mediaUpdateAdmin` (EOA-only). |
| `rejectMediaUpdate` | contracts/IPB_Heavy/IPBMax.sol:1087 | Same as above; EOA-only. |
| `cancelMediaUpdateRequest` | contracts/IPB_Heavy/IPBMax.sol:1102 | EOA-only; controller actions during media workflow. |
| `expireMediaUpdate` | contracts/IPB_Heavy/IPBMax.sol:1122 | EOA-only; resolves stale requests. |
| `_isEOA(address)` | contracts/IPB_Heavy/IPBMax.sol:1418 | Implementation of EOA heuristic via `code.length==0`. |
| Events (`FeesUpdated`, `FeeRecipientUpdated`, `Paused`, etc.) | contracts/IPB_Heavy/IPBMax.sol:252-260 | Off-chain oversight for sensitive admin actions. |

---

## Phase 2 — Class Checklist (Access Control)

- Every critical function gated? Are role checks correct & non-bypassable?
  - PASS — Admin-only setters are `onlyAdmin` (e.g., 405, 420, 431, 440, 449, 454, 459, 465, 476). User ops route through `exec` which enforces EOA and internal ownership/tenant checks.
- Role grant/revoke hygiene; initial admin transfer; zero-address owner checks.
  - FAIL — Single-step `transferAdmin` without accept/commit-reveal may brick or misdirect control if mis-typed (contracts/IPB_Heavy/IPBMax.sol:476-479). Zero-address checks exist, but no 2-step handover.
- Timelock/multisig actually enforced on upgrades & sweeps?
  - FAIL — No on-chain timelock/multisig enforcement for economic-critical setters; admin can immediately raise fees or redirect `feeRecipient` (contracts/IPB_Heavy/IPBMax.sol:405,420,431,454,465).
- Meta-tx relayers / EOA assumptions; tx.origin misuse.
  - FAIL — `onlyEOA` relies on `tx.origin` and blocks contract wallets/multisigs; applied to `exec` and media admin functions (contracts/IPB_Heavy/IPBMax.sol:55,376,1056,1087,1102,1122).
- Event emission for sensitive actions; off-chain oversight enabled.
  - PASS — Setters emit events (`FeesUpdated`, `OfferCreationFeeUpdated`, `FeeRecipientUpdated`, `Paused`, `DurationsUpdated`) enabling monitoring (contracts/IPB_Heavy/IPBMax.sol:252-260; 418; 433; 457; 467; 463).

---

## Phase 3 — Findings (Access Control Only)

Table

ID | Severity | File:Line | Short Title | Exploitability | Confidence
--- | --- | --- | --- | --- | ---
AC-01 | High | contracts/IPB_Heavy/IPBMax.sol:420,454,431 | Unbounded admin fee control; no timelock | Admin-only | High
AC-02 | Medium | contracts/IPB_Heavy/IPBMax.sol:55,376,1056,1087,1102,1122 | `tx.origin` EOA gating harms security/composability | Broad (availability) | High
AC-03 | Low | contracts/IPB_Heavy/IPBMax.sol:440,1056,1087 | Media admin forced to EOA; misconfiguration DoS | Config-dependent | Medium
AC-04 | Medium | contracts/IPB_Heavy/IPBMax.sol:476 | Single-step admin transfer (no accept) | Operator error | Medium

Detailed items

AC-01 — Unbounded admin fee control; no timelock (High)
- Code refs and snippet:
  - contracts/IPB_Heavy/IPBMax.sol:420 — `function setFees(uint16 _saleFeeBps, uint16 _rentFeeBps, ...) external onlyAdmin` (no caps)
  - contracts/IPB_Heavy/IPBMax.sol:454 — `function setMinFee(uint256 _minFeeNative) external onlyAdmin`
  - contracts/IPB_Heavy/IPBMax.sol:431 — `function setOfferCreationFee(uint256 newFee) external onlyAdmin`
  - contracts/IPB_Heavy/IPBMax.sol:1229-1235 — `_calculateFinalFee` uses `max(calculatedFee, minFeeNative)` then caps to `amount` (enables up to 100% fees)
- Why exploitable: Admin can set `saleFeeBps`/`rentFeeBps` and/or `minFeeNative` such that fees equal 100% of the trade/rent amount. No timelock/multisig in code means changes apply immediately.
- Exploit path:
  1) Admin calls `setFees(>=10000 bps, ...)` or sets `minFeeNative` above typical payment sizes.
  2) Users buy/rent; `_calculateFinalFee` consumes entire consideration as fees.
  3) Proceeds route to `feeRecipient` via `credits`.
- Technical impact: Sale/rent proceeds are confiscated as protocol fees; users/tenants/sellers lose expected payouts.
- Business impact: Severe trust centralization; potential reputational/regulatory risk if fees are raised unexpectedly.
- Remediation:
  - Enforce immutable caps: e.g., `require(_saleFeeBps <= 1000)` and `require(_rentFeeBps <= 1000)` (10%).
  - Cap `minFeeNative` to a small bound and/or relate it to transaction size.
  - Gate fee changes behind on-chain timelock or role that a multisig controls.
- Residual risk & trade-offs: Lower fee caps reduce response flexibility; timelock adds operational latency but greatly improves user safety.
- Tags: SWC-105, SWC-124, CWE-284 (Improper Access Control)

AC-02 — `tx.origin` EOA gating harms security/composability (Medium)
- Code refs and snippet:
  - contracts/IPB_Heavy/IPBMax.sol:55 — `modifier onlyEOA { if (msg.sender != tx.origin) revert EOAOnly(); _; }`
  - contracts/IPB_Heavy/IPBMax.sol:376 — `exec(...) external ... onlyEOA`
  - contracts/IPB_Heavy/IPBMax.sol:1056,1087,1102,1122 — media admin functions are `onlyEOA`
- Why exploitable: `tx.origin`-based gates block multisigs, smart wallets, and relayers. Future account abstraction (and EIP-3074 style flows) can break assumptions. Phishing patterns around `tx.origin` are well-known. This is not a direct funds drain but creates availability and operational risk for legitimate users and admins.
- Exploit path:
  1) Governance config moves admin/media roles to a multisig.
  2) All `onlyEOA`-gated paths revert, freezing those operations until roles are moved back to an EOA.
- Technical impact: Loss of composability; inability to operate via multisig; blocks meta-tx.
- Business impact: Operational friction, reduced integrability, and potential outage if roles are misconfigured.
- Remediation:
  - Remove `tx.origin` checks; prefer allowlisting roles and using reentrancy guards for safety.
  - If EOA-only truly desired, enforce via off-chain policy; do not encode `tx.origin` in consensus rules.
- Residual risk & trade-offs: Removing `onlyEOA` increases integration surface; keep nonReentrant and CEI patterns to mitigate reentrancy.
- Tags: SWC-115 (tx.origin), SWC-105, CWE-284

AC-03 — Media admin forced to EOA; misconfiguration DoS (Low)
- Code refs and snippet:
  - contracts/IPB_Heavy/IPBMax.sol:440 — `setMediaUpdateAdmin(address newAdmin)` has no EOA requirement.
  - contracts/IPB_Heavy/IPBMax.sol:1056,1087 — admin actions are `onlyEOA`.
- Why exploitable: If `mediaUpdateAdmin` is set to a multisig/contract, admin cannot approve/reject due to `onlyEOA`, causing stuck media requests until reconfigured.
- Exploit path: Admin sets `mediaUpdateAdmin` to a contract wallet; subsequent approve/reject calls revert with `EOAOnly()`.
- Technical impact: Temporary denial-of-service for media update approvals.
- Business impact: Content moderation workflow outage; user frustration.
- Remediation: Either enforce EOA at assignment (`require(_isEOA(newAdmin))`) or remove `onlyEOA` on these admin functions to allow multisigs.
- Residual risk & trade-offs: Enforcing EOA reduces flexibility; allowing contracts restores robustness.
- Tags: SWC-105, CWE-284

AC-04 — Single-step admin transfer (no accept) (Medium)
- Code refs and snippet:
  - contracts/IPB_Heavy/IPBMax.sol:476-479 — `transferAdmin(address newAdmin)` sets immediately after event; no accept.
- Why exploitable: Operator error (typo/wrong address) irreversibly transfers control; no recovery without governance backstop.
- Exploit path: Admin mis-types an address or sends to an address without key control; contract becomes de-facto locked.
- Technical impact: Permanent loss of admin control.
- Business impact: Governance lockout; inability to respond to incidents.
- Remediation: Implement two-step transfer (`transferAdmin(newAdmin)` then `acceptAdmin()` by the new address) or timelock the change.
- Residual risk & trade-offs: Two-step adds an extra step but dramatically reduces irreversible mistakes.
- Tags: SWC-105, CWE-732

---

## Phase 4 — Verification Plan (Access Control)

- Static checks/tools
  - Slither: `solc-version`, `tx-origin`, `missing-zero-check` (confirm), `unbounded-params` (custom), `events-missing` (confirm setter events), `incorrect-equality` (N/A).
  - Grep: `rg -n "tx.origin|onlyEOA|onlyAdmin|setFees|setMinFee|setOfferCreationFee|setFeeRecipient|transferAdmin"`.
- Dynamic tests (Foundry)
  - `test_FeesCannotExceedCap`: fuzz setters but assert enforced caps (post-fix) and that sales/rents cannot be fully confiscatory.
  - `test_AdminChangesAreTimelocked`: simulate timelock delay (if added) before fee changes take effect.
  - `test_ExecBlockedFromContract`: verify current `onlyEOA` blocks contract callers; if removed, ensure reentrancy protections hold.
  - `test_MediaAdminMultisig`: set media admin to a contract and assert approve/reject behavior per chosen policy (EOA enforced or not).
  - `test_AdminTwoStepTransfer`: require accept step; assert mis-typed transfers do not finalize.
- Assumptions to validate
  - Organizational requirement for EOA vs multisig operation.
  - Acceptable fee bounds (e.g., ≤10%); desired min-fee policy.
  - Whether operational timelock is mandated.

---

## Phase 5 — Confidence & False-Positive Control

- Confidence per finding
  - AC-01: 90% — Direct code enables 100% fees; no caps/timelock present.
  - AC-02: 95% — `tx.origin` gating is explicit and widely considered an anti-pattern.
  - AC-03: 70% — Impact depends on governance choosing a contract wallet for media admin.
  - AC-04: 85% — One-step transfer is clear; operational risk is real.
- False-positive review
  - AC-01: Would be invalidated if external governance/timelock is guaranteed and strictly used or if fee caps exist elsewhere (none found).
  - AC-02: Would be mitigated if EOA-only is a conscious, documented policy and long-term acceptable; still harmful to composability.
  - AC-03: Not an issue if policy mandates EOA media admin and is enforced off-chain.
  - AC-04: Not an issue if a robust, audited admin wrapper enforces two-step externally.
- In-code mitigations
  - NonReentrancy and CEI patterns help with safety after removing `onlyEOA`.
  - Events emitted for most admin setters enable monitoring.

---

## Out-of-Scope Hints

- Reentrancy: native `call` in withdrawals uses nonReentrant and CEI; looks disciplined.
- Arithmetic: rental expiry casting checks added; good, but review all casts and unchecked blocks.
- DoS/Gas: loops are bounded (≤4) in merge/subdivide; low risk.

---
