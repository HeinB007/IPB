# IPB Local Deployment with Foundry

**Pure Foundry workflow** - No Hardhat, no npm dependencies for blockchain.

## Prerequisites

**Foundry only!**

```bash
# Install Foundry (if not already installed)
curl -L https://foundry.paradigm.xyz | bash
foundryup
```

Verify installation:
```bash
forge --version
anvil --version
cast --version
```

## Quick Start (3 Steps)

### 1. Start Anvil

```bash
cd IPB
./start-anvil.sh
```

This starts Foundry's local Ethereum node with:
- Chain ID: 31337
- Port: 8545
- 10 test accounts with 10,000 ETH each
- Instant block mining

**Keep this terminal running!**

### 2. Deploy Contracts (New Terminal)

```bash
cd IPB
./deploy-local.sh
```

This will:
1. Check Anvil is running
2. Compile contracts with `forge build`
3. Deploy IPBMax proxy system
4. Output proxy address

**Copy the proxy address from output!**

### 3. Verify Deployment

```bash
./verify-local-deployment.sh <PROXY_ADDRESS>
```

Runs 8 tests to verify deployment.

## Manual Deployment (Advanced)

If you prefer manual control:

```bash
# 1. Start Anvil
anvil

# 2. In another terminal, set up environment
cd IPB
source .env-local

# 3. Compile
forge build

# 4. Deploy
forge script script/DeployIPBProxy.s.sol:DeployIPBProxy \
    --rpc-url http://localhost:8545 \
    --private-key $PRIVATE_KEY \
    --broadcast \
    -vvv
```

## Understanding the Deployment

### Anvil (Foundry's Local Node)

Anvil is like Hardhat node but:
- ✅ Faster
- ✅ Part of Foundry
- ✅ No JavaScript/npm required
- ✅ Same test accounts as Hardhat

Default test account (Account #0):
- Address: `0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266`
- Private Key: `0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80`
- Balance: 10,000 ETH

### Deployment Architecture

```
┌─────────────────────────────────────┐
│ IPBMaxV1.sol (Implementation)      │
│ - All business logic                │
│ - Not called directly               │
└─────────────────────────────────────┘
              ↓ delegates to
┌─────────────────────────────────────┐
│ IPBMaxTransparentUpgradeableProxy  │ ← USE THIS ADDRESS!
│ - Proxy contract                    │
│ - Forwards calls to implementation  │
└─────────────────────────────────────┘
              ↓ controlled by
┌─────────────────────────────────────┐
│ IPBMaxProxyAdmin                    │
│ - Manages upgrades                  │
│ - Owned by Timelock                 │
└─────────────────────────────────────┘
              ↓ owned by
┌─────────────────────────────────────┐
│ IPBMaxTimelockController            │
│ - 5-minute delay (local)            │
│ - Governance layer                  │
└─────────────────────────────────────┘
```

The **Proxy address** is what you use everywhere - frontend, cast commands, etc.

## Using Cast (Foundry CLI)

Cast is Foundry's command-line tool for interacting with contracts.

### Read Calls

```bash
# Set proxy address
PROXY=0x... # Your deployed proxy address

# Check contract name
cast call $PROXY "name()(string)" --rpc-url http://localhost:8545

# Get total supply (should be 1 - genesis parcel)
cast call $PROXY "totalSupply()(uint256)" --rpc-url http://localhost:8545

# Check owner of genesis parcel (token ID 1)
cast call $PROXY "ownerOf(uint256)(address)" 1 --rpc-url http://localhost:8545

# Get parcel details
cast call $PROXY "getParcel(uint256)" 1 --rpc-url http://localhost:8545

# Check if paused
cast call $PROXY "paused()(bool)" --rpc-url http://localhost:8545
```

### Write Calls

```bash
# Set private key
PRIVATE_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80

# Example: Subdivide genesis parcel (operation 1)
# First, encode the parameters (tokenId = 1)
DATA=$(cast abi-encode "f(uint256)" 1)

# Then call exec with operation code 1 (subdivide)
cast send $PROXY "exec(uint8,bytes)" 1 $DATA \
    --private-key $PRIVATE_KEY \
    --rpc-url http://localhost:8545 \
    --value 0.001ether  # subdivide fee

# Check balance
cast balance 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266 --rpc-url http://localhost:8545
```

## Frontend Integration

### 1. Generate ABI

```bash
cd IPB
forge build contracts/IPB_Heavy/IPBMaxV1.sol
jq '.abi' out/IPBMaxV1.sol/IPB.json > ../ABI.json
cp ../ABI.json ../frontEnd/vue-app/src/abis/
```

### 2. Update Frontend .env

Edit `/home/neo/Documents/IPB/ipb/IPBMono/.env`:

```bash
CONTRACT_ADDRESS=<PROXY_ADDRESS_FROM_DEPLOYMENT>
RPC_URL=http://localhost:8545
PRIVATE_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
```

### 3. Configure MetaMask

1. Add network:
   - Network Name: `Anvil Local`
   - RPC URL: `http://localhost:8545`
   - Chain ID: `31337`
   - Currency: `ETH`

2. Import test account:
   - Private Key: `0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80`

## Testing with Forge

The IPB codebase has comprehensive tests:

```bash
# Run all tests
forge test -vv

# Run specific test
forge test --match-contract ParcelTest -vv

# Run invariant tests
forge test --match-path "test/invariants/**/*.t.sol" -vv

# With gas reporting
forge test --gas-report

# Very verbose (for debugging)
forge test --match-test testSubdivide -vvvv
```

## Common Commands Reference

### Anvil Management

```bash
# Start with custom settings
anvil --port 8545 --chain-id 31337 --block-time 1

# Start with specific mnemonic
anvil --mnemonic "test test test test test test test test test test test junk"

# Fork from mainnet (advanced)
anvil --fork-url https://eth-mainnet.g.alchemy.com/v2/YOUR_KEY
```

### Forge Commands

```bash
# Clean build
forge clean
forge build

# Run deployment script (dry-run)
forge script script/DeployIPBProxy.s.sol:DeployIPBProxy -vvv

# Deploy (live)
forge script script/DeployIPBProxy.s.sol:DeployIPBProxy \
    --rpc-url http://localhost:8545 \
    --broadcast

# Check contract size
forge build --sizes
```

### Cast Commands

```bash
# Get account balance
cast balance <ADDRESS> --rpc-url http://localhost:8545

# Get current block number
cast block-number --rpc-url http://localhost:8545

# Get transaction receipt
cast receipt <TX_HASH> --rpc-url http://localhost:8545

# Send ETH
cast send <TO_ADDRESS> --value 1ether \
    --private-key $PRIVATE_KEY \
    --rpc-url http://localhost:8545

# Get contract bytecode
cast code <CONTRACT_ADDRESS> --rpc-url http://localhost:8545
```

## Troubleshooting

### "Connection refused" or "Cannot connect to Anvil"

```bash
# Check if Anvil is running
curl -X POST http://localhost:8545 \
    -H "Content-Type: application/json" \
    -d '{"jsonrpc":"2.0","method":"eth_blockNumber","params":[],"id":1}'

# Should return: {"jsonrpc":"2.0","id":1,"result":"0x0"}
```

If not running:
```bash
./start-anvil.sh
```

### "Contract not found" or "Invalid address"

- Make sure you're using the **Proxy address**, not Implementation
- Check the deployment output for "Proxy deployed at:"

### "Insufficient funds"

- Anvil accounts have 10,000 ETH by default
- If depleted, restart Anvil (this resets the blockchain)

### "Transaction reverted"

```bash
# Check if contract is paused
cast call $PROXY "paused()(bool)" --rpc-url http://localhost:8545

# Check your account balance
cast balance <YOUR_ADDRESS> --rpc-url http://localhost:8545

# Try with more gas
cast send $PROXY "..." --gas-limit 500000 --rpc-url http://localhost:8545
```

## Redeployment

To redeploy (e.g., after contract changes):

```bash
# 1. Stop Anvil (Ctrl+C)
# 2. Restart Anvil (this resets blockchain state)
./start-anvil.sh

# 3. In new terminal, redeploy
./deploy-local.sh

# 4. Update frontend .env with new proxy address
# 5. Regenerate ABI if contracts changed
```

## Advanced: Custom Deployment

### Using Different Accounts

```bash
# Account #1 (not deployer)
PRIVATE_KEY=0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d

forge script script/DeployIPBProxy.s.sol:DeployIPBProxy \
    --rpc-url http://localhost:8545 \
    --private-key $PRIVATE_KEY \
    --broadcast
```

### Forking Polygon

```bash
# Start Anvil with Polygon fork
anvil --fork-url https://polygon-rpc.com --chain-id 137

# Deploy to fork
forge script script/DeployIPBProxy.s.sol:DeployIPBProxy \
    --rpc-url http://localhost:8545 \
    --private-key $PRIVATE_KEY \
    --broadcast
```

## Complete Workflow Example

```bash
# Terminal 1: Start Anvil
cd /home/neo/Documents/IPB/ipb/IPBMono/IPB
./start-anvil.sh

# Terminal 2: Deploy and test
cd /home/neo/Documents/IPB/ipb/IPBMono/IPB

# Deploy
./deploy-local.sh
# Note the proxy address

# Verify
./verify-local-deployment.sh 0x... # your proxy address

# Test with cast
PROXY=0x... # your proxy address
cast call $PROXY "totalSupply()(uint256)" --rpc-url http://localhost:8545

# Generate ABI for frontend
forge build contracts/IPB_Heavy/IPBMaxV1.sol
jq '.abi' out/IPBMaxV1.sol/IPB.json > ../ABI.json
cp ../ABI.json ../frontEnd/vue-app/src/abis/

# Update frontend .env
# CONTRACT_ADDRESS=<your proxy address>

# Terminal 3: Start frontend
cd /home/neo/Documents/IPB/ipb/IPBMono/frontEnd/vue-app
npm run dev
```

## Why Foundry?

- ⚡ **Fast**: Anvil starts instantly, Hardhat takes 10+ seconds
- 🦀 **Rust**: Written in Rust, blazing fast compilation and testing
- 🔧 **Integrated**: forge, cast, anvil - complete toolkit
- 📝 **Solidity Tests**: Write tests in Solidity, not JavaScript
- 🎯 **Developer-First**: Built by developers for developers

No JavaScript, no npm packages for blockchain operations - just pure Solidity and Foundry!

## Resources

- [Foundry Book](https://book.getfoundry.sh/)
- [Cast Reference](https://book.getfoundry.sh/reference/cast/)
- [Forge Reference](https://book.getfoundry.sh/reference/forge/)
- [Anvil Reference](https://book.getfoundry.sh/reference/anvil/)