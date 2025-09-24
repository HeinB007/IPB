# IPBMax.sol — Signature/Auth (EIP‑712/permit) Audit (Single-Class)

- Target class: signature_auth (EIP-712/permit)
- Chain: Polygon PoS (native POL)
- solc: 0.8.28
- Proxy pattern: none
- Tokens: No ERC20/permit; native POL only
- Assumptions: No meta-transactions/relayers expected; no off-chain signatures consumed on-chain.

---

## Phase 1 — Class-Specific Recon

| Artifact | File:Line(s) | Why relevant |
|---|---|---|
| `onlyEOA` (uses `tx.origin`) | contracts/IPB_Heavy/IPBMax.sol:55 | Prevents contract callers; impacts meta-tx/signature relaying.
| `exec(uint8,bytes)` | contracts/IPB_Heavy/IPBMax.sol:376 | Sole state-changing entry; subject to `onlyEOA` (no relayer support).
| Errors `EOAOnly()` | contracts/IPB_Heavy/IPBMax.sol:41 | Raised by `onlyEOA` modifier; affects signature-based flows.
| Absence of EIP-712/permit utilities | N/A | No `ecrecover`, `DOMAIN_SEPARATOR`, `nonces`, or `permit` found in codebase scan.

---

## Phase 2 — Class Checklist (Signature/Auth)

- EIP-712 domain separator correctness; chainId forks safe.
  - N/A — No EIP-712 present; no `DOMAIN_SEPARATOR` or typed-data hashing implemented.
- Nonce management & replay protection (cross-chain, cross-domain).
  - N/A — No signature-based authorizations in use; no nonces.
- permit races with approve; deadline, spender, value checks.
  - N/A — No ERC20/permit or approvals; transfers disabled for ERC721.

---

## Phase 3 — Findings (This Class Only)

ID | Severity | File:Line | Short Title | Exploitability | Confidence
--- | --- | --- | --- | --- | ---
SA-01 | Info | 55, 376, 41 | No EIP-712/meta-tx; `onlyEOA` blocks relayers | UX/Integration | High

Detailed items

SA-01 — No EIP-712/meta-tx; `onlyEOA` blocks relayers (Info)
- Code refs: `onlyEOA` (contracts/IPB_Heavy/IPBMax.sol:55), `exec` (376), `EOAOnly` (41).
- Why it matters: The contract cannot accept off-chain signed authorizations via a relayer (no EIP-712), and `onlyEOA` explicitly blocks contract callers. This precludes gasless UX and multisig/AA wallet relays.
- Impact: Functional limitation (not a security bug); affects wallets/integrations expecting permit/meta-tx patterns.
- Remediation (if desired):
  - Add an EIP-712 typed data flow (domain separator; `nonces` per signer; `ecrecover` verification) for specific actions and remove `onlyEOA` on those paths, keeping `nonReentrant` and CEI.
  - Alternatively, introduce a trusted relayer allowlist and purpose-built meta-tx executor.
- Residual risk: Broadening caller surface requires thorough reentrancy and access review; current design intentionally avoids this.
- Tags: EIP-712, CWE-287 (Authn), SWC-115 (tx.origin) context

---

## Phase 4 — Verification Plan (This Class)

- Static checks/tools:
  - Grep: `rg -n "ecrecover|DOMAIN_SEPARATOR|EIP-712|EIP712|permit|nonces\b|v,?\s*r,?\s*s"` (none expected).
  - Slither: `tx-origin` (contextual), `low-level-calls` (not signature-related but sanity).
- Dynamic tests:
  - N/A — No signature paths to exercise. If adding EIP-712, include tests for domain separator, nonce replay, deadline expiry, and signer mismatch.
- Assumptions to validate:
  - Product explicitly does not require meta-transactions.
  - No expectation of ERC20-style permits in future without code changes.

---

## Phase 5 — Confidence & False-Positive Control

- Confidence: 95% — Codebase contains no signature-based auth; `onlyEOA` confirms relayers are intentionally blocked.
- False-positive review: Would change only if signatures are implemented elsewhere (not found) or enabled in deployment scripts (not applicable).
- Mitigations in code: `nonReentrant` and CEI patterns are present if signature-based flows are added later.

---
