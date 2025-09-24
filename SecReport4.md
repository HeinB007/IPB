# IPBMax.sol — Arithmetic Audit (Single-Class)

- Target class: arithmetic (SWC-101/102)
- Chain: Polygon PoS (native POL)
- solc: 0.8.28
- Proxy pattern: none
- Tokens: Internal ERC721-like ownership; pull-payments via `credits`; native POL
- Assumptions: No external math libraries; all user ops go through `exec`.

---

## Phase 1 — Class-Specific Recon

| Artifact | File:Line(s) | Why relevant |
|---|---|---|
| `MAX_PRICE_NATIVE = 5_000_000e18 // 1 Million POL` | contracts/IPB_Heavy/IPBMax.sol:93 | Value/comment mismatch can affect economic bounds. |
| Fee math `_calculateFinalFee` | contracts/IPB_Heavy/IPBMax.sol:1229-1235 | Percent math and min-fee floor; rounding behavior. |
| Offer outbid threshold | contracts/IPB_Heavy/IPBMax.sol:682-683 | `(cur.amount*105)/100` rounding; may allow <5% raise. |
| Rent outbid threshold | contracts/IPB_Heavy/IPBMax.sol:807-808 | `(rp.totalAmount*105)/100` rounding; same issue. |
| Listing expiry math | contracts/IPB_Heavy/IPBMax.sol:612 | `uint64(block.timestamp)+duration`; overflow checks by type. |
| Rental expiry math | contracts/IPB_Heavy/IPBMax.sol:880-885 | `daysCount*1 days` and uint64 cast; explicit overflow guards. |
| TokenId overflow guards | contracts/IPB_Heavy/IPBMax.sol:519-520, 581-583 | Prevent `nextTokenId` wrap and batch mint overflow. |
| Geometry math (merge/subdivide) | contracts/IPB_Heavy/IPBMax.sol:522-531, 584-585, 1349-1355 | Shifts/additions kept within bounds; power-of-two checks. |

---

## Phase 2 — Class Checklist (Arithmetic)

- Solidity ≥0.8 overflow/underflow reliance ok? Any unchecked blocks justified?
  - PASS — 0.8.28 checked arithmetic; `unchecked` only for bounded loop increments over 4 items.
- Division rounding, truncation, percent math ordering safe?
  - FAIL — Outbid thresholds use floor division, enabling equal-or-lower-than-5% raises for small amounts due to truncation (contracts/IPB_Heavy/IPBMax.sol:682-683, 807-808).
- Price/Q64.96 fixed-point math safe; precision loss bounded?
  - PASS — No fixed-point libraries; simple integer math; fee rounding down acceptable; min-fee floor applied.
- Accumulators & index math: monotonicity and bounds checked?
  - PASS — `nextTokenId` and totals have wrap guards; loop counters bounded.
- Fee-on-transfer/rebasing token math uses actual deltas?
  - N/A — Native POL only; no ERC20 accounting.

---

## Phase 3 — Findings (This Class Only)

ID | Severity | File:Line | Short Title | Exploitability | Confidence
--- | --- | --- | --- | --- | ---
AR-01 | Medium | 682-683, 807-808 | Outbid thresholds allow <5% raise due to floor division | Public (grief/fairness) | High
AR-02 | Info | 93 | MAX_PRICE_NATIVE comment/value mismatch | Config/ops | Medium

Detailed items

AR-01 — Outbid thresholds allow <5% raise due to floor division (Medium)
- Code refs:
  - contracts/IPB_Heavy/IPBMax.sol:682-683
    `uint256 minNext = (uint256(cur.amount) * 105) / 100; if (amount < minNext) revert OfferTooLow();`
  - contracts/IPB_Heavy/IPBMax.sol:807-808
    `uint256 minNext = (uint256(rp.totalAmount) * 105) / 100; if (total < minNext) revert RentTooLow();`
- Why exploitable: Integer division truncates toward zero, so for small values `floor(old*1.05)` can equal `old`. An attacker can “outbid” with the same amount (or less than a true 5% increase), defeating intended minimum raise and enabling grief/oscillation in low-value scenarios.
- Exploit path:
  1) Existing offer/rent proposal at very low amount (e.g., 1 wei).
  2) New bidder/proposer submits exactly the same amount; `minNext` computes to the same value due to floor division and passes the check.
  3) Previous bid/proposal is refunded; new one takes its place without a true 5% improvement.
- Technical impact: Bid ladder fairness degraded; potential griefing with repeated replacements at negligible improvement; increased churn and event noise.
- Business impact: Poor market UX; possible perception of manipulation in thin markets.
- PoC sketch (Foundry):
  - Arrange offer amount `a=1` wei; compute `minNext=(a*105)/100==1`; submit a new offer with `amount=1` and observe acceptance.
- Remediation (concrete):
  - Round up the threshold to enforce strict 5%:
    `minNext = (oldAmount * 105 + 99) / 100;` (or `(oldAmount * 105 + 100 - 1)/100`).
  - Alternatively require `amount * 100 >= oldAmount * 105` to avoid division altogether (watch for overflow; 256-bit safe under current caps).
- Residual risk & trade-offs: Rounding-up slightly increases required raise for certain values; acceptable to preserve the intended policy.
- Tags: SWC-101, CWE-682 (Incorrect Calculation)

AR-02 — MAX_PRICE_NATIVE comment/value mismatch (Info)
- Code ref: contracts/IPB_Heavy/IPBMax.sol:93 — `5_000_000e18` with comment “1 Million POL”.
- Why it matters: Off-by-constant documentation can mislead ops/clients about acceptable price ranges, leading to UX or monitoring misconfigurations.
- Remediation: Align the comment with the value, or adjust the constant to match the stated intent.
- Residual risk: None at runtime; informational.
- Tags: CWE-1057 (Documentation Issues)

---

## Phase 4 — Verification Plan (Arithmetic)

- Static checks/tools
  - Slither: `divide-before-multiply` (N/A), `incorrect-shift` (N/A), custom grep for outbid math.
  - Grep: `rg -n "\\* 105\\) / 100|/ 100\\)" contracts/IPB_Heavy/IPBMax.sol` to catch percent thresholds.
- Dynamic tests (Foundry)
  - `test_OutbidRounding_AllowsEqual`: Prior amount `a=1`, assert equal amount passes; then fix to rounding-up and assert now reverts.
  - `test_RentOutbidRounding`: Same for rent proposals.
  - `test_FeeRounding_Bounds`: Confirm `_calculateFinalFee` never exceeds `amount` and respects min-fee floor.
- Assumptions to validate
  - Intended policy is a strict 5% minimum raise, not “approximate ≥5%”.
  - Comment/value for MAX_PRICE_NATIVE is clarified with the product team.

---

## Phase 5 — Confidence & False-Positive Control

- Confidence
  - AR-01: 95% — Deterministic property of integer division; preconditions easily satisfiable at low amounts.
  - AR-02: 70% — Based on documentation mismatch; runtime effect is none but operationally relevant.
- False-positive review
  - AR-01 invalidated only if equal-value replacement is an explicit design choice; otherwise fix recommended.
  - AR-02 invalidated if comment is correct and constant is intentionally 5 million.
- Mitigations in code
  - Type safety in 0.8.x; explicit caps and guards reduce other arithmetic risks.

---
