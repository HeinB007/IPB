# IPBMaxV1 Polygon PoS Mainnet Deployment Package

This folder contains all documentation, scripts, and artifacts for deploying IPBMaxV1 to Polygon PoS mainnet.

## 📁 Folder Contents

| File | Purpose |
|------|---------|
| **DEPLOYMENT_RECORD.md** | Complete deployment record with all addresses, tx hashes, and configuration |
| **DEPLOYMENT_CONFIGURATION.md** | Comprehensive reference of all config parameters, fees, and addresses |
| **PRE_DEPLOYMENT_CHECKLIST.md** | Checklist to complete before deployment |
| **POST_DEPLOYMENT_CHECKLIST.md** | Checklist for post-deployment verification and setup |
| **IPBMaxV1-ABI.json** | Extracted contract ABI for frontend/subgraph integration |
| **verify-polygonscan.sh** | Automated Polygonscan verification script |
| **deployed-addresses.env** | Auto-generated file with deployment addresses (created during deployment) |
| **deployment-broadcast.json** | Copy of Foundry broadcast log (created post-deployment) |
| **README.md** | This file |

## 🚀 Quick Start

### 1. Pre-Deployment

Review and complete the pre-deployment checklist:

```bash
# Review checklist
cat PRE_DEPLOYMENT_CHECKLIST.md

# Key items to verify:
# - Trezor connected and funded
# - RPC endpoint configured
# - All addresses confirmed
# - Contract built and tested
```

### 2. Deploy Implementation Contract

```bash
# From IPB directory
forge script script/DeployIPBMaxV1Mainnet.s.sol \
  --rpc-url $POLYGON_MAINNET_RPC_URL \
  --ledger \
  --sender 0x3dD07fbDfF955b2706F41866577fA5e3F9974871 \
  --broadcast \
  --verify \
  -vvvv
```

**Trezor will prompt for approval** - verify all details before confirming.

### 3. Verify on Polygonscan

If auto-verification didn't work:

```bash
cd contracts/IPB_Heavy/mainnet-deployment
./verify-polygonscan.sh [IMPLEMENTATION_ADDRESS]
```

### 4. Complete Post-Deployment Checklist

```bash
cat POST_DEPLOYMENT_CHECKLIST.md

# Fill in DEPLOYMENT_RECORD.md with:
# - Implementation address
# - Transaction hash
# - Block number
# - Gas costs
```

### 5. Update Configuration Files

- Update `DEPLOYMENT_RECORD.md` with all deployment details
- Save ABI to frontend: `cp IPBMaxV1-ABI.json ../../../frontEnd/vue-app/src/abis/`
- Update subgraph configuration with new address

## 📋 Deployment Overview

### What Gets Deployed

**IPBMaxV1 Implementation Contract**:
- Contract: `contracts/IPB_Heavy/IPBMaxV1.sol`
- Size: 30,825 bytes (within 32KB Polygon limit ✅)
- Compiler: Solidity 0.8.28
- Optimizer: Enabled (1 run, via-ir)

**Constructor Lock**:
- Implementation is locked and cannot be initialized directly
- Must be used via TransparentUpgradeableProxy

### What Doesn't Get Deployed (Yet)

- **TransparentUpgradeableProxy** - Deploy separately using existing scripts
- **ProxyAdmin** - Created automatically with proxy
- **TimelockController** - Already deployed (address needed)

### Key Addresses

```
Deployer (Trezor):    0x3dD07fbDfF955b2706F41866577fA5e3F9974871
Business Admin:       0x8c5aE2A8ea094203235bbe1D9fC0ACBee2cF22CD
Media Update Admin:   0x8c0Ae8E42443a778c90EC9df2673Fe89f50babD7
Player One (Genesis): 0xe324C26F4bD6554062241b1f5587048e04C505FA
Fee Recipient:        0x3dD07fbDfF955b2706F41866577fA5e3F9974871
```

## 🔐 Security Notes

### Hardware Wallet (Trezor)

- **Required** for deployment
- Firmware must be up to date
- Derivation path: `m/44'/60'/0'/0/0` (standard Ethereum)
- Device will show all transaction details for approval

### Constructor Lock

The implementation contract uses a constructor lock:

```solidity
constructor() {
    _initVersion = type(uint8).max;  // Locks implementation
}
```

This prevents:
- Direct initialization of the implementation
- Implementation being used without proxy
- Potential security exploits

### Access Control

- **Business Admin**: Can set fees, pause contract, configure parameters
- **Media Update Admin**: Can approve/reject media updates only
- **Proxy Admin** (TimelockController): Can upgrade implementation (48h delay + multisig)

## 📊 Contract Specifications

### Compiler Configuration

```toml
solc_version = "0.8.28"
optimizer = true
optimizer_runs = 1
via_ir = true
code_size_limit = 32768  # 32KB
```

### Default Fee Structure

| Fee | Amount |
|-----|--------|
| Media Update | 1.0 POL |
| Sale Fee | 2% |
| Rent Fee | 2% |
| Merge Fee | 4.0 POL |
| Subdivide Fee | 4.0 POL |
| Offer Creation | 2.0 POL |
| Listing | 1.0 POL |
| Rental Proposal | 1.0 POL |
| Min Fee | 0.2 POL |

### System Constants

| Constant | Value |
|----------|-------|
| Canvas Size | 8192 × 8192 |
| Min Parcel Size | 8 × 8 |
| Max Parcels | 1,048,576 |
| Max Price | 5,000,000 POL |
| Max List Duration | 90 days |
| Max Rent Days | 365 days |

## 🔍 Verification

### Polygonscan Verification

After deployment, verify the contract on Polygonscan:

```bash
./verify-polygonscan.sh [IMPLEMENTATION_ADDRESS]
```

**Or manually**:
1. Go to https://polygonscan.com/address/[ADDRESS]#code
2. Click "Verify and Publish"
3. Select "Solidity (Single file)"
4. Compiler: v0.8.28
5. Optimization: Yes (1 runs)
6. Via IR: Yes
7. Upload flattened source or use API

### Expected Verification Output

- ✅ Contract name: IPB
- ✅ Compiler version: 0.8.28
- ✅ Optimization: Enabled (1 run)
- ✅ Via IR: Enabled
- ✅ Contract size: 30,825 bytes
- ✅ ABI matches exported ABI

## 📦 Integration

### Frontend Integration

1. **Copy ABI**:
   ```bash
   cp IPBMaxV1-ABI.json ../../../frontEnd/vue-app/src/abis/ABI.json
   ```

2. **Update constants** in `frontEnd/vue-app/src/utils/constants.ts`:
   ```typescript
   export const IMPLEMENTATION_ADDRESS = "[DEPLOYED_ADDRESS]";
   export const PROXY_ADDRESS = "[PROXY_ADDRESS]"; // After proxy deployment
   export const CHAIN_ID = 137; // Polygon mainnet
   ```

3. **Update provider** in `providerManager.ts`:
   ```typescript
   const POLYGON_RPC = process.env.VITE_POLYGON_RPC_URL;
   ```

### Subgraph Integration

1. **Update subgraph.yaml**:
   ```yaml
   dataSources:
     - kind: ethereum/contract
       name: IPB
       network: matic  # Polygon mainnet
       source:
         address: "[PROXY_ADDRESS]"  # Use proxy, not implementation
         abi: IPB
         startBlock: [DEPLOYMENT_BLOCK]
   ```

2. **Deploy subgraph**:
   ```bash
   cd subgraph
   graph deploy --network matic ipb-mainnet
   ```

## 🆘 Troubleshooting

### Deployment Fails

**Error**: "Insufficient funds"
- **Solution**: Fund deployer account with more POL

**Error**: "Ledger device not found"
- **Solution**: Ensure Trezor is connected, unlocked, and Ethereum app is running

**Error**: "Transaction underpriced"
- **Solution**: Gas price too low, wait and retry with higher gas

### Verification Fails

**Error**: "Contract source code not found"
- **Solution**: Wait a few minutes for Polygonscan to index, then retry

**Error**: "Bytecode mismatch"
- **Solution**: Ensure compiler settings match exactly (via-ir, optimizer runs)

**Error**: "Rate limit exceeded"
- **Solution**: Set POLYGONSCAN_API_KEY environment variable

### Contract Too Large

**Error**: "Contract exceeds code size limit"
- **Current size**: 30,825 bytes
- **Limit**: 32,768 bytes
- **Status**: ✅ Within limit (1,943 bytes headroom)

If this error occurs:
1. Review recent changes that increased size
2. Consider removing unused code
3. Optimize function visibility (external vs public)
4. Consider splitting functionality (requires redesign)

## 📞 Support

### Documentation

- **Deployment Record**: `DEPLOYMENT_RECORD.md` - Complete deployment documentation
- **Configuration**: `DEPLOYMENT_CONFIGURATION.md` - All parameters and settings
- **Checklists**: `PRE_DEPLOYMENT_CHECKLIST.md` and `POST_DEPLOYMENT_CHECKLIST.md`

### Resources

- **Polygon Docs**: https://docs.polygon.technology/
- **Polygonscan**: https://polygonscan.com
- **Foundry Book**: https://book.getfoundry.sh/
- **OpenZeppelin**: https://docs.openzeppelin.com/upgrades-plugins/

### Emergency Contacts

- Lead Developer: [TO BE FILLED]
- DevOps: [TO BE FILLED]
- Security: [TO BE FILLED]

## ✅ Deployment Completion Checklist

After deployment, ensure:

- [ ] Implementation deployed and address recorded
- [ ] Transaction hash saved
- [ ] Contract verified on Polygonscan
- [ ] ABI saved and copied to frontend
- [ ] DEPLOYMENT_RECORD.md fully completed
- [ ] deployed-addresses.env file exists with all addresses
- [ ] Post-deployment checklist completed
- [ ] Team notified of successful deployment
- [ ] Proxy deployment planned (next step)

## 🔜 Next Steps

1. **Deploy TransparentUpgradeableProxy** (if not done)
   - Point to deployed implementation
   - Configure with TimelockController
   - Initialize with correct parameters

2. **Initialize Contract via Proxy**
   - Set business admin
   - Create genesis parcel
   - Configure fee recipient

3. **Set Media Update Admin**
   - Call `setMediaUpdateAdmin()` via proxy

4. **Update Frontend & Subgraph**
   - Deploy with new addresses
   - Test all functionality

5. **Monitor & Maintain**
   - Watch Polygonscan for activity
   - Track gas costs
   - Plan future upgrades if needed

---

**Created**: 2025-10-11
**Network**: Polygon PoS Mainnet (Chain ID: 137)
**Contract**: IPBMaxV1 Implementation
**Status**: Ready for Deployment
