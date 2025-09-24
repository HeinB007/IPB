Deployment & Upgrade Guide (Foundry)

Prerequisites
- foundry.toml configured (solc 0.8.28)
- RPC and keys ready; set env vars as needed

Addresses Produced
- Implementation V1
- ProxyAdmin (or TimelockedProxyAdmin if you choose that flow)
- Proxy (initialized to V1)

1) Deploy V1 + Proxy
- Env
  - DEPLOYER: address for DEFAULT admin (optional; defaults to broadcaster)
  - GUARDIAN: address for pause guardian (optional; defaults to broadcaster)

- Command
  - forge script script/TransparentProxyDeploy.s.sol:TransparentProxyDeploy --broadcast -vvvv

- Output & Persistence
  - Script prints Proxy, ProxyAdmin, Implementation V1
  - Writes .env.deployment with PROXY, PROXY_ADMIN, IMPLEMENTATION_V1

2) Verify Implementation
- Use your explorer verifier (e.g., forge verify-contract) to verify the implementation address.

3) Read EIP-1967 Slots (Optional)
- Use the monitor script:
  - export PROXY=0x...
  - forge script script/TransparentProxyMonitor.s.sol:TransparentProxyMonitor -vvvv

4) Transfer ProxyAdmin Ownership to Multi-sig
- As current owner, call ProxyAdmin.transferOwnership(newOwner)
- New owner must call acceptOwnership()

5) Deploy V2 & Upgrade
- Env
  - PROXY: proxy address
  - PROXY_ADMIN: ProxyAdmin address (owner must broadcast)

- Command
  - forge script script/TransparentProxyUpgrade.s.sol:TransparentProxyUpgrade --broadcast -vvvv

- Behavior
  - Deploys ExampleV2Upgradeable
  - Calls ProxyAdmin.upgradeAndCall(PROXY, implV2, abi.encodeWithSelector(initializeV2, 42))

Timelocked Upgrades (Optional)
1) Deploy TimelockedProxyAdmin(initialOwner, delaySeconds)
2) Change proxy admin to timelocked admin via ProxyAdmin.changeProxyAdmin(proxy, timelocked)
3) Propose upgrade: proposeUpgrade(proxy, impl, data)
4) After delay: executeUpgrade(proxy)

Post-Upgrade Validation
- Read and compare critical state before/after
- Exercise new functions
- Monitor Upgraded & AdminChanged events

Incident Response Quick Steps
- Pause via guardian if applicable (does not block withdraw)
- Prepare fix implementation, verify, then upgrade
- Document incident and update runbooks

