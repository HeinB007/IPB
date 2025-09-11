# Upgrade Runbook

## Overview
This runbook provides comprehensive instructions for safely upgrading the proxy implementation through the governance timelock system.

## Upgrade Types

### Standard Upgrade (Feature Addition)
- New functionality added
- No breaking changes to existing interface
- Full timelock delay (48+ hours)
- Community notification

### Security Upgrade (Critical Fix)
- Addresses security vulnerability
- May use reduced timelock delay (4-12 hours)
- Immediate stakeholder notification
- Accelerated review process

### Emergency Upgrade (Active Exploit)
- Immediate response to ongoing attack
- May require pause activation first
- Fastest possible execution
- Crisis communication protocol

## Pre-Upgrade Preparation

### Development Phase
- [ ] New implementation contract developed
- [ ] Comprehensive testing completed (unit, integration, upgrade path)
- [ ] Storage layout compatibility verified
- [ ] Gas optimization analysis completed
- [ ] Security audit of changes completed

### Review Phase
- [ ] Internal code review completed
- [ ] External security review (for significant changes)
- [ ] Upgrade simulation on testnet successful
- [ ] All tests passing with new implementation
- [ ] Documentation updated

### Governance Preparation
- [ ] Upgrade proposal documentation prepared
- [ ] Community notification drafted (if applicable)
- [ ] Multisig signers available for execution
- [ ] Emergency contacts on standby

## Upgrade Process

### Step 1: Deploy New Implementation

```bash
# Set environment variables
source .env
NEW_IMPLEMENTATION_VERSION="v2"

# Deploy new implementation to testnet first
forge create contracts/implementation/MyProjectV2.sol:MyProjectV2 \
    --rpc-url $SEPOLIA_RPC_URL \
    --private-key $PRIVATE_KEY \
    --verify \
    --etherscan-api-key $ETHERSCAN_API_KEY

# Record testnet deployment address
TESTNET_IMPL_V2=<DEPLOYMENT_ADDRESS>
echo "Testnet V2 Implementation: $TESTNET_IMPL_V2"
```

### Step 2: Test Upgrade on Testnet

```bash
# Test upgrade path
forge script script/ProposeUpgrade.s.sol:ProposeUpgrade \
    --rpc-url $SEPOLIA_RPC_URL \
    --broadcast \
    --sig "run()" \
    --private-key $PRIVATE_KEY

# Wait for timelock delay (or fast-forward in test environment)
# Then execute upgrade
forge script script/ExecuteUpgrade.s.sol:ExecuteUpgrade \
    --rpc-url $SEPOLIA_RPC_URL \
    --broadcast \
    --sig "run()" \
    --private-key $PRIVATE_KEY

# Verify upgrade success
cast call $TESTNET_PROXY_ADDRESS "getImplementationVersion()" --rpc-url $SEPOLIA_RPC_URL
```

### Step 3: Validate Testnet Upgrade

```bash
# Test V2 functionality
cast call $TESTNET_PROXY_ADDRESS "isV2OrLater()" --rpc-url $SEPOLIA_RPC_URL

# Test state preservation
TOTAL_SUPPLY_AFTER=$(cast call $TESTNET_PROXY_ADDRESS "totalSupply()" --rpc-url $SEPOLIA_RPC_URL)
echo "Total supply after upgrade: $TOTAL_SUPPLY_AFTER"

# Test new V2 features (if applicable)
cast send $TESTNET_PROXY_ADDRESS "stakeTokens(uint256,uint256)" \
    1000000000000000000 2592000 \
    --rpc-url $SEPOLIA_RPC_URL \
    --private-key $PRIVATE_KEY
```

### Step 4: Deploy to Mainnet

⚠️ **CRITICAL: Use hardware wallet for mainnet deployment**

```bash
# Deploy new implementation to mainnet
forge create contracts/implementation/MyProjectV2.sol:MyProjectV2 \
    --rpc-url $MAINNET_RPC_URL \
    --ledger \
    --verify \
    --etherscan-api-key $ETHERSCAN_API_KEY

# Record mainnet deployment address
MAINNET_IMPL_V2=<DEPLOYMENT_ADDRESS>
echo "Mainnet V2 Implementation: $MAINNET_IMPL_V2"
```

### Step 5: Propose Upgrade Through Governance

```bash
# Set upgrade environment variables
export NEW_IMPLEMENTATION_ADDRESS=$MAINNET_IMPL_V2
export TIMELOCK_ADDRESS=<YOUR_TIMELOCK_ADDRESS>
export PROXY_ADMIN_ADDRESS=<YOUR_PROXY_ADMIN_ADDRESS>
export PROXY_ADDRESS=<YOUR_PROXY_ADDRESS>

# Prepare upgrade proposal
forge script script/ProposeUpgrade.s.sol:ProposeUpgrade \
    --rpc-url $MAINNET_RPC_URL \
    --ledger \
    --broadcast \
    --sig "run()" \
    -vvvv

# Record proposal ID from output
PROPOSAL_ID=<FROM_SCRIPT_OUTPUT>
echo "Proposal ID: $PROPOSAL_ID"
```

### Step 6: Monitor Proposal Period

```bash
# Check proposal status
cast call $TIMELOCK_ADDRESS "isOperationPending(bytes32)" $PROPOSAL_ID --rpc-url $MAINNET_RPC_URL
cast call $TIMELOCK_ADDRESS "isOperationReady(bytes32)" $PROPOSAL_ID --rpc-url $MAINNET_RPC_URL
cast call $TIMELOCK_ADDRESS "getTimestamp(bytes32)" $PROPOSAL_ID --rpc-url $MAINNET_RPC_URL

# Calculate time until execution
EXECUTION_TIME=$(cast call $TIMELOCK_ADDRESS "getTimestamp(bytes32)" $PROPOSAL_ID --rpc-url $MAINNET_RPC_URL)
CURRENT_TIME=$(date +%s)
TIME_REMAINING=$((EXECUTION_TIME - CURRENT_TIME))
echo "Time remaining: $TIME_REMAINING seconds"
```

### Step 7: Execute Upgrade

⚠️ **Anyone can execute after delay expires**

```bash
# Verify proposal is ready
forge script script/ExecuteUpgrade.s.sol:ExecuteUpgrade \
    --rpc-url $MAINNET_RPC_URL \
    --sig "checkProposalStatus(address,bytes32)" \
    $TIMELOCK_ADDRESS \
    $PROPOSAL_ID

# Execute upgrade
export PROPOSAL_ID=$PROPOSAL_ID
export PROPOSAL_TARGET=$PROXY_ADMIN_ADDRESS
export PROPOSAL_DATA=<FROM_PROPOSE_SCRIPT>
export PROPOSAL_SALT=<FROM_PROPOSE_SCRIPT>

forge script script/ExecuteUpgrade.s.sol:ExecuteUpgrade \
    --rpc-url $MAINNET_RPC_URL \
    --ledger \
    --broadcast \
    --sig "run()" \
    -vvvv
```

### Step 8: Post-Upgrade Verification

```bash
# Verify implementation version
NEW_VERSION=$(cast call $PROXY_ADDRESS "getImplementationVersion()" --rpc-url $MAINNET_RPC_URL)
echo "New implementation version: $NEW_VERSION"

# Verify state preservation
TOTAL_SUPPLY=$(cast call $PROXY_ADDRESS "totalSupply()" --rpc-url $MAINNET_RPC_URL)
echo "Total supply after upgrade: $TOTAL_SUPPLY"

# Test core functionality
cast call $PROXY_ADDRESS "paused()" --rpc-url $MAINNET_RPC_URL

# Test new features (V2 specific)
if [ "$NEW_VERSION" = "2" ]; then
    cast call $PROXY_ADDRESS "isV2OrLater()" --rpc-url $MAINNET_RPC_URL
    cast call $PROXY_ADDRESS "getTotalStaked()" --rpc-url $MAINNET_RPC_URL
fi
```

## Post-Upgrade Tasks

### Immediate (Within 30 minutes)
- [ ] **Verify Implementation**: Confirm new version is active
- [ ] **Test Core Functions**: Basic functionality working
- [ ] **Monitor Events**: Check for any error events
- [ ] **Alert Systems**: Confirm monitoring is working
- [ ] **Team Notification**: Inform all stakeholders

### Within 2 Hours
- [ ] **Comprehensive Testing**: Full user journey testing
- [ ] **Performance Monitoring**: Check for gas usage changes
- [ ] **Security Monitoring**: Watch for unusual activity
- [ ] **Documentation Update**: Update contract addresses/ABIs
- [ ] **Community Update**: Announce successful upgrade

### Within 24 Hours
- [ ] **Full Regression Testing**: Ensure no functionality broken
- [ ] **Performance Analysis**: Compare before/after metrics
- [ ] **User Feedback**: Monitor for any user-reported issues
- [ ] **Integration Testing**: Test with dependent systems
- [ ] **Backup Verification**: Confirm all systems operational

## Rollback Procedures

### When to Rollback
- Critical bug discovered in new implementation
- Exploit detected in upgraded functionality
- Significant performance degradation
- Data corruption or loss detected

### Emergency Rollback Process

⚠️ **This requires a new upgrade back to previous implementation**

```bash
# If immediate rollback needed and previous implementation available
PREVIOUS_IMPLEMENTATION=<V1_ADDRESS>

# Propose rollback upgrade
export NEW_IMPLEMENTATION_ADDRESS=$PREVIOUS_IMPLEMENTATION
export UPGRADE_DESCRIPTION="Emergency rollback to V1"

forge script script/ProposeUpgrade.s.sol:ProposeUpgrade \
    --rpc-url $MAINNET_RPC_URL \
    --ledger \
    --broadcast

# For emergency situations, governance may reduce timelock delay
# Execute as soon as delay expires
```

### Pause-First Rollback
```bash
# 1. Immediate pause
cast send $PROXY_ADDRESS "pause()" \
    --rpc-url $MAINNET_RPC_URL \
    --ledger \
    --from $PAUSE_GUARDIAN_ADDRESS

# 2. Assess situation
# 3. Prepare rollback proposal
# 4. Execute rollback
# 5. Test thoroughly before unpause
```

## Emergency Procedures

### Critical Vulnerability Discovered
1. **Immediate Assessment**: Evaluate severity and exploitability
2. **Pause Decision**: Consider immediate pause if actively exploitable
3. **Team Assembly**: Gather core team within 30 minutes
4. **Emergency Patch**: Develop and test fix rapidly
5. **Accelerated Process**: Use minimum timelock delay
6. **Communication**: Prepare transparent stakeholder communication

### Upgrade Transaction Fails
1. **Do Not Retry Immediately**: Investigate failure cause first
2. **Analyze Error**: Review transaction traces and logs
3. **Check Prerequisites**: Verify proposal status and parameters
4. **Team Review**: Assess if issue is environmental or code-related
5. **Fix and Retry**: Address root cause before retry

### Unexpected Behavior Post-Upgrade
1. **Document Behavior**: Record all observations and evidence
2. **Impact Assessment**: Determine user and system impact
3. **Containment**: Consider pause if behavior is harmful
4. **Root Cause Analysis**: Investigate source of behavior
5. **Response Plan**: Develop appropriate fix or rollback plan

## Governance Considerations

### Standard Upgrade Timeline
- **Day -7**: Proposal prepared and reviewed
- **Day -3**: Community notification (if applicable)
- **Day 0**: Proposal submitted to timelock
- **Day +2**: Proposal executable (48h delay)
- **Day +2**: Proposal executed
- **Day +3**: Post-upgrade verification complete

### Emergency Upgrade Timeline
- **Hour 0**: Vulnerability discovered
- **Hour 1**: Team assembled, assessment complete
- **Hour 2**: Emergency implementation deployed and tested
- **Hour 4**: Proposal submitted with reduced delay
- **Hour 8**: Proposal executed (minimum delay)
- **Hour 12**: Post-upgrade verification complete

### Communication Template

```markdown
# Upgrade Notification

## Summary
[Brief description of upgrade purpose and changes]

## Timeline
- Proposal Submitted: [Date/Time]
- Execution Window: [Date/Time]
- Expected Duration: [Duration]

## Changes
- [List of changes and new features]
- [Any breaking changes or migration needed]

## Impact
- [Expected impact on users]
- [Any downtime or service interruption]

## Verification
- Implementation Address: [Address]
- Proposal ID: [ID]
- Audit Report: [Link if available]

## Contact
For questions or concerns: [Contact Information]
```

## Monitoring and Alerts

### Key Metrics to Monitor
- Implementation version number
- Total supply changes
- Unusual transaction patterns
- Gas usage variations
- Error rates and failures
- User activity levels

### Alert Conditions
- Implementation version mismatch
- Unexpected contract pauses
- Large token transfers
- Failed transaction spikes
- Unusual governance activity

### Monitoring Tools
- Block explorer alerts (Etherscan)
- Custom monitoring scripts
- Third-party monitoring services
- Community reporting channels

## Checklist Summary

### Pre-Upgrade
- [ ] New implementation developed and tested
- [ ] Storage compatibility verified
- [ ] Testnet upgrade successful
- [ ] Security review completed
- [ ] Team ready for execution

### During Upgrade
- [ ] Implementation deployed to mainnet
- [ ] Proposal submitted through governance
- [ ] Timelock delay respected
- [ ] Upgrade executed successfully
- [ ] Basic verification completed

### Post-Upgrade
- [ ] Full functionality verified
- [ ] Monitoring systems confirm normal operation
- [ ] Documentation updated
- [ ] Team and stakeholders notified
- [ ] Emergency procedures ready

**Remember: Patience and thoroughness are critical for safe upgrades. Never rush the process.**