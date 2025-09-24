Transparent Proxy Architecture & Flow

Overview
- Pattern: Transparent proxy with EIP-1967 storage slots for admin and implementation.
- Admin-only surface on proxy: admin(), implementation(), changeAdmin(), upgradeTo(), upgradeToAndCall().
- Admin is a separate contract (ProxyAdmin) or a timelocked wrapper; admin cannot reach implementation via fallback.

EIP-1967 Slots
- Implementation slot: 0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc
- Admin slot:           0xb53127684a568b3173ae13b9f8a6016e243e63b6e8ee1178d6a717850b5d6103
These are keccak256("eip1967.proxy.*") - 1 and are recognized by explorers and tooling.

Transparency Mechanism
- For non-admin callers: proxy forwards all calls via delegatecall to the implementation.
- For admin callers: proxy denies the fallback path and exposes only admin functions.
- This prevents accidental admin interaction with implementation logic.

Events & Tooling
- Upgraded(implementation) and AdminChanged(prev, next) emitted by proxy.
- Standard events allow explorers to show the implementation ABI at the proxy address.

ProxyAdmin
- Separate contract that owns upgrade rights.
- Uses Ownable2Step to transfer ownership safely.
- Provides upgrade(), upgradeAndCall(), changeProxyAdmin().

TimelockedProxyAdmin (optional)
- Enforces a fixed delay between proposeUpgrade() and executeUpgrade().
- Provides cancelUpgrade() to veto during the delay window.
- Combine with a multi-sig owner for defense in depth.

Implementation Contracts
- Use ERC-7201 namespaced storage to fully isolate module state and avoid collisions.
- Constructor disables initialization of the logic contract to prevent implementation takeovers.
- initialize() sets v1 state; reinitializer(V) sets new state for upgrades.
- Guardian can pause selected functions; admin must unpause; withdrawals remain functional.

Upgrade Flow
1) Deploy new implementation.
2) If needed, prepare reinitializer calldata for V2/V3.
3) Execute upgrade (direct via ProxyAdmin or timelocked via TimelockedProxyAdmin).
4) Verify state preservation and new features.

Gas & Alternatives
- Transparent proxy overhead: ~2.5–3k gas per call.
- UUPS reduces overhead but moves upgrade function into implementation; transparent favored here for clarity and admin separation.
- Beacon proxy useful for many similar proxies upgraded atomically.

Operational Recommendations
- Use multi-sig to own admin contracts.
- Enable timelocks for production with >=48h delay.
- Monitor EIP-1967 slots and admin/implementation changes.

