# Interplanetary Billboard (IPB) – Smart Contract Security Analysis

Repository file analyzed: `contracts/IPB_Heavy/IPBMax.sol`

Audit date: current
Solidity: `pragma solidity 0.8.28`

Disclaimer: This is a best‑effort security review based solely on the provided source. No deployment configuration, production logs, or on‑chain state were analyzed.


## Phase 1: Initial Reconnaissance

- Contract Purpose
  - ERC721‑style land parcels with disabled external transfers; lifecycle includes subdividing, merging, listing/selling, offers, rental proposals, and controlled metadata updates.
  - Uses native POL for payments (list buys, offers escrow, rental escrow, processing fees) and pull‑payment credits for withdrawals.
  - Design explicitly targets EOAs (EOA‑only interactions) and restricts transfers to internal flows.

- Assets Handled
  - Native POL via `msg.value` (escrow, fees, forced sends).
  - Non‑transferable ERC721 parcels internally managed by `_mint/_burn/_transfer` with public views (`ownerOf`, `balanceOf`, `tokenURI`).

- Critical Fund Movement
  - Inbound:
    - Listing buy: `_buyListed` takes `price` (lines `652-654`, `contracts/IPB_Heavy/IPBMax.sol:652`).
    - Offer escrow: `_makeOffer` takes `amount + offerCreationFeeNative` (lines `689-694`, `contracts/IPB_Heavy/IPBMax.sol:689`).
    - Rental escrow: `_proposeRent` takes `total` = `dailyRate * days` (line `705` approx, see block around `contracts/IPB_Heavy/IPBMax.sol:705`).
    - Subdivide/Merge fees: `_subdivideParcel`, `_mergeParcels` take `subdivideFeeNative` / `mergeFeeNative` if >0 (lines `496-499`, `560-563`).
    - Media update fee: `_requestMediaUpdate` requires exact `mediaUpdateFeeNative` (lines `972-975`).
    - Forced POL: `receive()` credits feeRecipient (lines `1389-1393`).
  - Outbound:
    - Pull‑payments only via `exec(op=15)` → `_withdrawCredits` → `_pushNative(to.call)` (lines `1127-1146` approx, see `contracts/IPB_Heavy/IPBMax.sol:1117` onward). External call target is caller EOA.

- Actors
  - Admin: can set fees, fee recipient, pause, durations, and rotate media update admin (e.g., lines `405-467`).
  - MediaUpdateAdmin: single EOA that approves/rejects metadata updates (lines `1056-1081`, `1087-1096`).
  - Users (EOAs only): interact through the single entrypoint `exec(op, data)` (lines `369-401`).

- Attack Surface (External/Public)
  - User ops: `exec(uint8 op, bytes data)` nonReentrant + EOA‑only (lines `362-401`).
  - Admin ops: `setFeeRecipient`, `setFees`, `setOfferCreationFee`, `setMediaUpdateAdmin`, `setMediaUpdateFee`, `setMinFee`, `setDurations`, `setPaused`, `transferAdmin` (lines `405-472`).
  - Media: `approveMediaUpdate`, `rejectMediaUpdate`, `cancelMediaUpdateRequest`, `expireMediaUpdate` (EOA‑only) (lines `1056-1096`, `1100-1118`, `1120-1133`).
  - Read‑only: `ownerOf`, `balanceOf`, `tokenURI`, `getParcel`, `getContentHash`, `supportsInterface`, `totalSupply`, `totalEscrowed`.
  - Receive POL: `receive()` (lines `1389-1393`).
  - All ERC721 external transfers/approvals are hard‑disabled (lines `1149-1154`).


## Phase 2: Systematic Vulnerability Analysis

### A. Reentrancy Vulnerabilities (Risk: 2/10)

- Protections
  - All user state‑changing actions route through `exec`, which is `nonReentrant` and `onlyEOA` (lines `362-401`, `59-64`, `55`).
  - Media admin endpoints are also `nonReentrant` (lines `1056`, `1087`, `1118`, `1135`).
  - External calls occur only in `_pushNative` via `to.call{value: amount}("")` (lines `1382-1385`). Callable target is the EOA caller of `exec(op=15)`, so reentrancy is blocked by:
    - `nonReentrant` on `exec`.
    - `onlyEOA` ensures recipient is an account with no code (no fallback to reenter).
  - Pull‑payment pattern ensures credits are deducted before external call (CEI in `_withdrawCredits`, see lines ~`1119-1146`).

- Cross‑function Reentrancy
  - No other external calls to untrusted contracts. `receive()` does not call out (lines `1389-1393`).

- Finding: No practical reentrancy vector identified.
  - Recommendation: None required. Optional: use OpenZeppelin ReentrancyGuard for standard patterning.

### B. Access Control & Privilege Escalation (Risk: 6/10)

- Access Patterns
  - `onlyAdmin` for sensitive setters (lines `405-467`).
  - `onlyEOA` blocks contract wallets on `exec` and media ops (lines `55`, `362-401`, `1056`, `1087`, `1118`, `1135`).
  - `mediaUpdateAdmin` can be set to any address (EOA recommended by runtime checks at call time) (lines `440-444`, enforced by `onlyEOA` at usage).

- Findings
  - Centralization risk: Admin can confiscate value by setting fees arbitrarily high.
    - `setMinFee()` allows unconstrained `minFeeNative` (lines `454-456`).
    - `setFees()` allows arbitrary `saleFeeBps` and `rentFeeBps` (lines `420-425`).
    - `_calculateFinalFee()` enforces `fee >= minFeeNative` up to `amount` (lines `1229-1235`). Applied in:
      - `_buyListed` (line `650`), `_acceptOffer` (line `759`), `_acceptRentProposal` (line `888`).
    - Business impact: Admin compromise can route most or all sale/rent proceeds to `feeRecipient` (which admin can also change at will via `setFeeRecipient`, lines `405-418`).
    - Severity: High from governance/centralization perspective; Critical if admin key is at risk.
  - EOA‑only gating via `tx.origin`
    - `onlyEOA` check (line `55`) prevents multisigs, smart wallets (EIP‑4337), and relayers from all user and media‑admin flows.
    - Business impact: Operational fragility; inability to use safer multisig for `mediaUpdateAdmin`; incompatibility with smart accounts; UX constraints.
    - Severity: Medium security design concern; high operational risk if migration to multisig is desired.

- Recommendations
  - Add caps and timelocks on fee setters; require multi‑sig governance for critical config.
  - Replace `onlyEOA` with allowlist/roles or explicit EIP‑1271 checks for smart wallets; or allow multisigs for admin roles at minimum.

### C. Integer Arithmetic Issues (Risk: 3/10)

- Solidity 0.8+ checked math prevents over/underflow by default.
- Fee math `_calculateFinalFee` (lines `1229-1235`) is safe at configured bounds; division rounding down is acceptable.
- Potentially large durations are admin‑configurable; `_list` uses `uint64(block.timestamp) + duration` (line `612`). If `duration` is set too high by admin, addition in `uint64` domain will revert on overflow. This is safe‑by‑revert but could DoS listings until reconfigured.
- Rental expiry overflow is explicitly guarded in both propose and accept flows (lines `716-721`, `883-886`).

- Recommendations
  - Add sane upper bounds for `maxListDuration` and `maxRentDays` on setters (lines `459-463`).
  - Document revert‑on‑overflow behavior.

### D. Logic Flaws & State Manipulation (Risk: 4/10)

- State Transitions
  - Listings auto‑clear if expired (lines `1238-1245`), called in multiple flows (`_buyListed` line `636`, `_makeOffer` line `673`, merge loop `551`).
  - Offers/rent proposals correctly refund to credits and update escrow totals before overwrite/deletion (offers: lines `685-688`, `766-768`; rent: lines `727-737`, `900-903`).

- Media Update Persistent Lock
  - `_requestMediaUpdate` sets a 5‑minute persistent `assetLocks[tokenId]` that blocks other ops (lines `1005-1019`, checked via `assetLocks[tokenId].holder != address(0)` at line `1003` and by `withLock()`, line `66`).
  - Expiration requires someone to call `expireMediaUpdate` (lines `1135-1146`). It’s EOA‑only but not admin‑restricted, so any EOA can unblock after expiry.
  - Risk: Short‑term self‑DoS by owner/tenant for up to 5 minutes; not externally weaponizable.

- EOA‑Only as Anti‑Pattern
  - `onlyEOA` may unintentionally block future governance changes (e.g., moving `mediaUpdateAdmin` to a multisig will break approvals due to `onlyEOA` at line `1056`).

- Recommendations
  - Consider auto‑clearing expired media locks at read points or allow owner/admin to override immediately after expiry to reduce friction.
  - Revisit `onlyEOA`’s necessity; provide controlled support for multisigs.

### E. External Dependency Risks (Risk: 2/10)

- No external protocol dependencies; no price oracles; no token approvals.
- The sole external call is `_pushNative` sending POL to EOA callers (lines `1382-1385`).
- Trust Assumptions
  - Admin role integrity is the main dependency; feeRecipient must be EOA (lines `405-418`).

- Recommendations
  - Use multi‑sig and on‑chain timelocks for all admin setters; publish configuration changes via events already present.

### F. Economic/MEV Attacks (Risk: 4/10)

- Front‑running Considerations
  - `exec` requires `deadline` across time‑sensitive flows (buy, offer, rent) which limits timing attacks (e.g., `_buyListed` line `635`; `_makeOffer` line `670`; `_proposeRent` line `669`; `_acceptOffer` line `740`; `_acceptRentProposal` line `908`).
  - `withLock(token)` prevents two conflicting ops from succeeding on the same token in the same block (lines `66-70`).

- Listing Price vs Offer Acceptance Races
  - If a parcel is listed, a third party can attempt to buy at list price while the owner attempts to accept a (possibly higher) offer. Only one succeeds due to token lock, but MEV bots might still compete to capture the listing price path. This is an expected market dynamic, not a bug; maxPrice/deadline reduce risk.

- Fee Configuration Exploits
  - Raising `minFeeNative` or bps close to settlement can capture value; this is a governance/centralization risk (not a technical bug) and should be mitigated by timelocks and multi‑sig.

- Recommendations
  - Consider grace delays/timelock for fee changes to reduce last‑minute fee sniping.
  - Emit explicit configuration‑change events (already present) and encourage off‑chain monitoring.


## Phase 3: Critical Fund Loss Scenarios

1) Most Likely Attack Vector: Admin Fee Capture
- Steps
  - Compromised admin calls `setMinFee` with a very high amount (lines `454-456`) and/or `setFees` with high bps (lines `420-425`).
  - Optionally, `setFeeRecipient` to attacker EOA (lines `405-418`).
  - Users proceed with sales/rents; `_calculateFinalFee` (lines `1229-1235`) redirects most/all proceeds to feeRecipient in:
    - `_buyListed` (line `650`), `_acceptOffer` (line `759`), `_acceptRentProposal` (line `888`).
- Impact: High; potentially all ongoing settlements can be skimmed up to 100% of proceeds.
- Why it works: Unbounded admin authority over fee parameters; fee capped only by `amount`.
- Mitigation: Governance hardening (timelock, multi‑sig, caps), public change delays.

2) Highest Impact Scenario: Admin Key Compromise + FeeRecipient Rotation
- Steps
  - Attacker rotates `feeRecipient` to their EOA (lines `405-418`), migrates existing credits from old recipient to new.
  - Raises `minFeeNative` / fee bps to maximal values.
  - Encourages/executes low‑effort trades/rents to accumulate credits, then withdraws (via `exec(op=15)` by attacker EOA).
- Impact: Catastrophic fund diversion; all future economic activity is siphoned.
- Complexity: Low; on‑chain methods straightforward.
- Detection: Easy on‑chain; prevention requires pre‑committed governance delays.

3) Stealth Attacks
- Gradual fee ratcheting to slowly siphon value over time, less noticeable than immediate spikes.
- Long‑term value extraction via small‑but‑nonzero `minFeeNative` on frequent low‑value settlements.
- Note: No hidden external calls or flash‑loan style exploits observed.


## Phase 4: Verification & Confidence Assessment

- Top Findings Re‑check
  - Admin fee capture pathways verified at:
    - Setters (lines `420-456`), computation (lines `1229-1235`), usage (lines `650`, `759`, `888`).
    - `feeRecipient` rotation confirmed (lines `405-418`).
  - Reentrancy analysis: External calls only in `withdrawCredits` to EOAs while under `nonReentrant` – safe.
  - State transitions around listing/offer/rent updated with escrow accounting – consistent.

- Confidence Ratings
  - Admin fee capture/centralization: 95% (direct read of code; straightforward impact).
  - Reentrancy: 90% (pattern is clear; only EOA outbound call; no other external calls).
  - Integer overflow checks: 85% (0.8+ checks and explicit guards present; recommend bounds on admin‑set durations).
  - Media lock DoS: 85% (mechanics clear; impact limited to short self‑DoS).

- False Positive Check / Assumptions
  - Assumed POL chain semantics; EOAs have no code so cannot reenter on `_pushNative`.
  - Assumed governance is intended to be centralized; flagged as a risk rather than a bug.
  - If an off‑chain policy restricts admin behavior via timelock/multisig, centralization risk is partly mitigated; however, contract code currently lacks on‑chain enforcement.


## Phase 5: Synthesis & Prioritization

- Executive Summary
  - Vulnerabilities found: 0 critical technical bugs; 1 critical‑impact governance risk; several medium/low operational risks.
  - Estimated funds at risk: High if admin key is compromised (fee capture + feeRecipient rotation).
  - Most critical issue: Unbounded admin fee control allowing confiscation of proceeds.
  - Overall Security Rating: B (robust CEI, tight accounting, minimal external calls; governance centralization is the primary risk).

- Prioritized Fix List
  - CRITICAL (Fix immediately)
    - Add on‑chain governance constraints to fee setters:
      - Timelock delay for `setMinFee`, `setFees`, `setOfferCreationFee`, and `setFeeRecipient`.
      - Reasonable upper bounds (caps) on `minFeeNative` and fee bps.
      - Require a multi‑sig for all admin functions.
  - HIGH (Before mainnet)
    - Revisit `onlyEOA` (line `55`):
      - Allow EIP‑1271 smart‑wallets/multisigs (especially for `mediaUpdateAdmin` flows).
      - Document `onlyEOA` UX impacts; consider role‑based allowlist instead.
    - Bound `maxListDuration` and `maxRentDays` in `setDurations` to conservative maxima.
  - MEDIUM
    - Auto‑clear expired media locks to reduce user friction (check lock expiry at operation start, not just holder presence).
    - Add more granular events for fee changes with rationale to improve monitoring.
  - LOW/INFO
    - Consider replacing custom `nonReentrant` with a standard library for consistency.
    - Clarify comments (e.g., `MAX_PRICE_NATIVE` comment vs value).


## Appendix: Evidence Snippets (Key Lines)

- EOA‑only restriction
  - `contracts/IPB_Heavy/IPBMax.sol:55`
    ```solidity
    modifier onlyEOA() { if (msg.sender != tx.origin) revert EOAOnly(); _; }
    ```

- Admin setters and fee computation
  - `contracts/IPB_Heavy/IPBMax.sol:420-425`
    ```solidity
    function setFees(uint16 _saleFeeBps, uint16 _rentFeeBps, uint256 _subdivideFeeNative, uint256 _mergeFeeNative) external onlyAdmin {
        saleFeeBps = _saleFeeBps;
        rentFeeBps = _rentFeeBps;
        subdivideFeeNative = _subdivideFeeNative;
        mergeFeeNative = _mergeFeeNative;
    }
    ```
  - `contracts/IPB_Heavy/IPBMax.sol:454-456`
    ```solidity
    function setMinFee(uint256 _minFeeNative) external onlyAdmin {
        minFeeNative = _minFeeNative;
    }
    ```
  - `contracts/IPB_Heavy/IPBMax.sol:1229-1235`
    ```solidity
    function _calculateFinalFee(uint256 amount, uint16 bps) internal view returns (uint256) {
        uint256 calculatedFee = (amount * bps) / 10_000;
        uint256 fee = calculatedFee > minFeeNative ? calculatedFee : minFeeNative;
        if (fee > amount) { fee = amount; }
        return fee;
    }
    ```
  - Fee usage in settlement paths
    - Buy listed: `contracts/IPB_Heavy/IPBMax.sol:650-657`
    - Accept offer: `contracts/IPB_Heavy/IPBMax.sol:758-764`
    - Accept rent: `contracts/IPB_Heavy/IPBMax.sol:888-893`

- Withdraw credits (CEI + EOA outbound call)
  - `contracts/IPB_Heavy/IPBMax.sol:1125-1146` (approx)
    ```solidity
    credits[msg.sender] = bal - amount;
    emit CreditsWithdrawn(msg.sender, amount);
    bool success = _pushNative(msg.sender, amount);
    if (!success) { revert NativeTransferFail(); }
    ```

- Media update locks
  - Create & lock: `contracts/IPB_Heavy/IPBMax.sol:1005-1019`
  - Expire: `contracts/IPB_Heavy/IPBMax.sol:1135-1146`


---

If you want, I can:
- Implement timelocked fee setters with bounded caps.
- Add auto‑clear logic for expired media locks.
- Replace `onlyEOA` with smart‑wallet aware checks (EIP‑1271) and/or role‑based allowances.
