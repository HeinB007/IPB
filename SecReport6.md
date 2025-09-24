# IPBMax.sol — External Dependency Audit (Single-Class)

- Target class: external_dependency
- Chain: Polygon PoS (native POL)
- solc: 0.8.28
- Proxy pattern: none
- Tokens: None (native POL only); ERC721-like storage with transfers disabled
- Assumptions: No external protocols/libraries; all value moves are native via `call`.

---

## Phase 1 — Class-Specific Recon

| Artifact | File:Line(s) | Why relevant |
|---|---|---|
| `_pushNative(address to, uint256 amount)` | contracts/IPB_Heavy/IPBMax.sol:1382-1385 | Sole external call site using `to.call{value: amount}("")`. |
| `_withdrawCredits(uint256 amount)` | contracts/IPB_Heavy/IPBMax.sol:1136-1150 | Performs CEI then calls `_pushNative`; entry via `exec` with `nonReentrant onlyEOA`. |
| `receive()` | contracts/IPB_Heavy/IPBMax.sol:1388-1394 | Accepts forced POL; credits `feeRecipient`; emits `ForcedFundsReceived`. |
| `_isEOA(address)` | contracts/IPB_Heavy/IPBMax.sol:1418-1420 | EOA heuristic (`code.length == 0`); used to constrain `feeRecipient`. |
| `setFeeRecipient(address)` | contracts/IPB_Heavy/IPBMax.sol:405-419 | Requires EOA recipient; migrates `credits` between recipients. |
| `exec(uint8,bytes)` | contracts/IPB_Heavy/IPBMax.sol:376 | Global entrypoint; `nonReentrant notPaused onlyEOA` reduces external call surface to EOAs only. |

---

## Phase 2 — Class Checklist (External Dependency)

- Trust model of each dependency explicit; failure modes handled.
  - PASS — Native-only design; EOA-only withdraws; `feeRecipient` constrained to EOA; forced sends credited to `feeRecipient`.
- Oracle sources manipulable? Update frequency & min samples?
  - N/A — No oracles/AMMs/TWAPs in use.
- External calls sandboxed; return values checked; reverts handled.
  - PASS — `_pushNative` checks return bool and `_withdrawCredits` reverts on failure (1136-1150, 1382-1385); no other external calls.
- Malicious token behavior (777 hooks, deflationary, blacklists) handled.
  - N/A — No ERC20/777 integrations; all accounting internal or native.

---

## Phase 3 — Findings (This Class Only)

ID | Severity | File:Line | Short Title | Exploitability | Confidence
--- | --- | --- | --- | --- | ---
— | — | — | No external dependency findings | — | —

No FAIL items identified for this class.

Notes (non-fail, informational)
- EOA-only constraints: `setFeeRecipient` enforces EOA (405-419) and `exec`/withdrawals are restricted to EOAs. This intentionally removes smart wallet/multisig support and relayer integrations; operational trade-off, not a security fail in this class.
- Forced funds: `receive()` auto-credits `feeRecipient` (1388-1394). Attackers can spam small transfers to inflate credited balance and events, but they expend the gas and funds; no correctness impact.

---

## Phase 4 — Verification Plan (External Dependency)

- Static checks/tools
  - Slither: `low-level-calls`, `reentrancy-*` (sanity), `tx-origin` (context), `unchecked-send` (confirm not used).
  - Grep: `rg -n "\\.call\{|receive\(\)|_pushNative|_isEOA\(" contracts/IPB_Heavy/IPBMax.sol`.
- Dynamic tests (Foundry)
  - `test_Withdraw_RevertIfCallFails`: Simulate call failure (mock not applicable for EOAs; use a reverting contract and ensure onlyEOA protection blocks it).
  - `test_Receive_ForcesCredit`: Send POL directly to contract; assert `credits[feeRecipient]` increases and event emitted.
  - `test_SetFeeRecipient_MigratesCredits`: Fund old recipient credits; set new EOA; assert migration and EOA check.
- Assumptions to validate
  - EOA-only policy is deliberate; no requirement for multisig/AA wallets for withdrawals or fee recipient.
  - No future integrations with ERC20 or external protocols without adding explicit guards.

---

## Phase 5 — Confidence & False-Positive Control

- Confidence: 90%
  - Single external call site; robust CEI + revert on failure; native-only design minimizes dependency surface.
- False-positive review
  - Would change if withdrawals could target contracts or if new external calls were introduced before state updates.
- Mitigations in code
  - NonReentrant on entrypoints; CEI in withdrawals; no token integrations; transfers disabled eliminating receiver hooks.

---

## Out-of-Scope Hints

- Access control: `tx.origin`-based `onlyEOA` and unbounded fee setters (see SecReport2.md).
- Arithmetic: Outbid rounding allows <5% increases for tiny amounts (see SecReport4.md).
- Logic/state: Contract-owned genesis can be stuck due to EOA-only ops (see SecReport5.md).

---
