# IPBMax.sol — Initialization/Ownership Audit (Single-Class)

- Target class: initialization_ownership
- Chain: Polygon PoS (native POL)
- solc: 0.8.28
- Proxy pattern: none
- Tokens: Internal ERC721-like ownership (external transfers disabled); native POL pull-payments
- Assumptions: Deployed directly (no proxy). Admin intended to be a multisig. PlayerOne expected to be a human EOA.

---

## Phase 1 — Class-Specific Recon

| Artifact | File:Line(s) | Why relevant |
|---|---|---|
| `constructor(address playerOne, address _feeRecipient)` | contracts/IPB_Heavy/IPBMax.sol:282-289 | Initializes `admin=msg.sender`, sets `feeRecipient` (EOA-enforced), mints genesis to `playerOne` (no EOA check). |
| `AdminTransferred` event and `transferAdmin` | contracts/IPB_Heavy/IPBMax.sol:470-479 | Single-step transfer to `newAdmin`; no accept phase. |
| `onlyAdmin` modifier | contracts/IPB_Heavy/IPBMax.sol:54 | Governs privileged config paths. |
| `setPaused(bool)` and pause policy | contracts/IPB_Heavy/IPBMax.sol:465-468, 72-88 | One admin controls pause; safe-op allowlist acts as break-glass. |
| `setFeeRecipient(address)` | contracts/IPB_Heavy/IPBMax.sol:405-419 | Enforces EOA recipient; migrates credited funds. |
| `setMediaUpdateAdmin(address)` and media admin calls | contracts/IPB_Heavy/IPBMax.sol:440-452, 1056-1081, 1087-1097 | Role not EOA-checked at assignment; approve/reject are `onlyEOA`, creating potential misconfiguration. |
| `exec(uint8,bytes)` | contracts/IPB_Heavy/IPBMax.sol:376 | All user ops require `onlyEOA`; affects playerOne/ownership usability at genesis. |
| ERC721 external transfers disabled | contracts/IPB_Heavy/IPBMax.sol:1152-1158 | No fallback path to move ownership if the owner cannot call `exec`. |

---

## Phase 2 — Class Checklist (Initialization/Ownership)

- Ownership initialized once; transfer flows safe; zero-address guarded.
  - FAIL — `transferAdmin` is single-step without accept; operator error can irreversibly mis-assign ownership (contracts/IPB_Heavy/IPBMax.sol:476-479). Zero-address is checked.
- Default roles hardened; no “uninitialized proxy” takeover.
  - PASS/N/A — No proxy; `admin` set in constructor; no initializer externals.
- Pauser/emergency roles separated; break-glass defined.
  - FAIL/Partial — Single `admin` controls pause and parameters; break-glass exists via `notPaused(op)` allowlist (72-88) but no role separation.
- No “uninitialized proxy” takeover; constructor vs initializer correctness.
  - PASS — Constructor performs initialization; no initializer exposed.

---

## Phase 3 — Findings (This Class Only)

ID | Severity | File:Line | Short Title | Exploitability | Confidence
--- | --- | --- | --- | --- | ---
IO-01 | High | 282-289, 376, 1152-1158 | Genesis can be stuck if `playerOne` is a contract | Config/ops | High
IO-02 | Medium | 476-479 | Single-step admin transfer (no accept) | Operator error | High
IO-03 | Low | 440-452, 1056-1081, 1087-1097 | Media admin can be set to contract but actions are EOA-only | Config-dependent | Medium

Detailed items

IO-01 — Genesis can be stuck if `playerOne` is a contract (High)
- Code refs and snippet:
  - contracts/IPB_Heavy/IPBMax.sol:282-289
    `admin = msg.sender; feeRecipient = _feeRecipient; _mint(playerOne, GENESIS_TOKEN_ID);`
  - contracts/IPB_Heavy/IPBMax.sol:376 — `exec(... ) external ... onlyEOA`
  - contracts/IPB_Heavy/IPBMax.sol:1152-1158 — All ERC721 external transfers revert
- Why it’s exploitable: If `playerOne` is a contract (multisig/smart wallet), it cannot use `exec` due to `onlyEOA`, and there is no ERC721 transfer path. No admin function can forcibly transfer user parcels. The genesis parcel becomes permanently non-operable.
- Exploit path: Deploy with `playerOne` a contract; it cannot list/sell/subdivide/merge because `exec` rejects contracts; ownership cannot move due to disabled transfers.
- Technical impact: Asset immobility and economic lock-up.
- Business impact: Launch failure or stuck asset; user and reputational risk.
- Remediation: Enforce EOA at construction (`require(_isEOA(playerOne))`) or allow controlled escape (two-step admin rescue before first action) or remove EOA gating for user ops (with reentrancy protections retained).
- Residual risk: Tightening to EOA reduces treasury/contract ownership options; escape hatches add governance risk.
- Tags: SWC-124, CWE-670

IO-02 — Single-step admin transfer (no accept) (Medium)
- Code refs and snippet: contracts/IPB_Heavy/IPBMax.sol:476-479 — `transferAdmin(address newAdmin)` sets immediately after event.
- Why it’s exploitable: Mistyping or transferring to an address without key control irreversibly loses admin; no accept/rollback.
- Exploit path: Admin calls with wrong `newAdmin`; control lost.
- Technical impact: Governance lockout.
- Business impact: Inability to pause, set fees, or rotate roles; incident response degraded.
- Remediation: Two-step ownership transfer (`transferAdmin(newAdmin)` then `acceptAdmin()` by `newAdmin`) or timelock the change.
- Residual risk: Slight operational friction; large improvement to safety.
- Tags: SWC-105/124, CWE-732

IO-03 — Media admin can be set to contract but actions are EOA-only (Low)
- Code refs: set role (440-452) lacks EOA enforcement; admin actions are `onlyEOA` (1056-1081, 1087-1097).
- Why it’s exploitable: Misconfiguration DoS for media approvals if set to a contract; requests can still be expired/canceled, so not permanent.
- Exploit path: Set `mediaUpdateAdmin` to a contract; approve/reject revert with `EOAOnly()`.
- Technical impact: Media moderation outage until reconfigured.
- Business impact: Poor UX and support overhead.
- Remediation: Enforce EOA at assignment (`require(_isEOA(newAdmin))`) or remove `onlyEOA` on these admin functions to support multisigs.
- Residual risk: EOA requirement reduces flexibility; allowing contracts broadens surface but fixes ops.
- Tags: SWC-105/124

---

## Phase 4 — Verification Plan (This Class)

- Static checks/tools
  - Slither: `owasp-owner-not-initialized` (context), `tx-origin` (context), custom grep for constructor/transferAdmin.
  - Grep: `rg -n "constructor\(|transferAdmin\(|setMediaUpdateAdmin\(|onlyEOA" contracts/IPB_Heavy/IPBMax.sol`.
- Dynamic tests (Foundry)
  - `test_PlayerOneContract_Stuck`: Deploy with contract `playerOne`; assert all `exec` ops revert with `EOAOnly()` and transfers disabled.
  - `test_AdminTransfer_TwoStep`: If two-step implemented, assert only `acceptAdmin()` finalizes; mis-typed address cannot take control.
  - `test_MediaAdmin_NonEOA_DoS`: Set media admin to a contract; assert approve/reject revert; expire path still works.
- Assumptions to validate
  - Policy on EOA vs contract ownership at genesis.
  - Desire for two-step admin transfer and operational timelock.
  - Media moderation role expectations (EOA vs multisig).

---

## Phase 5 — Confidence & False-Positive Control (This Class)

- Confidence
  - IO-01: 90% — Deterministic from constructor + onlyEOA + disabled transfers.
  - IO-02: 90% — Clear lack of accept step; widely recognized best practice.
  - IO-03: 70% — Impact depends on deployment configuration.
- False-positive review
  - IO-01 invalid if deployment playbook guarantees EOA `playerOne` (codifying still safer).
  - IO-02 invalid if an external governance wrapper enforces two-step; not present in code.
  - IO-03 invalid if policy mandates EOA media admin.
- In-code mitigations
  - Break-glass safe-op list during pause; feeRecipient is EOA-constrained; admin-only setters well-gated.

---

## Out-of-Scope Hints (1-liners)

- Access control: Fee centralization; timelock/multisig recommended.
- Arithmetic: Outbid rounding allows <5% raises at tiny amounts.
- Logic/state: Cancel vs accept race; consider lock-respecting cancels.

---
