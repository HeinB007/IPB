## Implementation Contract Upgrade Procedure

### 1. Guiding principles
- **No inheritance between implementations.** Copy the previous version contract verbatim and append new logic/state. That keeps the storage layout explicit and lets you refactor or fix bugs in prior functions.
- **Append-only storage.** New variables are inserted immediately before the existing `__gap` so that the historical layout stays intact. Shrink the gap by the number of consumed slots.
- **Never reorder or delete.** Do not change the order/type of existing variables, struct fields, or enum values. Only append to structs.
- **Initializer discipline.** Logic contracts keep constructors that lock the implementation (`_initVersion = type(uint8).max`). Initialization happens via `initialize(...)` (guarded by `initializer`). Each new version adds an `initializeV<n>(...)` guarded by `reinitializer(n)` *and* `_requireInitAuthority()` so only the business admin or ProxyAdmin owner (the timelock) can execute the storage migration.
- **Single inheritance tree.** The new contract should not add parent contracts (e.g., OZ upgradeable mixins) because they inject storage and risk collisions.
- **Interface awareness.** Behavioural changes are fine, but be mindful of breaking external consumers when modifying function signatures/events.
- **Transparent upgrade observability.** Ship read-only helpers (`proxyAdmin()`, `proxyImplementation()`, `initializedVersion()`) so monitoring can validate who controls upgrades and what code is live without raw storage reads.
- **Two-step admin rotation.** Any transfer of the business `admin` must go through `transferAdmin → acceptAdmin`; never set the new admin directly.

### 2. Creating `IPBMaxV2.sol`
1. Copy `IPBMaxV1.sol` into `IPBMaxV2.sol` and rename the contract (e.g., `IPBMaxV2`).
2. Add new storage variables immediately before the existing `__gap`. Example:
   ```solidity
   address public pendingAdmin;
   uint256 public v2FeatureFlag;
   address public v2Collector;
   uint256[47] private __gap; // previously 50 → consumed three slots
   ```
3. Implement a versioned initializer guarded by `reinitializer(2)` *and* `_requireInitAuthority()`:
   ```solidity
   function initializeV2(uint256 flag, address collector) external reinitializer(2) {
       _requireInitAuthority();
       v2FeatureFlag = flag;
       v2Collector = collector;
   }
   ```
4. Wire the two-step business admin transfer:
   ```solidity
   function transferAdmin(address newAdmin) external onlyAdmin { ... }
   function acceptAdmin() external { ... }
   function cancelAdminTransfer() external onlyAdmin { ... }
   ```
   - `transferAdmin` sets `pendingAdmin` and emits `AdminTransferInitiated`.
   - `acceptAdmin` can only be called by the pending admin; it clears `pendingAdmin` and emits `AdminTransferred`.
   - `cancelAdminTransfer` lets the current admin recover from a mistake while the timelock delay is active.
5. Append the EIP-1967 probes near the admin helpers:
   ```solidity
   function proxyAdmin() public view returns (address) { ... }
   function proxyImplementation() public view returns (address) { ... }
   function initializedVersion() external view returns (uint8) { ... }
   ```
6. Update or override functions as needed to fix bugs or extend behaviour.
7. Keep the constructor lock and support functions unchanged unless intentionally refactored.

### 3. Testing storage & governance safety
- **Forge storage diff (optional but recommended):**
  ```bash
  forge inspect IPBMaxV1 storage-layout > layout.v1.json
  forge inspect IPBMaxV2 storage-layout > layout.v2.json
  diff -u layout.v1.json layout.v2.json
  ```
- **Automated upgrade test (`test/transparentProxy/IPBStorageUpgrade.t.sol`):**
  - Deploy V1 via the `DeployIPBProxy` script (timelock-owned ProxyAdmin, ≥48h delay by default).
  - Snapshot critical V1 state (admin, feeRecipient, supply counters, parcel ownership, etc.).
  - Deploy V2 and upgrade via timelock → ProxyAdmin → `upgradeAndCall` with `initializeV2` calldata.
  - Assert new variables are set, V1 state is unchanged, and `initializedVersion() == 2`.
  - Verify the observability helpers (`proxyAdmin()`, `proxyImplementation()`) return the timelock and new implementation addresses.
  - Exercise the two-step admin flow: queue transfer, cancel, re-initiate, reject unauthorized acceptance, and accept with the pending admin.
  - Ensure `cancelAdminTransfer` without a pending admin reverts with `InvalidState` and `initializeV2` cannot run twice (`InitVersionTooLow`).

### 4. Deployment runbook (Timelock-owned ProxyAdmin)
1. **Configure environment variables:**
   - `APP_OWNER` (business admin passed to `initialize`).
   - `PLAYER_ONE`, `FEE_RECIPIENT`.
   - `TIMELOCK_MIN_DELAY` (≥ 48 hours for production).
   - `TIMELOCK_PROPOSER`, `TIMELOCK_EXECUTOR` (multisig Safe addresses that queue/execute upgrades).
   - Optional: `TIMELOCK_ADMIN`, `PROXY_ADMIN_OWNER` (legacy log tag), `ALLOW_ZERO_DELAY=true` for local testing only.
2. **Deploy** using `script/DeployIPBProxy.s.sol` (Forge script). It deploys:
   - `IPBMaxV1` implementation.
   - `TimelockController` configured with the provided roles and enforced delay.
   - `IPBMaxTransparentUpgradeableProxy` (initializes via encoded data).
   - `IPBMaxProxyAdmin` owned by the timelock.
3. **Record addresses** (proxy, proxy admin, timelock, implementation) from the script output and archive alongside the queued calldata hash.
4. **Upgrade flow:**
   - Deploy the new implementation (e.g., `IPBMaxV2`).
   - Timelock schedules `proxyAdmin.upgradeAndCall(proxy, newImpl, abi.encodeWithSelector(IPBMaxV2.initializeV2, ...))`.
   - After delay, timelock executes the scheduled operation.
5. **Post-upgrade checks:**
   - Query `proxyAdmin()`, `proxyImplementation()`, `initializedVersion()` via the proxy to confirm state matches expectations.
   - Verify business admin + fee recipient unchanged unless the upgrade intentionally rotates them.
   - Run application health checks (escrow sums, paused state, invariants).

### 5. Tips & pitfalls
- **Bytecode size:** IPB is large; be mindful of the 24 KB contract size limit on certain networks.
- **Struct packing:** Maintain data types to avoid unexpected packing differences.
- **Testing:** Run `FOUNDRY_PROFILE=proxy forge test` before production upgrades; include integration tests that simulate timelock queue/execute + post-upgrade invariants.
- **Runbook clarity:** Document the distinction between the business `admin` (app operations) and the ProxyAdmin owner (timelock-controlled multisig). Emphasize that `transferAdmin` only sets `pendingAdmin`; operations finish once the new Safe calls `acceptAdmin()`.
- **Observability:** Hook the new helper functions into monitoring so alerts fire on any change to the proxy admin, implementation, or initializer version.
- **Documentation:** Keep this document updated whenever the upgrade process evolves.

