# IPBMax.sol — Economic/MEV Audit (Single-Class)

- Target class: economic_mev
- Chain: Polygon PoS (native POL)
- solc: 0.8.28
- Proxy pattern: none
- Tokens: None (native POL only); internal ERC721-like ownership
- Assumptions: Users interact directly; no private mempool. Market design allows outbids with 5% step-up.

---

## Phase 1 — Class-Specific Recon

| Artifact | File:Line(s) | Why relevant |
|---|---|---|
| `_list/_buyListed` | contracts/IPB_Heavy/IPBMax.sol:600-666 | Listing purchase uses `maxPrice` and `deadline`; prevents last-minute price hiking and mempool slippage. |
| `_makeOffer/_acceptOffer` | contracts/IPB_Heavy/IPBMax.sol:669-744 | Offers are escrowed; min 5% outbid rule; seller accepts known fixed amount; not slippage-prone. |
| `_proposeRent/_acceptRentProposal` | contracts/IPB_Heavy/IPBMax.sol:746-906 | Rent proposals escrowed with 5% outbid rule; owner accepts fixed total; deadlines used. |
| `withLock` concurrency guard | contracts/IPB_Heavy/IPBMax.sol:66-70 | Prevents same-block/two-tx races for the same parcel (e.g., double-buy, cancel vs buy). |
| `deadline` usage across ops | contracts/IPB_Heavy/IPBMax.sol:600-606, 634-636, 669-671, 734-736, 746-749, 862-864 | Bounds mempool delay/MEV risk windows. |
| Pull payments via `credits` | contracts/IPB_Heavy/IPBMax.sol:162-167, 1136-1150 | No immediate external token transfers in trading paths; reduces callback/MEV surfaces. |
| `receive()` forced funds | contracts/IPB_Heavy/IPBMax.sol:1388-1394 | Accepts unsolicited funds; no impact on price discovery. |

---

## Phase 2 — Class Checklist (Economic/MEV)

- Predictable increments/auction rules → griefing/frontrun?
  - PASS — Open outbid rules can be mempool-front-run by design; bounded by 5% min increase and escrow accounting; no value extraction from victims beyond intended fee/escrow flow.
- Sandwichable state updates around AMM reads/writes?
  - N/A — No AMM/oracle reads; prices are on-chain set values.
- Flash-loanable constraints; single-block price reads; lack of TWAPs.
  - N/A — No external price reliance; no loan-sensitive invariants.
- Slippage bounds, minOut, deadline usage.
  - PASS — `_buyListed` enforces `maxPrice` and `deadline` (634-636, 642-647); other accept paths use fixed consideration and deadlines for liveness.
- Unbounded arbitrage capture.
  - N/A — No AMM interactions; fixed-price mechanics.

---

## Phase 3 — Findings (This Class Only)

ID | Severity | File:Line | Short Title | Exploitability | Confidence
--- | --- | --- | --- | --- | ---
— | — | — | No economic/MEV findings | — | —

No FAIL items identified for this class.

Notes (non-fail, protocol design):
- Open outbid can be mempool-front-run; this is expected in open-bid systems. If reduced sniping is desired, consider commit–reveal for offers/proposals or minimum time-on-top windows. This is a product trade-off rather than a security flaw.
- The `withLock` guard substantially reduces double-spend or same-block race MEV on the same parcel.

---

## Phase 4 — Verification Plan (Economic/MEV)

- Static checks/tools
  - Slither: no specific MEV pass; rely on `calls`, `reentrancy-*` sanity checks.
  - Grep: `rg -n "deadline|maxPrice|withLock\(" contracts/IPB_Heavy/IPBMax.sol`.
- Dynamic tests (Foundry)
  - `test_BuyListed_SlippageProtected`: Set `maxPrice < listPrice` mid-mempool; assert revert `PriceTooHigh()`.
  - `test_Outbid_Frontrun_DoesNotDrain`: Two offers racing; assert escrow/accounting outcomes are correct and no third-party drains.
  - `test_WithLock_PreventsDoubleBuy`: Concurrent buys revert due to asset lock.
- Assumptions to validate
  - 5% step-up is acceptable in thin markets; no need for commit–reveal.
  - Deadlines used by clients are short enough to limit mempool risk.

---

## Phase 5 — Confidence & False-Positive Control

- Confidence: 85%
  - Determined by code structure (fixed-price paths, deadlines, locks). Residual risk is market design (not a code exploit).
- False-positive review
  - Would change if new external price reads/AMM interactions were added.
- Mitigations in code
  - Concurrency locks, deadlines, CEI and pull payments minimize exploitable MEV.

---

## Out-of-Scope Hints

- Arithmetic: Outbid rounding allows <5% raises at tiny amounts (see SecReport4.md).
- Access control: Fee setter centralization (see SecReport2.md).
- Logic/state: Contract-owned genesis stuck risk (see SecReport5.md).

---
