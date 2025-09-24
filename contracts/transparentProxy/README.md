# Transparent Proxy Template (World‑Class Essentials)

This module provides a production‑grade transparent proxy template, a ProxyAdmin with Ownable2Step, and two upgradeable example implementations demonstrating ERC‑7201 namespaced storage and upgrade safety.

Highlights
- Transparent proxy patterned after EIP‑1967 and OZ surface.
- Admin cannot call implementation via fallback; admin can only use upgrade/admin functions.
- ERC‑7201 namespaced storage in implementations (no storage gaps, no per‑var slots).
- Guardian pause role that cannot block user exits; admin required to unpause.
- V2 appends storage safely and uses a reinitializer.

Files
- `contracts/transparentProxy/TransparentProxy.sol` – transparent proxy (EIP‑1967).
- `contracts/transparentProxy/ProxyAdmin.sol` – Ownable2Step ProxyAdmin, upgrade helpers.
- `contracts/transparentProxy/TimelockedProxyAdmin.sol` – Fixed‑delay timelocked upgrades via queue/execute.
- `contracts/transparentProxy/examples/ExampleV1Upgradeable.sol` – V1 logic using ERC‑7201.
- `contracts/transparentProxy/examples/ExampleV2Upgradeable.sol` – V2 logic adding storage + reinitializer.
- `script/TransparentProxyDeploy.s.sol` – deploy ProxyAdmin + V1 + Proxy with init.
- `script/TransparentProxyUpgrade.s.sol` – upgrade to V2 with reinitializer.
- `script/TransparentProxyMonitor.s.sol` – read EIP‑1967 admin/implementation slots for monitoring.
- `test/transparentProxy/TransparentProxy.t.sol` – upgrade flow and storage integrity tests.

Docs
- `contracts/transparentProxy/CHECKLIST.md` – comprehensive checklists for proxy, implementation, ops.
- `contracts/transparentProxy/ARCHITECTURE.md` – how the transparent proxy pattern works here.
- `contracts/transparentProxy/DEPLOYMENT.md` – step‑by‑step deploy/upgrade guide.

Security & Governance Checklist ( distilled from research )
- Admin separation
  - Use a dedicated `ProxyAdmin` contract (no EOAs as proxy admin).
  - Use `Ownable2Step` (implemented in `ProxyAdmin`) for safe ownership transfers.
  - Store the ProxyAdmin address and monitor events (`Upgraded`, `AdminChanged`).
- Time‑delayed upgrades
  - Gate ProxyAdmin operations behind a `TimelockController` or multi‑sig in production.
  - Minimum 48‑hour delay recommended; add veto/cancel paths.
  - Optional: use `TimelockedProxyAdmin` in staging/production to enforce minimum delays.
- Emergency controls
  - Implement a pause guardian with pause‑only capabilities.
  - Never block user exits: withdrawal/redemption paths must remain available when paused.
- Implementation safety
  - Use `initializer`/`reinitializer` semantics; disable initializers in constructor on logic contracts.
  - Preserve storage layout. For new code, prefer ERC‑7201 namespaced storage.
  - Avoid constructors, selfdestruct, and untrusted delegatecalls in implementations.
- Access control
  - Prefer role separation (DEFAULT_ADMIN vs GUARDIAN/PAUSER/UPGRADER).
  - For ownership of ProxyAdmin, use a hardware‑wallet multi‑sig (e.g., 4‑of‑7/6‑of‑11).
- Tooling / DX
  - Validate storage layout before upgrades (CI checks, dry‑runs on forks).
  - Record all upgrade decisions and addresses; verify implementations on explorers.

Quickstart (Foundry)
1) Deploy
   - Set `DEPLOYER` and `GUARDIAN` (optional) env vars or defaults to `msg.sender` when broadcasting.
   - `forge script script/TransparentProxyDeploy.s.sol:TransparentProxyDeploy --broadcast -vvvv`

2) Upgrade
   - Export `PROXY` and `PROXY_ADMIN` env vars.
   - `forge script script/TransparentProxyUpgrade.s.sol:TransparentProxyUpgrade --broadcast -vvvv`

3) Test
   - `forge test -vvv --match-path test/transparentProxy/TransparentProxy.t.sol`

4) Timelocked upgrades (optional)
   - Deploy `TimelockedProxyAdmin(initialOwner, delaySeconds)`.
   - Transfer proxy admin to the timelocked admin: `ProxyAdmin.changeProxyAdmin(proxy, timelockedAdmin)`.
   - Use `proposeUpgrade(proxy, impl, data)` then `executeUpgrade(proxy)` after delay.

Notes
- This template intentionally avoids storage gaps in implementations and demonstrates ERC‑7201 namespaced storage for modular, collision‑free layouts.
- The proxy adheres to EIP‑1967 for compatibility with tooling and explorers.

Differences vs. the guide/checklist and how this template incorporates them
- Proxy admin restrictions: We follow OZ‑compatible surface (`admin`, `implementation`, `changeAdmin`, `upgradeTo`, `upgradeToAndCall`) and deny fallback to admin. If you want “upgradeToAndCall‑only” admin routing, wire `TimelockedProxyAdmin` and only expose `executeUpgrade` operationally.
- Initializers: Instead of importing OZ Initializable, we implement version guards and constructor‑time lock using ERC‑7201 storage to avoid direct implementation initialization.
- Access control: Minimal inline roles (admin/guardian) + 2‑step admin transfer; swap to `AccessControlUpgradeable` if you re‑enable OZ libs.
