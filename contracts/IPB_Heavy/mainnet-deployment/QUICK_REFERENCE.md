# IPBMaxV1 Deployment Quick Reference

## One-Page Cheat Sheet for Polygon PoS Mainnet Deployment

### 🔑 Critical Addresses
```
Deployer (Trezor):    0x3dD07fbDfF955b2706F41866577fA5e3F9974871
Business Admin:       0x8c5aE2A8ea094203235bbe1D9fC0ACBee2cF22CD
Media Update Admin:   0x8c0Ae8E42443a778c90EC9df2673Fe89f50babD7
Player One (Genesis): 0xe324C26F4bD6554062241b1f5587048e04C505FA
Fee Recipient:        0x3dD07fbDfF955b2706F41866577fA5e3F9974871
```

### 📝 Essential Info
- **Network**: Polygon PoS Mainnet (Chain ID: 137)
- **Contract**: IPBMaxV1 (IPB)
- **Size**: 30,825 bytes (94% of 32KB limit)
- **Compiler**: Solidity 0.8.28 (optimizer: 1 run, via-ir)

### ⚡ Quick Deploy Commands

**1. Build Contract**
```bash
cd IPB
forge build contracts/IPB_Heavy/IPBMaxV1.sol --force --via-ir
```

**2. Deploy to Mainnet (Trezor)**
```bash
forge script script/DeployIPBMaxV1Mainnet.s.sol \
  --rpc-url $POLYGON_MAINNET_RPC_URL \
  --ledger \
  --sender 0x3dD07fbDfF955b2706F41866577fA5e3F9974871 \
  --broadcast \
  --verify \
  -vvvv
```

**3. Verify on Polygonscan**
```bash
cd contracts/IPB_Heavy/mainnet-deployment
./verify-polygonscan.sh [IMPLEMENTATION_ADDRESS]
```

### 📋 Before You Deploy
- [ ] Trezor connected, unlocked, and funded (50+ POL)
- [ ] `$POLYGON_MAINNET_RPC_URL` environment variable set
- [ ] All addresses verified in PRE_DEPLOYMENT_CHECKLIST.md
- [ ] Contract built successfully
- [ ] All tests passing

### ✅ After You Deploy
- [ ] Record implementation address: `_______________________`
- [ ] Record transaction hash: `_______________________`
- [ ] Verify on Polygonscan
- [ ] Fill DEPLOYMENT_RECORD.md
- [ ] Complete POST_DEPLOYMENT_CHECKLIST.md

### 🔍 Verify Deployment Success
```bash
# Check on Polygonscan
https://polygonscan.com/address/[IMPLEMENTATION_ADDRESS]

# Verify contract functions
cast call [IMPL_ADDR] "name()(string)" --rpc-url $POLYGON_MAINNET_RPC_URL
# Should return: "Interplanetary Billboard"

cast call [IMPL_ADDR] "version()(string)" --rpc-url $POLYGON_MAINNET_RPC_URL
# Should return: "IPB_v1"
```

### 💰 Default Fees (Configurable by Admin)
| Operation | Fee |
|-----------|-----|
| Media Update | 1.0 POL |
| Sale | 2% |
| Rent | 2% |
| Merge | 4.0 POL |
| Subdivide | 4.0 POL |
| Offer Creation | 2.0 POL |
| Listing | 1.0 POL |
| Rental Proposal | 1.0 POL |

### 🎯 System Constants
- Canvas: 8192 × 8192
- Min Parcel: 8 × 8
- Max Parcels: 1,048,576
- Max Price: 5,000,000 POL

### 🆘 Troubleshooting

**"Ledger device not found"**
→ Ensure Trezor is connected, unlocked, Ethereum app running

**"Insufficient funds"**
→ Fund deployer account: 0x3dD07fbDfF955b2706F41866577fA5e3F9974871

**"Verification failed"**
→ Wait 5 minutes for Polygonscan indexing, then retry

**"Contract too large"**
→ Current size OK (30,825 < 32,768 bytes)

### 📂 Deployment Files Location
```
contracts/IPB_Heavy/mainnet-deployment/
├── README.md                     ← Start here
├── DEPLOYMENT_SUMMARY.txt        ← Quick overview
├── DEPLOYMENT_RECORD.md          ← Fill during/after deployment
├── PRE_DEPLOYMENT_CHECKLIST.md   ← Complete before deploying
├── POST_DEPLOYMENT_CHECKLIST.md  ← Complete after deploying
├── DEPLOYMENT_CONFIGURATION.md   ← All parameters explained
├── IPBMaxV1-ABI.json             ← Contract ABI
└── verify-polygonscan.sh         ← Verification script
```

### 🔐 Security Checklist
- [x] Hardware wallet (Trezor) required
- [x] Constructor lock prevents direct initialization
- [x] No private keys in code
- [x] Fee recipient is EOA
- [x] All access controls verified

### 🚀 Next Steps After Implementation
1. Deploy TransparentUpgradeableProxy
2. Initialize via proxy
3. Set media update admin
4. Update frontend & subgraph
5. Test on mainnet

### 📞 Resources
- **Polygonscan**: https://polygonscan.com
- **Polygon Docs**: https://docs.polygon.technology/
- **Foundry**: https://book.getfoundry.sh/

### 🔗 Useful Links After Deployment
```
Implementation: https://polygonscan.com/address/[IMPL_ADDR]
TX Hash:        https://polygonscan.com/tx/[TX_HASH]
```

---
**Last Updated**: 2025-10-11  
**Status**: Ready for Deployment
