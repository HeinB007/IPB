# IPB Deployment Test Results

## Polygon Mainnet Deployment – October 12, 2025

**Status**: ✅ **DEPLOYED & VERIFIED**  
**Network**: Polygon PoS (Chain ID 137)  
**Deployer (Trezor)**: `0x3dD07fbDfF955b2706F41866577fA5e3F9974871`

### On-chain Addresses

| Component | Address | Notes |
|-----------|---------|-------|
| Proxy | `0x1B148863941cb0daf252169DB627D59A659a89a7` | `DeployIPBMaxTransparentUpgradeableProxy` |
| ProxyAdmin | `0x17fC07485D738ab7e34b16D6DBB25E0Ae98e5c21` | Owned by Timelock |
| Implementation (V1) | `0x835521b19106FA34853E102573fe23c01f678c3A` | Pre-existing, verified |
| Timelock Controller | `0xf382df26DC2B6Abda1356e710B86c6AF66c5aE05` | Owns ProxyAdmin |

### Deployment Transaction

- Tx hash: `0x6e651c9f3b14b28d685b43b4bff636eea3e3ffaf2b91110775248b72ff8eb467`
- Block: `0x49f909d` (Polygon #77566077)
- Emits:
  - `ProxyDeployed(admin=0x17fC…e5c21, implementation=0x8355…c3A)`
  - `OwnershipTransferred` (ProxyAdmin owner = Timelock)
  - `InitialParcelCreated` & `Transfer` for token ID 1

### Post-Deployment Transactions

| Purpose | Tx Hash | Result |
|---------|---------|--------|
| Fee schedule (4/4/2 POL) | `0x4a07eef51e136bee58688ba235baf3c602d66fcd9bec0ed90e6b62981d3bd2af` | `setFees(200,200,4e18,4e18,2e18,1e18,0.2e18,1e18,1e18)` |

### Storage Verification (cast)

- `proxyAdmin()` → `0x17fC07485D738ab7e34b16D6DBB25E0Ae98e5c21`
- `ProxyAdmin.owner()` → `0xf382df26DC2B6Abda1356e710B86c6AF66c5aE05`
- `currentImplementation()` → `0x835521b19106FA34853E102573fe23c01f678c3A`
- `admin()` → `0x8c5aE2A8ea094203235bbe1D9fC0ACBee2cF22CD`
- `feeRecipient()` → `0xdC9014E2a5137A099cdBF9655A81E3eCEF31e53D`
- `mediaUpdateAdmin()` → `0x8c0Ae8E42443a778c90EC9df2673Fe89f50babD7`
- `ownerOf(1)` → `0xe324C26F4bD6554062241b1f5587048e04C505FA`
- `version()` → `"IPB_v1"`
- `mergeFeeNative()` / `subdivideFeeNative()` → `4e18`
- `offerCreationFeeNative()` → `2e18`
- Timelock `getMinDelay()` → `400`

### Explorer Verification

- Proxy verified: https://polygonscan.com/address/0x1B148863941cb0daf252169DB627D59A659a89a7#code
- ProxyAdmin verified: https://polygonscan.com/address/0x17fC07485D738ab7e34b16D6DBB25E0Ae98e5c21#code
- Implementation V1 verified previously at https://polygonscan.com/address/0x835521b19106FA34853E102573fe23c01f678c3A#code

---

# IPB Local Deployment Test Results

## Test Summary

**Date**: September 29, 2025
**Status**: ✅ **ALL TESTS PASSED**
**Deployment Type**: IPBMax Transparent Proxy to Anvil (Foundry local node)

## Deployed Addresses

| Component | Address |
|-----------|---------|
| **Proxy (USE THIS)** | `0x9fE46736679d2D9a65F0992F2272dE9f3c7fa6e0` |
| Implementation | `0x5FbDB2315678afecb367f032d93F642f64180aa3` |
| ProxyAdmin | `0x75537828f2ce51be7289709686A69CbFDbB714F1` |
| Timelock | `0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512` |

## Critical Finding: Code Size Limit

**Issue**: IPBMaxV1 contract is ~30KB, which exceeds Ethereum's EIP-170 limit of 24KB.

**Solution**:
- Polygon PoS supports 32KB contracts
- Must use `--code-size-limit 32768` flag with forge script
- Must use `--code-size-limit 32768` flag with anvil

## Verification Tests

### ✅ Test 1: Contract Existence
Contract bytecode exists at proxy address

### ✅ Test 2: Contract Name
Returns: "Interplanetary Billboard"

### ✅ Test 3: Contract Symbol
Returns: "IPB"

### ✅ Test 4: Total Supply
Returns: 1 (genesis parcel as expected)

### ✅ Test 5: Genesis Parcel Owner
- Owner: `0x70997970C51812dc3A010C7d01b50e0d17dc79C8`
- Matches PLAYER_ONE from configuration ✅

### ✅ Test 6: Pause State
Contract is not paused (active)

### ✅ Test 7: Genesis Parcel Details
Successfully retrieved parcel #1 data:
- Name: "Genesis Parcel"
- Description: "The original 8192x8192 parcel."
- Coordinates: (0,0) to (8192,8192)
- State: ACTIVE_AVAILABLE (1)

### ✅ Test 8: IPBMax exec() Function
Function exists and validates input (reverts on invalid params as expected)

## Deployment Command (Working)

```bash
forge script script/DeployIPBProxy.s.sol:DeployIPBProxy \
    --rpc-url http://localhost:8545 \
    --private-key 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80 \
    --broadcast \
    --code-size-limit 32768 \
    --legacy \
    -vv
```

## Anvil Configuration (Required)

```bash
anvil \
    --chain-id 31337 \
    --port 8545 \
    --code-size-limit 32768 \
    --accounts 10 \
    --balance 10000
```

**Important**: The `--code-size-limit 32768` flag is REQUIRED on both Anvil and forge script.

## Gas Usage

- Implementation deployment: 6,721,488 gas
- Timelock deployment: 8,107,267 gas
- Proxy deployment: 8,994,622 gas
- **Total**: 23,823,377 gas (~0.023 POL at 1 gwei)

## Frontend Integration

### Update .env file:
```bash
CONTRACT_ADDRESS=0x9fE46736679d2D9a65F0992F2272dE9f3c7fa6e0
RPC_URL=http://localhost:8545
PRIVATE_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
```

### Generate ABI:
```bash
cd IPB
forge build contracts/IPB_Heavy/IPBMaxV1.sol
jq '.abi' out/IPBMaxV1.sol/IPB.json > ../ABI.json
cp ../ABI.json ../frontEnd/vue-app/src/abis/
```

## Test Accounts

| Account | Address | Balance | Role |
|---------|---------|---------|------|
| #0 | 0xf39Fd...2266 | 10,000 POL | Deployer, App Owner |
| #1 | 0x70997...79C8 | 10,000 POL | Genesis Parcel Owner (PLAYER_ONE) |
| #2 | 0x3C44C...93BC | 10,000 POL | Fee Recipient |
| #3 | 0x90F79...3b906 | 10,000 POL | Governance (Proposer/Executor) |

## Scripts Updated

1. ✅ `start-anvil.sh` - Added `--code-size-limit 32768`
2. ✅ `deploy-local.sh` - Added `--code-size-limit 32768` to forge script
3. ✅ `verify-local-deployment.sh` - Working perfectly

## Conclusion

The **pure Foundry deployment system works perfectly** with the following requirements:

1. **Anvil must be started with**: `--code-size-limit 32768`
2. **forge script must include**: `--code-size-limit 32768`
3. Environment variables must be properly exported before running forge script

The IPBMax transparent proxy architecture is now fully deployable and verified on local Anvil for development and testing.

## Frontend Integration

### ✅ Configuration Updated

Updated frontend configuration to use the deployed proxy contract:

| Configuration File | Parameter | Value |
|-------------------|-----------|-------|
| `.env.development` | `VITE_CONTRACT_ADDRESS` | `0x9fE46736679d2D9a65F0992F2272dE9f3c7fa6e0` |
| ABI File | `src/abis/ABI.json` | IPBMaxV1 (138 entries) ✅ Already up-to-date |

### ✅ Connection Tests Passed

Created and ran `test-frontend-connection.sh` to verify frontend can read contract data:

1. ✅ Contract Name: "Interplanetary Billboard"
2. ✅ Contract Symbol: "IPB"
3. ✅ Total Supply: 1 (genesis parcel)
4. ✅ Genesis Parcel Owner: 0x70997970C51812dc3A010C7d01b50e0d17dc79C8 (PLAYER_ONE)
5. ✅ Contract Paused State: false (active)
6. ✅ Genesis Parcel Details: Retrieved successfully

### Frontend Startup Instructions

```bash
cd frontEnd/vue-app
npm run dev
```

**MetaMask Configuration**: See [METAMASK_SETUP.md](./METAMASK_SETUP.md) for complete setup instructions.

**Quick Start**:
- **Seed Phrase**: `test test test test test test test test test test test junk`
- **Primary Test Account (PLAYER_ONE)**: Account #1 - `0x70997970C51812dc3A010C7d01b50e0d17dc79C8`
- **Secondary Test Account (BUYER)**: Account #5 - `0x9965507D1a55bcC2695C58ba16FB37d819B0A4dc`
- **Network**: Polygon Local (Anvil) - localhost:8545, Chain ID: 31337, Currency: POL

## Next Steps

1. ✅ Local deployment works
2. ✅ Frontend integration configured and tested
3. ⏭️ Test subgraph integration
4. ⏭️ Prepare testnet deployment (Polygon Amoy)
5. ⏭️ Production deployment (Polygon PoS mainnet)
