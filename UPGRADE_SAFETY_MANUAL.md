# IPBMax Proxy Upgrade Safety Manual

## 🚨 CRITICAL SAFETY RULES - NEVER BREAK THESE

1. **NEVER upgrade without initializeVX call** - Always use `upgradeToAndCall`
2. **NEVER let EOAs control timelock** - Use multi-sig wallets only
3. **ALWAYS test on fork first** - Mandatory mainnet fork simulation
4. **ALWAYS have rollback ready** - Keep previous implementation address
5. **ALWAYS wait full timelock delay** - No shortcuts, even for "minor" changes

## 📋 Pre-Upgrade Checklist

### 1. Code Review & Storage Safety
- [ ] **Storage Layout Verification**
  ```bash
  # Generate current layout
  forge inspect IPBMaxV2 storage-layout > current_layout.json

  # Compare with baseline (must be append-only)
  diff baseline_layout.json current_layout.json
  ```
- [ ] **Reinitializer Review**
  - [ ] Verify `initializeVX` has `onlyAdmin` modifier (not `_requireInitAuthority`)
  - [ ] Confirm version number increment (e.g., `reinitializer(3)` for V3)
  - [ ] Check new state variables are at end before `__gap`
  - [ ] Verify `__gap` is reduced by number of new variables
- [ ] **Access Control Audit**
  - [ ] Review all new functions have appropriate modifiers
  - [ ] Confirm no backdoors or privilege escalation
  - [ ] Verify critical functions remain `onlyAdmin` or `onlyEOA`

### 2. Implementation Contract Safety
- [ ] **Constructor Lock Check**
  ```solidity
  // Must be present in constructor
  constructor() {
      _disableInitializers();
  }
  ```
- [ ] **Version String Update**
  ```solidity
  function version() external pure returns (string memory) {
      return "IPB_v3"; // Increment appropriately
  }
  ```
- [ ] **Interface Compatibility**
  - [ ] ERC721 functions unchanged
  - [ ] Core business logic signatures preserved
  - [ ] New functions don't shadow existing ones

### 3. Mainnet Fork Testing
```bash
# 1. Fork mainnet at latest block
forge script UpgradeForkTest --fork-url $MAINNET_RPC

# 2. Run comprehensive test suite
forge test --match-path "test/invariants/**/*.t.sol" --fork-url $MAINNET_RPC

# 3. Simulate upgrade transaction
forge script SimulateUpgrade --fork-url $MAINNET_RPC -vvv
```

## 🔄 Upgrade Execution Protocol

### Phase 1: Preparation (T-72h to T-48h)

1. **Deploy New Implementation**
   ```bash
   # Deploy to mainnet (but don't upgrade yet)
   forge script DeployNewImplementation --broadcast --verify
   ```

2. **Queue Upgrade Transaction**
   ```bash
   # Through Gnosis Safe → Timelock
   # Target: ProxyAdmin
   # Function: upgradeToAndCall(proxy, newImpl, initData)
   # Delay: 48+ hours
   ```

3. **Public Announcement**
   - Post on Discord/Telegram about queued upgrade
   - Include implementation address and upgrade timeline
   - Provide rollback plan if issues discovered

### Phase 2: Monitoring Period (T-48h to T-0h)

1. **Continuous Monitoring**
   - Watch for community feedback
   - Monitor on-chain activity for unusual patterns
   - Prepare emergency pause procedures

2. **Final Validations** (T-4h)
   ```bash
   # Re-run fork tests with latest mainnet state
   forge test --match-path "test/upgrade/**/*.t.sol" --fork-url $MAINNET_RPC

   # Verify implementation contract on Etherscan
   # Double-check upgrade calldata
   ```

### Phase 3: Execution (T-0h)

1. **Execute Upgrade** (From Gnosis Safe with 3+ signatures)
   ```solidity
   // Timelock.execute() with exact parameters queued
   timelock.execute(
       proxyAdmin,           // target
       0,                    // value
       upgradeCalldata,      // data (upgradeToAndCall)
       predecessor,          // 0x0
       salt                  // unique salt used in queue
   );
   ```

2. **Immediate Health Checks** (Within 5 minutes)
   ```bash
   # Run automated health check script
   forge script PostUpgradeHealthCheck --fork-url $MAINNET_RPC
   ```

### Phase 4: Post-Upgrade Validation (T+1h to T+24h)

1. **Core Function Tests**
   - [ ] Business admin can still call admin functions
   - [ ] Proxy admin unchanged (should be timelock address)
   - [ ] Implementation address updated
   - [ ] Version string updated
   - [ ] New V2+ features work correctly

2. **Financial Integrity Checks**
   ```bash
   # Verify all escrow balances intact
   # Check totalOffersEscrowed + totalRentEscrowed == contract balance
   # Confirm credits mapping unchanged
   ```

3. **User Journey Testing**
   - [ ] Token transfers work
   - [ ] Subdivisions work
   - [ ] Marketplace functions (list, buy, rent) work
   - [ ] Media updates work

## 🚨 Emergency Response Procedures

### Immediate Pause (if issues found during execution)
```solidity
// Business admin can pause immediately
ipb.setPaused(true);

// Only safe functions remain callable during pause:
// - credits withdrawal
// - view functions
// - basic ERC721 queries
```

### Rollback Procedure
```bash
# 1. Queue rollback transaction (no timelock for emergency)
# 2. Use previous implementation address
timelock.execute(
    proxyAdmin,
    0,
    abi.encodeCall(proxyAdmin.upgradeAndCall, (proxy, previousImpl, "")),
    0x0,
    rollbackSalt
);

# 3. Verify rollback successful
forge script VerifyRollback --fork-url $MAINNET_RPC
```

### Communication Protocol
1. **Immediate**: Discord announcement of issue
2. **Within 1h**: Detailed post-mortem of what went wrong
3. **Within 24h**: Fix plan and timeline for re-upgrade

## 🔧 Health Check Scripts

### Pre-Upgrade Health Check
```solidity
contract PreUpgradeHealthCheck {
    function run() external view {
        // Check proxy admin is timelock
        assert(ipb.proxyAdmin() == timelockAddress);

        // Check business admin is expected
        assert(ipb.admin() == businessAdminAddress);

        // Check contract is not paused
        assert(!ipb.paused());

        // Check financial integrity
        (uint256 offers, uint256 rent) = ipb.totalEscrowed();
        assert(address(ipb).balance >= offers + rent);

        // Check genesis token exists
        assert(ipb.ownerOf(1) != address(0));
    }
}
```

### Post-Upgrade Health Check
```solidity
contract PostUpgradeHealthCheck {
    function run() external view {
        // All pre-upgrade checks plus:

        // Check version incremented
        assert(ipb.initializedVersion() > previousVersion);

        // Check implementation changed
        assert(ipb.proxyImplementation() == newImplementationAddress);

        // Check V2+ specific features initialized
        if (newVersion >= 2) {
            assert(ipb.v2FeatureFlag() == expectedFlag);
            assert(ipb.v2Collector() == expectedCollector);
        }

        // Check no locks orphaned
        // Check no state corruption
    }
}
```

## 📊 Monitoring & Alerting

### Key Metrics to Monitor
1. **Governance Events**
   - TimelockController operations
   - Admin transfers
   - Proxy upgrades

2. **Financial Metrics**
   - Total escrow balance
   - Credits balance
   - Fee accumulation

3. **Usage Metrics**
   - Transaction volume
   - Active users
   - Error rates

### Alert Conditions
- Any upgrade queued (48h advance warning)
- Implementation slot change
- Admin slot change
- Unusual error rate spikes
- Large credit withdrawals

## 🛡️ Security Best Practices

### Multi-Sig Configuration
- **Timelock Proposers**: 3/5 Gnosis Safe with hardware wallets
- **Timelock Executors**: Same or different 3/5 Safe
- **Business Admin**: 2/3 operational Safe for daily functions

### Key Separation
- Upgrade keys (timelock) should NEVER handle daily operations
- Business admin should NEVER be able to upgrade
- Individual EOAs should NEVER hold critical roles

### Access Control Verification
```bash
# Verify timelock roles
cast call $TIMELOCK "hasRole(bytes32,address)" \
  $(cast keccak "PROPOSER_ROLE()") $PROPOSER_SAFE

# Verify proxy admin ownership
cast call $PROXY_ADMIN "owner()" | grep -i $TIMELOCK

# Verify business admin separation
test "$BUSINESS_ADMIN" != "$TIMELOCK_ADDRESS"
```

## 📋 Deployment Checklist for Production

### Environment Variables (Required)
```bash
export APP_OWNER="0x..."              # Business admin (Gnosis Safe)
export PLAYER_ONE="0x..."             # Genesis parcel recipient
export FEE_RECIPIENT="0x..."          # Protocol fee accumulator (EOA)
export TIMELOCK_MIN_DELAY="172800"    # 48 hours minimum
export TIMELOCK_PROPOSER="0x..."      # Upgrade proposer (Gnosis Safe)
export TIMELOCK_EXECUTOR="0x..."      # Upgrade executor (Gnosis Safe)

# Optional for dev only
export ALLOW_ZERO_DELAY="false"       # NEVER true in production
```

### Validation Script
```bash
#!/bin/bash
# Production deployment validation

# Check all required env vars set
required_vars=(APP_OWNER PLAYER_ONE FEE_RECIPIENT TIMELOCK_PROPOSER TIMELOCK_EXECUTOR)
for var in "${required_vars[@]}"; do
    if [ -z "${!var}" ]; then
        echo "ERROR: $var not set"
        exit 1
    fi
done

# Check timelock delay
if [ "$TIMELOCK_MIN_DELAY" -lt 172800 ] && [ "$ALLOW_ZERO_DELAY" != "true" ]; then
    echo "ERROR: Timelock delay too short for production"
    exit 1
fi

# Check addresses are not EOAs (basic check)
# In production, verify these are Gnosis Safes

echo "✅ All validations passed"
```

## 🔍 Post-Deployment Verification

### On-Chain Verification Checklist
- [ ] Proxy deployed with correct implementation
- [ ] ProxyAdmin owned by timelock (not EOA)
- [ ] Timelock has correct proposers/executors
- [ ] Business admin set correctly
- [ ] Genesis parcel minted to player one
- [ ] Fee recipient configured
- [ ] Contract initialized to version 1

### Integration Testing
- [ ] Web interface can read contract state
- [ ] Subgraph indexes events correctly
- [ ] API endpoints return expected data
- [ ] Explorer shows contract as verified

## 📚 Reference Commands

### Query Contract State
```bash
# Check current version
cast call $PROXY "version()"

# Check initialized version
cast call $PROXY "initializedVersion()"

# Check proxy admin
cast call $PROXY "proxyAdmin()"

# Check implementation
cast call $PROXY "proxyImplementation()"

# Check business admin
cast call $PROXY "admin()"

# Check if paused
cast call $PROXY "paused()"
```

### Emergency Commands
```bash
# Pause contract (business admin)
cast send $PROXY "setPaused(bool)" true --private-key $BUSINESS_ADMIN_KEY

# Queue emergency upgrade (if timelock compromised)
# Use Gnosis Safe interface with predetermined emergency multisig

# Withdraw credits to safety (if feeRecipient compromised)
cast send $PROXY "sweepCredits(address,address,uint256)" \
  $COMPROMISED_RECIPIENT $SAFE_ADDRESS $AMOUNT --private-key $BUSINESS_ADMIN_KEY
```

---

## ⚠️ FINAL REMINDER

**This manual is only as good as the discipline to follow it.**

- No shortcuts in production
- No "quick fixes" without full process
- No single points of failure
- No upgrades without community awareness

**When in doubt, don't deploy. Better to wait than to break a live system.**