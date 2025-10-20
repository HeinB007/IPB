# Pre-Deployment Checklist for IPBMaxV1 Mainnet

## Critical Pre-Deployment Verification

### Environment Setup

- [ ] **Foundry installed and updated**
  ```bash
  forge --version
  # Should be: forge 1.2.3-stable or newer
  ```

- [ ] **Solidity compiler version verified**
  ```bash
  solc --version
  # Should be: 0.8.27+ (project uses 0.8.28)
  ```

- [ ] **Network RPC URL configured**
  - [ ] `POLYGON_MAINNET_RPC_URL` set in environment
  - [ ] RPC endpoint tested and responding
  ```bash
  curl -X POST $POLYGON_MAINNET_RPC_URL \
    -H "Content-Type: application/json" \
    --data '{"jsonrpc":"2.0","method":"eth_chainId","params":[],"id":1}'
  # Should return: {"jsonrpc":"2.0","id":1,"result":"0x89"} (137 in hex)
  ```

- [ ] **Polygonscan API key configured (optional but recommended)**
  - [ ] `POLYGONSCAN_API_KEY` set in environment
  - [ ] API key tested on Polygonscan

### Trezor Hardware Wallet Setup

- [ ] **Trezor device connected and unlocked**
  - [ ] Trezor Suite installed and updated
  - [ ] Firmware up to date
  - [ ] Device PIN entered and verified

- [ ] **Deployer account verified**
  - [ ] Address: `0x3dD07fbDfF955b2706F41866577fA5e3F9974871`
  - [ ] Derivation path confirmed: `m/44'/60'/0'/0/0`
  - [ ] Account accessible via Trezor

- [ ] **Deployer account funded**
  - [ ] Minimum 50 POL recommended for gas
  - [ ] Balance verified on Polygonscan
  ```bash
  # Check balance
  cast balance 0x3dD07fbDfF955b2706F41866577fA5e3F9974871 --rpc-url $POLYGON_MAINNET_RPC_URL
  ```

### Account Address Verification

- [ ] **Business Admin**: `0x8c5aE2A8ea094203235bbe1D9fC0ACBee2cF22CD`
  - [ ] Address confirmed and controlled
  - [ ] Not same as deployer ✓

- [ ] **Media Update Admin**: `0x8c0Ae8E42443a778c90EC9df2673Fe89f50babD7`
  - [ ] Address confirmed and controlled
  - [ ] Not same as business admin ✓
  - [ ] Is an EOA (not contract)

- [ ] **Player One (Genesis)**: `0xe324C26F4bD6554062241b1f5587048e04C505FA`
  - [ ] Address confirmed
  - [ ] Will receive genesis parcel (ID #1)

- [ ] **Fee Recipient**: `0x3dD07fbDfF955b2706F41866577fA5e3F9974871` (Trezor)
  - [ ] Address confirmed as EOA
  - [ ] Will receive all protocol fees
  - [ ] Secure and controlled

- [ ] **TimelockController Address** [REQUIRED]
  - [ ] Already deployed address: `_______________________________________`
  - [ ] Address verified on Polygonscan
  - [ ] Controlled by Gnosis Safe multisig

### Contract Preparation

- [ ] **Source code finalized**
  - [ ] Location: `contracts/IPB_Heavy/IPBMaxV1.sol`
  - [ ] No pending changes
  - [ ] Git commit hash recorded: `_______________________________________`

- [ ] **Contract compiled successfully**
  ```bash
  cd IPB
  forge clean
  forge build contracts/IPB_Heavy/IPBMaxV1.sol --via-ir --force
  ```
  - [ ] No compilation errors
  - [ ] No warnings (or warnings reviewed and acceptable)

- [ ] **Contract size verified**
  ```bash
  forge build --sizes | grep IPBMaxV1
  ```
  - [ ] Size: **30,825 bytes** (< 32,768 bytes Polygon limit) ✓
  - [ ] Percentage: **94.14%** of limit

- [ ] **ABI extracted**
  ```bash
  jq '.abi' out/IPBMaxV1.sol/IPB.json > contracts/IPB_Heavy/mainnet-deployment/IPBMaxV1-ABI.json
  ```
  - [ ] ABI file created successfully
  - [ ] File size reasonable (should be ~100-200KB)

### Testing Verification

- [ ] **All tests passing**
  ```bash
  forge test -vv
  ```
  - [ ] No failing tests
  - [ ] All critical paths covered

- [ ] **Invariant tests passing**
  ```bash
  forge test --match-path "test/invariants/**/*.t.sol" -vv
  ```
  - [ ] All 16 invariant tests passing
  - [ ] No fuzzing failures
  - [ ] No edge cases found

- [ ] **Gas optimization verified**
  ```bash
  forge test --gas-report | grep -A 50 "IPBMaxV1"
  ```
  - [ ] Gas costs reviewed and acceptable
  - [ ] No unexpected gas spikes

### Deployment Script Verification

- [ ] **Deployment script exists**
  - [ ] Location: `script/DeployIPBMaxV1Mainnet.s.sol`
  - [ ] Script reviewed and correct

- [ ] **Deployment script compiles**
  ```bash
  forge build script/DeployIPBMaxV1Mainnet.s.sol
  ```

- [ ] **Addresses in script match configuration**
  - [ ] BUSINESS_ADMIN = `0x8c5aE2A8ea094203235bbe1D9fC0ACBee2cF22CD` ✓
  - [ ] MEDIA_UPDATE_ADMIN = `0x8c0Ae8E42443a778c90EC9df2673Fe89f50babD7` ✓
  - [ ] PLAYER_ONE = `0xe324C26F4bD6554062241b1f5587048e04C505FA` ✓
  - [ ] FEE_RECIPIENT = `0x3dD07fbDfF955b2706F41866577fA5e3F9974871` ✓
  - [ ] DEPLOYER = `0x3dD07fbDfF955b2706F41866577fA5e3F9974871` ✓

### Security Checks

- [ ] **No hardcoded private keys or secrets**
  ```bash
  grep -r "private.*key\|secret\|mnemonic" contracts/IPB_Heavy/IPBMaxV1.sol
  # Should return nothing
  ```

- [ ] **Constructor lock verified**
  - [ ] Line 306-308: `constructor() { _initVersion = type(uint8).max; }` ✓
  - [ ] Prevents direct initialization of implementation

- [ ] **Access controls verified**
  - [ ] `onlyAdmin` modifier present
  - [ ] `onlyEOA` modifier present
  - [ ] `nonReentrant` guards on critical functions

- [ ] **No delegatecall to untrusted contracts**
  ```bash
  grep -n "delegatecall" contracts/IPB_Heavy/IPBMaxV1.sol
  # Should return nothing
  ```

### Documentation Preparation

- [ ] **Deployment folder created**
  - [ ] `contracts/IPB_Heavy/mainnet-deployment/` exists

- [ ] **All deployment files ready**
  - [ ] `DEPLOYMENT_RECORD.md` (template ready)
  - [ ] `IPBMaxV1-ABI.json` (extracted)
  - [ ] `verify-polygonscan.sh` (script ready)
  - [ ] `PRE_DEPLOYMENT_CHECKLIST.md` (this file)
  - [ ] `POST_DEPLOYMENT_CHECKLIST.md` (ready)

- [ ] **Git repository clean**
  ```bash
  git status
  ```
  - [ ] All changes committed
  - [ ] Working directory clean (or only deployment artifacts uncommitted)

### Final Pre-Deployment Confirmation

- [ ] **Team notified of deployment**
  - [ ] Deployment time communicated
  - [ ] Key stakeholders available for support

- [ ] **Backup plan ready**
  - [ ] Emergency contact information available
  - [ ] Rollback procedure documented

- [ ] **Monitoring setup**
  - [ ] Polygonscan bookmarked
  - [ ] Alert system ready (if applicable)

### Deployment Command Ready

```bash
# Navigate to IPB directory
cd /home/neo/Documents/IPB/ipb/IPBMono/IPB

# Run deployment script with Trezor
forge script script/DeployIPBMaxV1Mainnet.s.sol \
  --rpc-url $POLYGON_MAINNET_RPC_URL \
  --ledger \
  --sender 0x3dD07fbDfF955b2706F41866577fA5e3F9974871 \
  --broadcast \
  --verify \
  -vvvv

# Alternative: Manual Trezor derivation path
forge script script/DeployIPBMaxV1Mainnet.s.sol \
  --rpc-url $POLYGON_MAINNET_RPC_URL \
  --ledger \
  --mnemonic-derivation-path "m/44'/60'/0'/0/0" \
  --sender 0x3dD07fbDfF955b2706F41866577fA5e3F9974871 \
  --broadcast \
  -vvvv
```

## Final Checklist

**Before executing deployment, confirm:**

- [ ] All above items checked and verified
- [ ] Trezor device connected and ready
- [ ] Network RPC responding
- [ ] Deployer account funded
- [ ] All addresses confirmed correct
- [ ] Team ready and standing by
- [ ] Deployment record template ready to fill

---

**Checklist Completed By**: `_______________________`
**Date**: `_______________________`
**Time (UTC)**: `_______________________`

**Proceed to deployment?** ☐ YES / ☐ NO

**If NO, reason**: `_______________________________________`

---

## Quick Reference

### Critical Addresses
```
Deployer (Trezor):    0x3dD07fbDfF955b2706F41866577fA5e3F9974871
Business Admin:       0x8c5aE2A8ea094203235bbe1D9fC0ACBee2cF22CD
Media Update Admin:   0x8c0Ae8E42443a778c90EC9df2673Fe89f50babD7
Player One:           0xe324C26F4bD6554062241b1f5587048e04C505FA
Fee Recipient:        0x3dD07fbDfF955b2706F41866577fA5e3F9974871
```

### Network Details
```
Network:   Polygon PoS Mainnet
Chain ID:  137
RPC:       $POLYGON_MAINNET_RPC_URL (environment variable)
Explorer:  https://polygonscan.com
```

### Emergency Contacts
```
Lead Developer:  [TO BE FILLED]
DevOps:          [TO BE FILLED]
Security:        [TO BE FILLED]
```
