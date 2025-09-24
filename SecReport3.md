# IPBMax.sol — Reentrancy Audit (Single-Class)

- Target class: reentrancy (SWC-107)
- Chain: Polygon PoS (native POL)
- solc: 0.8.28
- Proxy pattern: none
- Tokens: Internal ERC721-like ownership; transfers disabled; pull-payments via `credits`
- Assumptions: All user flows go through `exec`; onlyEOA policy remains as coded.

---

## Phase 1 — Class-Specific Recon

| Artifact | File:Line(s) | Why it’s relevant |
|---|---|---|
| `nonReentrant` mutex (`_locked`) | contracts/IPB_Heavy/IPBMax.sol:58-64 | Global reentrancy guard across external entrypoints. |
| `exec(uint8,bytes)` | contracts/IPB_Heavy/IPBMax.sol:376 | Sole state-changing entry for user ops; `nonReentrant onlyEOA notPaused`. |
| `withLock` + `assetLocks`/`userActiveOp` | contracts/IPB_Heavy/IPBMax.sol:66-70,178-186 | Concurrency locks to prevent self-conflict; secondary guard. |
| External call site: `_pushNative` | contracts/IPB_Heavy/IPBMax.sol:1382-1385 | Uses `to.call{value: amount}("")`; only used by withdrawals. |
| `_withdrawCredits` (calls `_pushNative`) | contracts/IPB_Heavy/IPBMax.sol:1136-1150 | Deducts credits (effects) before interaction; executed inside `exec` (nonReentrant, onlyEOA). |
| Marketplace ops (`_buyListed`, `_acceptOffer`, `_acceptRentProposal`) | contracts/IPB_Heavy/IPBMax.sol:634-666,862-906 | No external calls; funds accounted via `credits`. |
| `receive()` | contracts/IPB_Heavy/IPBMax.sol:1388-1394 | Accepts forced POL; no external calls out; credits `feeRecipient`. |
| ERC721 transfer/approvals disabled | contracts/IPB_Heavy/IPBMax.sol:1151-1158 | No safe-transfer hooks; reduces callback surface. |
| Tokens with hooks (777/1155/721 receivers) | N/A | Not used; reduces callback vectors. |

---

## Phase 2 — Class Checklist (Reentrancy)

- CEI pattern before external effects? PASS
  - `_withdrawCredits` updates state then performs the external call; revert on failure restores state (1136-1150, 1382-1385).
- Any external calls before state updates or balance changes? PASS
  - Only `_pushNative` exists and is called after credit deduction within `nonReentrant` context.
- Cross-function reentrancy paths (A writes → B external call → A reenters)? PASS
  - No external call sites in A/B user flows; `exec` is `nonReentrant` (376, 58-64).
- ERC-777 hooks / ERC-1155/721 receiver hooks guarded? N/A
  - No such tokens used; ERC721 transfers disabled (1151-1158).
- Pull vs push payments; guards consistently applied? PASS
  - Pull-payments via `credits`; only withdrawal pushes and is guarded (1136-1150).
- Reentrancy via selfdestruct/receive/fallback? PASS
  - `receive()` has no external calls; only credits feeRecipient (1388-1394).
- Interactions with upgrade hooks or proxy admin reenterable? N/A
  - No proxy/upgrade hooks in-contract.
- View/pure reentrancy via call-forwarding (rare)? N/A
- Tokens with callbacks (777) or fee-on-transfer change accounting? N/A
- Net-out invariants (post-call) verified? PASS
  - Withdrawal reverts on failed send; escrow→credits moves have no external effects.

---

## Phase 3 — Findings (This Class Only)

ID | Severity | File:Line | Short Title | Exploitability | Confidence
--- | --- | --- | --- | --- | ---
— | — | — | No reentrancy findings | — | —

No FAIL items identified for reentrancy.

---

## Phase 4 — Verification Plan (Reentrancy)

- Static checks/tools
  - Slither: `reentrancy-vulnerabilities`, `reentrancy-benign`, `calls-loop`, `solc-version`.
  - Grep: `rg -n "\.call\{|_pushNative|nonReentrant|receive\(\)" contracts/IPB_Heavy/IPBMax.sol`.
- Dynamic tests (Foundry)
  - `test_ReentrantWithdrawBlocked`: Attempt withdrawal to a contract and reenter via fallback; expect revert due to `onlyEOA` on `exec` and inability to trigger from contract.
  - `test_WithdrawCEI`: On withdrawal failure (mocked via reverter), assert state reverts and credits unchanged.
  - `test_NoExternalCallsInOps`: Fuzz ops 3/5/6/8/9/11/12 to assert no `log` of external calls other than final withdrawal path.
  - `invariant_NoNestedExec`: Ensure `_locked` never toggles within the same tx causing nested `exec` calls.
- Assumptions to validate
  - Credits only withdrawable by EOAs (per current policy) so `_pushNative` target remains non-contract.
  - No future addition of external calls in ops without CEI and `nonReentrant`.

---

## Phase 5 — Confidence & False-Positive Control

- Confidence: 90%
  - Single external call site, guarded and EOA-only; no other interactions. Remaining uncertainty is around future changes or policy shifts.
- False-positive review
  - Would be invalidated only if withdrawal could target contracts or if new external calls were introduced pre-state-update.
- In-code mitigations that reduce risk
  - Global `nonReentrant` on `exec`; pull-payment accounting; disabled ERC721 transfers; EOA-only gating for external state-changing functions.

---

## Out-of-Scope Hints

- Access control: `tx.origin`-based `onlyEOA` reduces composability and multisig support.
- Economic: Admin can set high fees; consider caps/timelock.

---
