# Deployment Runbook

## Overview
This runbook provides step-by-step instructions for deploying the transparent proxy governance stack to production.

## Prerequisites

### Required Tools
- Foundry (latest version)
- Node.js 18+
- Git
- Hardware wallet (Ledger/Trezor) for mainnet
- Access to secure key management system

### Required Information
- Gnosis Safe multisig address (pre-deployed)
- Pause Guardian address (hardware wallet)
- Emergency Admin address (hardware wallet/multisig)
- Mainnet RPC URL (Alchemy/Infura)
- Etherscan API key for verification

### Environment Setup
Create `.env` file with required variables:
```bash
# Network Configuration
MAINNET_RPC_URL=https://eth-mainnet.alchemyapi.io/v2/YOUR_KEY
SEPOLIA_RPC_URL=https://eth-sepolia.alchemyapi.io/v2/YOUR_KEY
ETHERSCAN_API_KEY=YOUR_ETHERSCAN_KEY

# Governance Configuration
GNOSIS_SAFE_ADDRESS=0x1234567890123456789012345678901234567890
PAUSE_GUARDIAN_ADDRESS=0x2345678901234567890123456789012345678901
EMERGENCY_ADMIN_ADDRESS=0x3456789012345678901234567890123456789012

# Deployment Configuration
TIMELOCK_DELAY=172800  # 48 hours in seconds
INITIAL_SUPPLY=1000000000000000000000000  # 1M tokens in wei
TOKEN_NAME="MyProject Token"
TOKEN_SYMBOL="MPT"

# Security
PRIVATE_KEY=0x...  # Deployer private key (use hardware wallet for mainnet)
```

## Pre-Deployment Checklist

### ✅ Security Review
- [ ] All contracts audited by reputable security firm
- [ ] Audit findings addressed and verified
- [ ] Internal security review completed
- [ ] Storage layout validated by OpenZeppelin plugin
- [ ] Slither analysis shows zero high/medium findings
- [ ] All tests pass with >95% coverage

### ✅ Governance Setup
- [ ] Gnosis Safe multisig deployed and configured
- [ ] Multisig signers identified and hardware wallets ready
- [ ] Pause Guardian hardware wallet configured
- [ ] Emergency Admin setup (separate from deployer)
- [ ] Timelock delay confirmed (recommended: 48+ hours)

### ✅ Technical Validation
- [ ] Testnet deployment completed successfully
- [ ] Upgrade path tested on testnet
- [ ] Emergency procedures rehearsed
- [ ] Gas estimates calculated
- [ ] Contract size under 24KB limit

### ✅ Operational Readiness
- [ ] Monitoring infrastructure ready
- [ ] Alert systems configured
- [ ] Documentation updated
- [ ] Team notified of deployment schedule
- [ ] Emergency contacts available

## Testnet Deployment (Sepolia)

### Step 1: Deploy to Testnet
```bash
# Load environment
source .env

# Deploy to Sepolia
forge script script/Deploy.s.sol:Deploy \
    --rpc-url $SEPOLIA_RPC_URL \
    --broadcast \
    --verify \
    --etherscan-api-key $ETHERSCAN_API_KEY \
    -vvvv
```

### Step 2: Verify Testnet Deployment
```bash
# Check deployment addresses
forge script script/Deploy.s.sol:Deploy \
    --rpc-url $SEPOLIA_RPC_URL \
    --sig "getDeploymentResult()" \
    --broadcast

# Test basic functionality
cast call <PROXY_ADDRESS> "totalSupply()" --rpc-url $SEPOLIA_RPC_URL
cast call <PROXY_ADDRESS> "getImplementationVersion()" --rpc-url $SEPOLIA_RPC_URL
```

### Step 3: Test Governance Functions
```bash
# Test pause functionality
cast send <PROXY_ADDRESS> "pause()" \
    --rpc-url $SEPOLIA_RPC_URL \
    --from $PAUSE_GUARDIAN_ADDRESS

# Test unpause
cast send <PROXY_ADDRESS> "unpause()" \
    --rpc-url $SEPOLIA_RPC_URL \
    --from $PAUSE_GUARDIAN_ADDRESS
```

### Step 4: Rehearse Upgrade Process
```bash
# Deploy V2 implementation
forge create contracts/implementation/MyProjectV2.sol:MyProjectV2 \
    --rpc-url $SEPOLIA_RPC_URL \
    --private-key $PRIVATE_KEY

# Propose upgrade (through multisig simulation)
forge script script/ProposeUpgrade.s.sol:ProposeUpgrade \
    --rpc-url $SEPOLIA_RPC_URL \
    --broadcast
```

## Mainnet Deployment

⚠️ **CRITICAL: Use hardware wallet for all mainnet transactions**

### Step 1: Final Security Check
```bash
# Run full test suite
forge test --gas-report

# Run security analysis
slither . --config-file slither.config.json

# Verify no high/medium findings
echo "✅ All security checks must pass before proceeding"
```

### Step 2: Deploy Implementation Contracts
```bash
# Deploy V1 implementation
forge create contracts/implementation/MyProjectV1.sol:MyProjectV1 \
    --rpc-url $MAINNET_RPC_URL \
    --ledger \
    --verify \
    --etherscan-api-key $ETHERSCAN_API_KEY

# Record implementation address
IMPLEMENTATION_V1_ADDRESS=<DEPLOYMENT_ADDRESS>
echo "V1 Implementation: $IMPLEMENTATION_V1_ADDRESS"
```

### Step 3: Deploy Governance Stack
```bash
# Deploy complete governance stack
forge script script/Deploy.s.sol:Deploy \
    --rpc-url $MAINNET_RPC_URL \
    --ledger \
    --broadcast \
    --verify \
    --etherscan-api-key $ETHERSCAN_API_KEY \
    --gas-estimate-multiplier 120 \
    -vvvv
```

### Step 4: Immediate Post-Deployment Verification
```bash
# Get deployment addresses
PROXY_ADDRESS=<FROM_DEPLOYMENT_OUTPUT>
TIMELOCK_ADDRESS=<FROM_DEPLOYMENT_OUTPUT>
PROXY_ADMIN_ADDRESS=<FROM_DEPLOYMENT_OUTPUT>

# Verify proxy setup
cast call $PROXY_ADDRESS "getImplementationVersion()" --rpc-url $MAINNET_RPC_URL
cast call $PROXY_ADDRESS "totalSupply()" --rpc-url $MAINNET_RPC_URL
cast call $PROXY_ADDRESS "hasRole(bytes32,address)" \
    "0x0000000000000000000000000000000000000000000000000000000000000000" \
    $TIMELOCK_ADDRESS \
    --rpc-url $MAINNET_RPC_URL

# Verify timelock setup
cast call $TIMELOCK_ADDRESS "getMinDelay()" --rpc-url $MAINNET_RPC_URL
cast call $TIMELOCK_ADDRESS "hasRole(bytes32,address)" \
    "0xb09aa5aeb3702cfd50b6b62bc4532604938f21248a27a1d5ca736082b6819cc1" \
    $GNOSIS_SAFE_ADDRESS \
    --rpc-url $MAINNET_RPC_URL

# Verify ProxyAdmin setup
cast call $PROXY_ADMIN_ADDRESS "owner()" --rpc-url $MAINNET_RPC_URL
```

### Step 5: Test Critical Functions
```bash
# Test pause functionality (from Pause Guardian)
echo "Testing pause function..."
cast send $PROXY_ADDRESS "pause()" \
    --rpc-url $MAINNET_RPC_URL \
    --ledger \
    --from $PAUSE_GUARDIAN_ADDRESS

# Verify paused state
PAUSED=$(cast call $PROXY_ADDRESS "paused()" --rpc-url $MAINNET_RPC_URL)
echo "Paused state: $PAUSED"

# Unpause
cast send $PROXY_ADDRESS "unpause()" \
    --rpc-url $MAINNET_RPC_URL \
    --ledger \
    --from $PAUSE_GUARDIAN_ADDRESS
```

## Post-Deployment Tasks

### Immediate (Within 1 Hour)
- [ ] **Contract Verification**: All contracts verified on Etherscan
- [ ] **Functionality Test**: Basic proxy functionality confirmed
- [ ] **Governance Test**: Pause/unpause functionality tested
- [ ] **Monitoring Setup**: Alert systems activated
- [ ] **Team Notification**: All stakeholders informed of addresses

### Within 24 Hours
- [ ] **Documentation Update**: All deployment addresses documented
- [ ] **Multisig Test**: Test transaction through Gnosis Safe
- [ ] **Emergency Procedures**: Confirm emergency contacts are available
- [ ] **Community Announcement**: If applicable, announce deployment
- [ ] **Integration Testing**: Test with any dependent systems

### Within 1 Week
- [ ] **Comprehensive Testing**: Full user journey testing
- [ ] **Performance Monitoring**: Gas usage and performance metrics
- [ ] **Security Monitoring**: No unusual activity detected
- [ ] **Backup Procedures**: Confirm all backup systems working
- [ ] **Incident Response**: Team ready for any issues

## Emergency Procedures

### If Deployment Fails
1. **STOP**: Do not retry immediately
2. **Analyze**: Determine root cause of failure
3. **Document**: Record all error messages and transaction hashes
4. **Team Meeting**: Gather core team to assess situation
5. **Fix**: Address root cause before retry
6. **Retest**: Full testnet deployment before mainnet retry

### If Critical Issue Discovered Post-Deployment
1. **Immediate Pause**: Execute pause function from Pause Guardian
2. **Team Assembly**: Notify all team members immediately
3. **Assessment**: Evaluate severity and impact
4. **Communication**: Prepare stakeholder communications
5. **Response Plan**: Execute appropriate response (patch, upgrade, etc.)

## Deployment Artifacts

### Save These Files
- Deployment transaction hashes
- All contract addresses
- ABI files for all contracts
- Verification links (Etherscan)
- Environmental configuration used
- Deployment script outputs

### Documentation Updates
- Update README.md with contract addresses
- Update frontend/SDK with new addresses
- Update monitoring scripts with new addresses
- Archive deployment logs for audit trail

## Contact Information

### Emergency Contacts
- **Lead Developer**: [Contact Info]
- **Security Lead**: [Contact Info]
- **Operations Lead**: [Contact Info]
- **External Auditor**: [Contact Info]

### Service Providers
- **RPC Provider**: [Support Contact]
- **Monitoring Service**: [Support Contact]
- **Multisig Service**: [Support Contact]

## Checklist Summary

Pre-deployment:
- [ ] All security checks passed
- [ ] Testnet deployment successful
- [ ] Emergency procedures rehearsed
- [ ] Team ready and available

Deployment:
- [ ] Implementation contract deployed
- [ ] Governance stack deployed
- [ ] All addresses verified
- [ ] Basic functionality tested

Post-deployment:
- [ ] Monitoring activated
- [ ] Documentation updated
- [ ] Team notified
- [ ] Emergency procedures ready

**🚨 REMEMBER: Never rush a mainnet deployment. Better to delay than to deploy with issues.**