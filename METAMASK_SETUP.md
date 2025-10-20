# MetaMask Setup for IPB Local Development

Complete guide for configuring MetaMask to work with locally deployed IPBMax contracts on Anvil.

## Quick Setup (Recommended)

### Method 1: Import Using Seed Phrase

**Seed Phrase** (imports all 10 Anvil accounts at once):
```
test test test test test test test test test test test junk
```

**Derivation Path**: `m/44'/60'/0'/0/`

1. Open MetaMask → Settings → Advanced → Show test networks: **ON**
2. Click account icon → Add account or hardware wallet → Import account
3. Select "Import using Secret Recovery Phrase"
4. Enter the seed phrase above
5. All 10 Anvil accounts will be imported automatically

---

## Network Configuration

### Add Localhost Network

1. MetaMask → Settings → Networks → Add Network
2. Enter the following details:

| Field | Value |
|-------|-------|
| **Network Name** | Polygon Local (Anvil) |
| **RPC URL** | `http://127.0.0.1:8545` |
| **Chain ID** | `31337` |
| **Currency Symbol** | `POL` |
| **Block Explorer** | (leave empty) |

3. Save and switch to the "Polygon Local (Anvil)" network

---

## Test Accounts Overview

Each account starts with **10,000 POL** for testing.

### Primary Accounts for Testing

#### 🎯 Account #1 - PLAYER_ONE (Primary Test Account)
**Role**: Genesis parcel owner, primary account for subdividing and merging parcels

- **Address**: `0x70997970C51812dc3A010C7d01b50e0d17dc79C8`
- **Private Key**: `0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d`
- **Owns**: Genesis Parcel (Token ID #1, 8192x8192)
- **Use for**:
  - Subdividing the genesis parcel
  - Merging parcels
  - Listing parcels for sale
  - Proposing rentals
  - Updating parcel metadata

#### 💰 Account #5 - BUYER/RENTER (Secondary Test Account)
**Role**: Secondary account for testing marketplace and rental transactions

- **Address**: `0x9965507D1a55bcC2695C58ba16FB37d819B0A4dc`
- **Private Key**: `0x8b3a350cf5c34c9194ca85829a2df0ec3153be0318b5e2d3348e872092edffba`
- **Use for**:
  - Buying parcels from PLAYER_ONE
  - Making offers on parcels
  - Accepting rental proposals
  - Testing marketplace features

### System Accounts (Reference Only)

#### Account #0 - DEPLOYER/OWNER
- **Address**: `0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266`
- **Private Key**: `0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80`
- **Role**: Contract deployer, app owner, media server wallet

#### Account #2 - FEE_RECIPIENT
- **Address**: `0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC`
- **Private Key**: `0x5de4111afa1a4b94908f83103eb1f1706367c2e68ca870fc3fb9a804cdab365a`
- **Role**: Receives protocol fees from transactions

#### Account #3 - GOVERNANCE
- **Address**: `0x90F79bf6EB2c4f870365E785982E1f101E93b906`
- **Private Key**: `0x7c852118294e51e653712a81e05800f419141751be58f605c371e15141b007a6`
- **Role**: Timelock proposer and executor

---

## Method 2: Import Individual Accounts

If you prefer to import specific accounts only:

1. MetaMask → Click account icon → Import account
2. Select "Import account" → "Private Key"
3. Paste the private key for the desired account
4. Click "Import"

**Recommended imports**:
- Account #1 (PLAYER_ONE) - Primary testing
- Account #5 (BUYER/RENTER) - Secondary testing

---

## Testing Workflow

### Initial Setup Test

1. **Switch to Account #1 (PLAYER_ONE)**
2. **Open the IPB frontend**: `cd frontEnd/vue-app && npm run dev`
3. **Connect wallet** to the application
4. **Verify genesis parcel ownership**:
   - You should see Token ID #1 (8192x8192 parcel)
   - Owner: Account #1

### Basic Operations Test

#### Test 1: Subdivide Parcel
1. Connect with **Account #1 (PLAYER_ONE)**
2. Select the genesis parcel (Token ID #1)
3. Click "Subdivide"
4. Confirm transaction in MetaMask
5. Verify 4 new parcels created (each 4096x4096)

#### Test 2: List Parcel for Sale
1. Still as **Account #1**
2. Select one of the subdivided parcels
3. Set a price (e.g., 1 POL)
4. List parcel for sale
5. Confirm transaction

#### Test 3: Buy Listed Parcel
1. **Switch to Account #5 (BUYER/RENTER)**
2. Browse available listings
3. Find the parcel listed by Account #1
4. Click "Buy"
5. Confirm transaction (includes purchase price + fees in POL)
6. Verify parcel ownership transferred

#### Test 4: Propose Rental
1. As **Account #1**, select an owned parcel
2. Create rental proposal (daily rate in POL, duration)
3. Confirm transaction

#### Test 5: Accept Rental
1. **Switch to Account #5**
2. Browse rental proposals
3. Accept a rental proposal from Account #1
4. Confirm transaction (pays rental amount in POL)
5. Verify rental period and payment escrow

---

## Contract Address

**IPBMax Proxy**: `0x9fE46736679d2D9a65F0992F2272dE9f3c7fa6e0`

This is the address the frontend connects to. All interactions go through this transparent proxy.

---

## Troubleshooting

### "Nonce too high" Error
- MetaMask → Settings → Advanced → Clear activity tab data
- Reconnect to the network

### "Insufficient funds" Error
- Verify you're connected to the Polygon Local (Anvil) network (Chain ID 31337)
- Check that the imported account has POL balance
- Restart Anvil if the chain state was reset: `./start-anvil.sh`

### Transactions Pending Forever
- Check that Anvil is running: `ps aux | grep anvil`
- Verify RPC connection: `curl -X POST -H "Content-Type: application/json" --data '{"jsonrpc":"2.0","method":"eth_blockNumber","params":[],"id":1}' http://localhost:8545`
- Restart the frontend and reconnect MetaMask

### Wrong Network
- Make sure you've switched to "Polygon Local (Anvil)" network in MetaMask
- Verify Chain ID is 31337
- Check that RPC URL is `http://127.0.0.1:8545`
- Verify Currency Symbol is POL

---

## Security Note

⚠️ **WARNING**: The seed phrase and private keys listed above are **well-known test keys** used by Foundry/Anvil.

**NEVER** use these accounts on mainnet or with real funds. They are **publicly known** and anyone can access them.

For production testing, always generate new secure keys.

---

## Quick Reference

| Account | Address | Role | Primary Use |
|---------|---------|------|-------------|
| #1 | `0x70997...79C8` | PLAYER_ONE | Subdivide, merge, sell parcels |
| #5 | `0x99655...A4dc` | BUYER/RENTER | Buy, rent parcels |

**Seed Phrase**: `test test test test test test test test test test test junk`

**Contract**: `0x9fE46736679d2D9a65F0992F2272dE9f3c7fa6e0`

**Network**: localhost:8545 (Chain ID: 31337)