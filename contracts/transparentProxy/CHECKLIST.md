Comprehensive Checklists for Transparent Proxy Deployments

Use this as a preflight before each deployment or upgrade. It covers the proxy, implementation, governance/ops, testing, and monitoring.

Proxy Contract Checklist
- EIP-1967 slots
  - Implementation slot: 0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc
  - Admin slot:           0xb53127684a568b3173ae13b9f8a6016e243e63b6e8ee1178d6a717850b5d6103
- Admin separation
  - Admin is a dedicated contract (`ProxyAdmin` or `TimelockedProxyAdmin`), not an EOA
  - Admin cannot reach implementation via fallback (admin-only functions: admin, implementation, changeAdmin, upgradeTo, upgradeToAndCall)
  - Explicitly verify: admin cannot call any implementation function through proxy
  - Emissions: Upgraded(implementation), AdminChanged(prev, next)
- Admin ownership
  - ProxyAdmin uses Ownable2Step; confirm pending/accept flow
  - Ownership held by a hardware-wallet multi-sig in production
  - Admin address documented and monitored
- Operational controls
  - Optional timelock: `TimelockedProxyAdmin` queue/execute with >=48h delay
  - Rollback path: previous implementation kept and verified
  - Upgrade calldata prepared with reinitializer for new versions, if needed

Implementation Contract Checklist
- Initialization
  - No constructor state changes; constructor locks/disable initializers
  - initialize() guarded: can run only once (v1)
  - reinitializer(V) guarded: can run only once per version
- Storage layout
  - Use ERC-7201 namespaced storage for new modules
  - Never reorder/rename existing fields; only append fields in new versions
  - Avoid storage collisions between modules and libraries
- Roles & controls
  - Admin vs Guardian separation (guardian can pause, cannot unpause)
  - Withdraw/exit paths never blocked by pause
  - Optional 2-step admin transfer in implementation state
- Safety
  - No selfdestruct
  - No untrusted delegatecall
  - Reentrancy considered for external value transfers (use nonReentrant where needed)
  - If blacklisting exists: blacklisted users can still withdraw (cannot be trapped)
  - Runtime checks on critical config (e.g., basis points limits)

Access Control & Governance Checklist
- Admin key management
  - Gnosis Safe multi-sig (min 4-of-7 / 6-of-11) with HSM/Hardware wallets
  - Signers geographically/org diverse; documented rotation procedure
- Timelock governance (recommended)
  - Min 48 hours delay
  - Proposers and executors separated
  - Veto/cancel path documented
- Guardian separation
  - Guardian is independent address/multi-sig
  - Guardian can only pause; admin required to unpause
 - Ownership posture
   - ProxyAdmin ownership transferred to timelock/multisig post-deploy
   - All roles observe least privilege (principle of least privilege)

Security Checklist
- Code safety
  - No constructors with state; implementation locked
  - Initialization guards present
  - No storage collisions (manual review + automated tooling when available)
  - No selfdestruct, no delegatecall to user-provided addresses
- Upgrade safety
  - New implementation deployed and verified
  - Upgrade sim on fork completed (including initializer execution)
  - Rollback tested or documented
- Monitoring
  - Track Upgraded/AdminChanged events
  - Track EIP-1967 admin/implementation slots
 - Circuit breakers & recovery (if applicable)
   - Circuit breakers trigger appropriately under abnormal conditions
   - Recovery mechanisms for stuck funds are documented and tested

Deployment & Operations Checklist
- Pre-deploy
  - Env prepared (DEPLOYER, GUARDIAN)
  - Scripts configured; gas and RPC ready
  - Addresses pre-allocated for multi-sig/timelock
- Deploy
  - Implementation V1 deployed
  - ProxyAdmin (or TimelockedProxyAdmin) deployed/owned
  - Proxy deployed with initializer calldata
  - Addresses saved to .env.deployment
  - Verify implementation on explorer
- Post-deploy
  - Read and record EIP-1967 admin/implementation values
  - Functional smoke tests executed (deposit/withdraw etc.)
  - Transfer ProxyAdmin ownership to multi-sig (Ownable2Step accept)
  - Confirm timelock delay enforcement (if TimelockedProxyAdmin)
  - Document rollback plan (previous impl address stored; tested rollback procedure)

Upgrade Checklist
- Prepare
  - Storage layout reviewed (no deletions/reorders)
  - New implementation deployed and verified
  - Reinitializer data prepared
- Run pre-check script
  - `forge script script/ProxyUpgradeCompatibility.s.sol:ProxyUpgradeCompatibilityScript -vvvv` (no broadcast)
  - Env:
    - `PROXY`, `NEW_IMPL`
    - Optional: `EXPECTED_CODEHASH`, `EXPECTED_CONST_HASH`, `MIN_NEW_VERSION`
    - Optional simulation: `DO_SIMULATE=true`, `FORK_URL`, `[FORK_BLOCK]`, `PROXY_ADMIN`, `[UPGRADE_DATA]`
- Execute
  - For direct ProxyAdmin: upgradeAndCall(impl, data)
  - For timelocked: proposeUpgrade → wait delay → executeUpgrade
- Validate
- Gate every reinitializer with onlyAdmin and add a regression test.
  - State preserved (spot checks and scripted checks)
  - New functions callable
  - Events emitted and recorded
  - Optional: rollback to previous implementation succeeds (dry-run tested)

Testing Checklist
- Initialization can only run once
- Admin cannot call implementation via proxy fallback
- Pause blocks selected functions but not exits
- Upgrade preserves storage
- Reinitializer runs once and sets expected values
- Fuzz critical functions; run fork tests when relevant
 - If blacklisting exists: blacklisted users can still withdraw
 - Reentrancy protection on external/value-bearing calls
 - Storage collision detection between versions (tool-based)
 - Timelock delay enforcement (execute before ETA reverts)
 - ProxyAdmin ownership transfer to timelock/multisig
 - Gas consumption within acceptable limits (track hot paths)
 - Roles observe least privilege (unauthorized role actions revert)
 - Circuit breakers trigger appropriately and do not trap funds
 - Recovery/rollback procedures verified (where applicable)

Monitoring Checklist
- Script or bot periodically reads EIP-1967 slots
- Alerts on AdminChanged and Upgraded events
- Dashboards show current admin/implementation and versions
