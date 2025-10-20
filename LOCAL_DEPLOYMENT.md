# IPB Local Deployment Guide

Complete guide for deploying and testing IPBMax contracts locally with the frontend.

## Overview

The IPB system uses a **Transparent Proxy** architecture with the following components:
- **IPBMaxV1.sol**: Implementation contract with all business logic
- **IPBMaxTransparentUpgradeableProxy.sol**: Proxy contract (this is the address you use)
- **IPBMaxProxyAdmin.sol**: Admin controller for upgrades
- **IPBMaxTimelockController.sol**: Timelock for governance (simplified for local testing)

## Prerequisites

1. **Foundry** installed and in PATH
2. **Node.js** and npm for the frontend
3. **Local blockchain** running (Hardhat node or Anvil)

## Quick Start

### 1. Start Local Blockchain

Choose one:

```bash
# Option A: Hardhat (from project root)
npx hardhat node

# Option B: Anvil
anvil
```

Both will start a local blockchain at `http://localhost:8545` with chain ID `31337`.

### 2. Deploy IPBMax Contracts

```bash
cd IPB
./deploy-local.sh
```

The script will:
- ✅ Check that local node is running
- ✅ Compile contracts
- ✅ Deploy Implementation, Timelock, ProxyAdmin, and Proxy
- ✅ Initialize the contract with genesis parcel
- ✅ Output all deployment addresses

**Important**: Copy the **Proxy address** from the output - you'll need it for the frontend.

### 3. Verify Deployment

```bash
./verify-local-deployment.sh <PROXY_ADDRESS>
```

This runs 8 verification tests to ensure the deployment is correct.

### 4. Generate and Copy ABI

```bash
cd IPB
forge build contracts/IPB_Heavy/IPBMaxV1.sol
jq '.abi' out/IPBMaxV1.sol/IPB.json > ../ABI.json
cp ../ABI.json ../frontEnd/vue-app/src/abis/
```

### 5. Update Frontend Configuration

Edit `/home/neo/Documents/IPB/ipb/IPBMono/.env`:

```bash
CONTRACT_ADDRESS=<PROXY_ADDRESS_FROM_STEP_2>
RPC_URL=http://localhost:8545
PRIVATE_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
```

### 6. Start Frontend

```bash
cd ../frontEnd/vue-app
npm run dev
```

### 7. Configure MetaMask

1. Add localhost network to MetaMask:
   - Network Name: `Localhost`
   - RPC URL: `http://localhost:8545`
   - Chain ID: `31337`
   - Currency Symbol: `ETH`

2. Import test account #0:
   - Private Key: `0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80`
   - This account has 10,000 ETH and owns the genesis parcel

## Configuration Files

### .env-local
Contains all deployment configuration:
- Test account addresses and private keys
- Timelock settings (5 minutes for local testing)
- Admin roles
- Fee recipients

**Note**: These are well-known test keys - NEVER use in production!

### Test Accounts

The deployment uses Hardhat's default test accounts:

| Account | Address | Role |
|---------|---------|------|
| #0 | 0xf39Fd...2266 | Deployer, App Owner, Genesis Parcel Owner |
| #1 | 0x70997...79C8 | Player One (alternative genesis recipient) |
| #2 | 0x3C44C...93BC | Fee Recipient |
| #3 | 0x90F79...3b906 | Timelock Proposer & Executor |
| #4 | 0x15d34...C6A65 | Timelock Admin (helper) |

All accounts have 10,000 ETH on local network.

## Architecture Details

### Contract Deployment Flow

1. **Deploy Implementation** (`IPBMaxV1.sol`)
   - Contains all business logic
   - Not called directly

2. **Deploy Timelock** (`IPBMaxTimelockController.sol`)
   - 5-minute delay for local testing
   - Controls ProxyAdmin

3. **Deploy ProxyAdmin** (automatically created by proxy)
   - Owned by Timelock
   - Manages upgrades

4. **Deploy Proxy** (`IPBMaxTransparentUpgradeableProxy.sol`)
   - Points to Implementation
   - This is the address you interact with
   - Initializes with genesis parcel

### IPBMax Single Entrypoint

Unlike the old Diamond pattern, IPBMax uses a single `exec()` function:

```solidity
function exec(uint8 op, bytes calldata data) external payable
```

Operations are identified by operation codes (1-21):
- 1: Subdivide parcel
- 3: Create listing
- 4: Cancel listing
- 5: Buy listing
- 6: Create offer
- 7: Cancel offer
- 8: Accept offer
- 9: Create rental proposal
- And more...

The frontend uses **IPBMaxService** to abstract this complexity.

## Troubleshooting

### "Cannot connect to node"
- Ensure `npx hardhat node` or `anvil` is running
- Check the port is 8545

### "Contract not found"
- Make sure you're using the **Proxy address**, not the Implementation
- Run the verification script to check deployment

### "Insufficient funds"
- Import test account #0 to MetaMask
- The account should have 10,000 ETH

### "Transaction reverted"
- Check the contract is not paused: `cast call <PROXY> "paused()(bool)" --rpc-url http://localhost:8545`
- Ensure you're calling through the proxy, not the implementation

### ABI Mismatch Errors
- Regenerate the ABI after any contract changes
- Make sure you're building `IPBMaxV1.sol`, not other contracts
- Copy to `frontEnd/vue-app/src/abis/ABI.json`

## Testing the Deployment

### Using Cast (Foundry)

```bash
# Check contract name
cast call <PROXY> "name()(string)" --rpc-url http://localhost:8545

# Check owner of genesis parcel
cast call <PROXY> "ownerOf(uint256)(address)" 1 --rpc-url http://localhost:8545

# Get parcel details
cast call <PROXY> "getParcel(uint256)" 1 --rpc-url http://localhost:8545

# Check if paused
cast call <PROXY> "paused()(bool)" --rpc-url http://localhost:8545
```

### Using Frontend

1. Connect MetaMask to localhost network
2. Open the dApp
3. You should see the genesis parcel (8192x8192) owned by your account
4. Try subdividing it to create smaller parcels
5. Test listing, offers, rentals, media updates

## Redeployment

If you need to redeploy (after contract changes):

```bash
# 1. Restart local node (this resets the blockchain)
npx hardhat node  # or anvil

# 2. Redeploy
cd IPB
./deploy-local.sh

# 3. Update frontend .env with new proxy address
# 4. Regenerate ABI if contracts changed
# 5. Restart frontend
```

## Advanced: Manual Deployment

If you need more control:

```bash
cd IPB
source .env-local

forge script script/DeployIPBProxy.s.sol:DeployIPBProxy \
    --rpc-url $RPC_URL \
    --private-key $PRIVATE_KEY \
    --broadcast \
    -vvv
```

## Differences from Production

| Aspect | Local | Production |
|--------|-------|------------|
| Timelock Delay | 5 minutes | 48+ hours |
| Governance | Single account | Gnosis Safe Multi-sig |
| Network | localhost:8545 | Polygon PoS |
| Private Keys | Public test keys | Hardware wallets |
| Contract Address | Changes each deployment | Fixed |

## Next Steps

After successful local deployment:

1. ✅ Test all frontend features
2. ✅ Run contract test suite: `forge test -vv`
3. ✅ Test subgraph integration
4. ✅ Prepare for testnet deployment

## Support

For issues or questions:
- Check deployment logs for errors
- Run verification script
- Review contract test results
- Check console for frontend errors