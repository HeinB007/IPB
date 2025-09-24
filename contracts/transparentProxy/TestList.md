Transparent Proxy Test Plan (Comprehensive)

Scope
- Proxy: `contracts/transparentProxy/TransparentProxy.sol`
- Admins: `contracts/transparentProxy/ProxyAdmin.sol`, `contracts/transparentProxy/TimelockedProxyAdmin.sol`
- Implementations: `contracts/transparentProxy/examples/ExampleV1Upgradeable.sol`, `contracts/transparentProxy/examples/ExampleV2Upgradeable.sol`
- Scripts: `script/TransparentProxyDeploy.s.sol`, `script/TransparentProxyUpgrade.s.sol`, `script/ProxyUpgradeCompatibility.s.sol`

Prerequisites
- Tests run with solc 0.8.28 and Foundry.
- Use deterministic actors: admin, guardian, user.
- For timelock tests, use a short delay locally (e.g., 1 minute) and vm.warp.

Proxy: Core Behavior
- Deploy: sets admin slot (EIP‑1967) and implementation slot; init data executed atomically.
- Fallback transparency: non‑admin delegates to implementation; admin denied fallback with ProxyDeniedAdminAccess.
- Admin getters: calling `admin()` and `implementation()` reverts for non‑admin; succeeds for admin.
- Admin mutations: `changeAdmin(newAdmin)` only callable by admin; emits AdminChanged(prev,new).
- Upgrade: `upgradeTo(impl)` by admin updates implementation slot and emits Upgraded(impl).
- UpgradeAndCall: executes delegatecall and bubbles revert data on failure.
- Receive: ether sent to proxy falls through fallback for non‑admin; reverts for admin.
- Slots correctness: read EIP‑1967 slots via vm.load and assert addresses match after each action.

Proxy: Negative/Edge Cases
- Revert upgrade to non‑contract address.
- Revert changeAdmin to zero address.
- Revert admin() / implementation() for non‑admin.
- Revert fallback for admin (write/read calls both revert).
- Upgrade to same implementation allowed or rejected (decide and test accordingly; default: allowed but emits Upgraded).

ProxyAdmin: Ownership & Ops
- Ownable2Step: transferOwnership sets pending; acceptOwnership sets new owner; onlyOwner required.
- changeProxyAdmin: only owner; admin of proxy updated; verify via EIP‑1967 slot and AdminChanged event.
- upgrade: routes through upgradeToAndCall(impl, ""); verify event and slot.
- upgradeAndCall: runs init data; verify state changes in implementation (e.g., initializeV2).
- getProxyAdmin/getProxyImplementation: return values successfully when ProxyAdmin is the current admin (admin‑only getters on proxy).
- Negative: non‑owner cannot perform any admin operations.

TimelockedProxyAdmin (Optional)
- proposeUpgrade records impl, data, eta; emits UpgradeProposed(proxy, impl, eta).
- executeUpgrade reverts before eta; succeeds at/after eta and emits UpgradeExecuted.
- cancelUpgrade clears pending and emits UpgradeCancelled; only owner.
- Only owner may propose/execute/cancel.
- With pre‑checks (if enabled):
  - expected codehash mismatch reverts.
  - expected constantHash mismatch reverts.
  - minVersion not met reverts.

Implementation V1: Initialization & Admin/Guardian
- Constructor lock: implementation cannot be initialized directly (initializedVersion set to max).
- initialize(admin, guardian) sets initializedVersion=1; cannot call twice.
- Roles:
  - onlyGuardian: pause() works; admin/others revert.
  - onlyAdmin: unpause() works; guardian/others revert.
  - Admin transfer 2‑step: transferAdmin(new) emits AdminTransferStarted; acceptAdmin() by pending sets admin and emits AdminTransferred.
  - setGuardian onlyAdmin; emits GuardianUpdated.
- Business logic:
  - deposit increases caller balance when not paused; emits Deposit.
  - withdraw always allowed (even when paused); reduces balance; emits Withdraw; cannot overdraft.
  - setValue onlyAdmin and whenNotPaused; emits ValueSet.

Implementation V2: Upgrade & Storage Append
- Deploy V2 and confirm version()==2.
- initializeV2(defaultNewFeature) only once; sets newFeature.
- Upgraded proxy preserves V1 state (value, balances, paused status, admin/guardian).
- New functionality: setNewFeature only admin; newFeature view returns value; emits NewFeatureSet.
- Reinitializer: second call to initializeV2 reverts; version guard enforced.

Upgrade Flows (Direct ProxyAdmin)
- Happy path: V1 → V2 via `upgradeAndCall(implV2, abi.encodeWithSelector(initializeV2, 42))`:
  - Slots updated; Upgraded event emitted.
  - Storage preserved; new features active; reinitializer ran.
- Permissioning: non‑owner cannot upgrade.
- Bad impl: upgrade to non‑contract reverts; to reverting impl with bad init data reverts.
- Idempotence: upgradeAndCall with empty data when no reinit needed succeeds.

Upgrade Flows (Timelocked)
- proposeUpgrade then warp < eta: executeUpgrade reverts.
- warp to >= eta: executeUpgrade succeeds; events emitted; slots updated.
- cancelUpgrade prevents execution; reverts if no pending.
- With checks (if present):
  - codehash mismatch → execute reverts.
  - constantHash mismatch → execute reverts.
  - version too low → execute reverts.

Constants & Invariants
- If implementation exposes constantHash(): V1.constantHash()==V2.constantHash() across upgrades (unless intentional and documented → test override path).
- If using external Constants contract pattern: pointer set in initialize, optional fuse prevents changes; implementation reads values correctly; upgrades don’t alter.

EIP‑1967 Slot Integrity Tests
- After deployment: admin slot == ProxyAdmin address; implementation slot == V1.
- After changeProxyAdmin: admin slot == new admin; proxy admin getters reflect change.
- After upgrade: implementation slot == V2.

Admin Transparency Tests
- Admin (ProxyAdmin address) cannot call implementation functions through proxy (fallback revert) — both state‑changing and view calls should revert.
- Non‑admin can read and write via proxy according to implementation rules.

Event Coverage
- Proxy: Upgraded, AdminChanged (validate topics/args).
- V1: Paused, Unpaused, ValueSet, Deposit, Withdraw, AdminTransferStarted, AdminTransferred, GuardianUpdated.
- V2: NewFeatureSet; initializeV2 implied via state change.
- Timelocked: UpgradeProposed, UpgradeExecuted, UpgradeCancelled.

Negative & Edge Cases
- Initialize V1 with zero admin/guardian should revert.
- Admin transfer to zero address should revert.
- Pause twice idempotency (either allow no‑op or revert consistently); Unpause twice; test decided behavior.
- Deposit/withdraw zero amounts: accept or revert — specify and test.
- Upgrade while paused: state preserved; pause state unchanged.
- Attempt reinitializer before upgrade (should revert due to version guard).

Fuzz & Invariant Tests
- Fuzz sequences of deposit/withdraw around pause/unpause: invariant `sum(balances) == totalDeposits` (if tracked) or stays consistent.
- Invariant: withdraw callable when paused.
- Invariant: only admin can unpause; only guardian can pause; only admin can setValue/setNewFeature.
- Invariant (proxy): admin cannot pass fallback.
- Fuzz upgrade timing around timelock; ensure no execution pre‑eta.

Fork Tests (Optional but Recommended)
- On a network fork, deploy V2 and simulate upgrade; verify slots, events, and key state around real gas/chain conditions.

Compatibility Script Integration
- Run `script/ProxyUpgradeCompatibility.s.sol` as part of CI before scheduling:
  - Validate codehash (if provided), constantHash(), version monotonicity.
  - Optional: DO_SIMULATE=true dry‑run upgrade on fork; compare select invariants pre/post.

Security Regression Tests
- Ensure no selfdestruct opcode in implementation bytecode (static check in CI or runtime via known disallow list).
- Ensure no delegatecall to user‑provided addresses in implementation (static check).
- Ensure ProxyAdmin onlyOwner gating on all ops.

Gas/Perf (Optional)
- Measure call overhead vs direct impl; report baseline gas for deposit/withdraw pre and post upgrade.

Documentation & Metadata Tests
- Verify implementations are verified on explorer in CI step post‑deploy (scripted assertion).
- Ensure `.env.deployment` is written and contains PROXY / PROXY_ADMIN / IMPLEMENTATION_V1.

Test Utilities & Helpers
- Slot readers: helpers to read EIP‑1967 slots and compare.
- Role helpers: prank as admin/guardian/user.
- Expect revert helpers for custom errors: ProxyDeniedAdminAccess, ProxyOnlyAdmin.

Notes
- Adjust probes (e.g., value(), paused()) to your production implementation’s API. If not present, replace with relevant getters to assert state invariants.
- For ERC‑7201 storage, prefer asserting preservation of top‑level fields and critical mappings across upgrades rather than raw slots.

