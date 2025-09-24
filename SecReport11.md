# IPBMax.sol — Upgradeability Audit (Single-Class)

- Target class: upgradeability
- Chain: Polygon PoS (native POL)
- solc: 0.8.28
- Proxy pattern: none (direct deployment)
- Tokens: Native POL only; internal ERC721-like storage; transfers disabled
- Assumptions: No proxy/beacon; no plan to upgrade in place.

---

## Phase 1 — Class-Specific Recon

| Artifact | File:Line(s) | Why relevant |
|---|---|---|
| `constructor(address playerOne, address _feeRecipient)` | contracts/IPB_Heavy/IPBMax.sol:282-329 | Uses constructor (not initializer); sets storage and mints genesis. |
| No `initializer/reinitializer` modifiers present | N/A | Confirms non-proxied deployment intent. |
| No `upgradeTo` / `proxiableUUID` / `delegatecall` | N/A | No UUPS/transparent hooks present. |
| Storage layout (state vars/enums/structs) | contracts/IPB_Heavy/IPBMax.sol:90-186, 115-160 | Direct layout; no storage gaps reserved. |
| Interface support function | contracts/IPB_Heavy/IPBMax.sol:1406-1410 | Pure view; not upgrade-related. |

---

## Phase 2 — Class Checklist (Upgradeability)

- Storage layout safety; gaps; no variable shadowing.
  - PASS — Single, non-upgradeable contract; no proxy storage collision risk; no gaps needed.
- initializer/reinitializer correct; constructor logic migrated.
  - PASS — Uses constructor; no initializer exposed; not a proxy deployment.
- upgradeTo(_impl) access bound to timelock/multisig; no delegatecall footguns.
  - N/A — No upgrade path present; no delegatecall usage.
- Post-upgrade invariants; rollback test; proxiableUUID checks (UUPS).
  - N/A — Not applicable without UUPS.

---

## Phase 3 — Findings (This Class Only)

ID | Severity | File:Line | Short Title | Exploitability | Confidence
--- | --- | --- | --- | --- | ---
— | — | — | No upgradeability FAIL findings | — | —

Notes (informational)
- Non-upgradeable design: Bugs require redeployment and migration; this is a product/ops consideration, not a security fail.
- If a proxy is introduced later, storage layout must be frozen and gaps added; current code has no reserved gaps.

---

## Phase 4 — Verification Plan (This Class)

- Static checks/tools
  - Slither: `proxy-upgrade-*` (should report none), `dangerous-delegatecall` (none), `missing-initializer` (N/A for non-proxy).
  - Grep: `rg -n "upgradeTo|proxiableUUID|delegatecall|initializer|reinitializer" contracts/IPB_Heavy/IPBMax.sol`.
- Dynamic tests (Foundry)
  - N/A — No upgrade surface to exercise.
- Assumptions to validate
  - No hidden proxy usage in deployment scripts; contract is deployed directly.

---

## Phase 5 — Confidence & False-Positive Control

- Confidence: 95%
  - Absence of proxy/upgrade hooks is clear; constructor usage confirms direct deployment.
- False-positive review
  - Would change only if an external proxy wrapper is used despite code; verify deployment path.
- Mitigations in code
  - None required for upgradeability; keep deployment immutable or add proxy patterns explicitly if needed.

---

## Out-of-Scope Hints

- Access control centralization and EOA gating (see SecReport2.md).
- Logic/state stuck risk for contract-owned genesis (see SecReport5.md).

---
