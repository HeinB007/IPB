# IPBMaxV1 Deployment Configuration Reference

## Complete Configuration Snapshot

This document provides a complete reference of all configuration parameters, compiler settings, and addresses used for the Polygon PoS mainnet deployment of IPBMaxV1.

## Table of Contents
1. [Compiler Configuration](#compiler-configuration)
2. [Network Configuration](#network-configuration)
3. [Account Addresses](#account-addresses)
4. [Contract Parameters](#contract-parameters)
5. [Fee Structure](#fee-structure)
6. [System Constants](#system-constants)
7. [Deployment Commands](#deployment-commands)
8. [Environment Variables](#environment-variables)

---

## Compiler Configuration

### Foundry Settings

**Source**: `foundry.toml` [profile.default]

| Setting | Value | Purpose |
|---------|-------|---------|
| `src` | "contracts" | Source directory |
| `out` | "out" | Build output directory |
| `libs` | ["lib"] | Library dependencies |
| `test` | "test" | Test directory |
| `script` | "script" | Script directory |
| `solc_version` | "0.8.28" | Solidity compiler version |
| `optimizer` | true | Enable optimizer |
| `optimizer_runs` | 1 | Optimize for deployment size |
| `via_ir` | true | Use IR compilation pipeline |
| `code_size_limit` | 32768 | 32KB limit for Polygon PoS |
| `extra_output` | ["storageLayout"] | Generate storage layout |

### Remappings

```toml
@/ = contracts/
@openzeppelin/contracts/=lib/openzeppelin-contracts/contracts/
@openzeppelin/contracts-upgradeable/=lib/openzeppelin-contracts-upgradeable/contracts/
forge-std/=lib/forge-std/src/
openzeppelin-foundry-upgrades/=lib/openzeppelin-foundry-upgrades/src/
```

### Compilation Output

| Metric | Value | Status |
|--------|-------|--------|
| **Contract Size** | 30,825 bytes | ✅ Within limit |
| **Max Size (Polygon)** | 32,768 bytes (32 KB) | - |
| **Utilization** | 94.14% | ✅ Acceptable |
| **Headroom** | 1,943 bytes | ✅ Safe margin |

### Build Command

```bash
forge build contracts/IPB_Heavy/IPBMaxV1.sol \
  --force \
  --via-ir
```

**Expected Output**:
- Solidity version: 0.8.28
- Compiler run: Successful
- Contract artifacts: `out/IPBMaxV1.sol/IPB.json`
- Storage layout: `out/IPBMaxV1.sol/IPB.storageLayout.json`

---

## Network Configuration

### Polygon PoS Mainnet

| Parameter | Value |
|-----------|-------|
| **Network Name** | Polygon PoS Mainnet |
| **Chain ID** | 137 |
| **Native Token** | POL (formerly MATIC) |
| **Block Time** | ~2 seconds |
| **RPC Endpoint** | `$POLYGON_MAINNET_RPC_URL` (environment variable) |
| **Explorer** | https://polygonscan.com |
| **Gas Token** | POL |

### Public RPC Endpoints (Reference)

```
https://polygon-rpc.com
https://rpc-mainnet.matic.network
https://rpc-mainnet.maticvigil.com
https://polygon-mainnet.infura.io/v3/[YOUR-PROJECT-ID]
https://polygon-mainnet.g.alchemy.com/v2/[YOUR-API-KEY]
```

**Note**: Use a dedicated RPC endpoint for production deployments (Infura, Alchemy, QuickNode, etc.)

### Network Characteristics

- **Code Size Limit**: 32 KB (32,768 bytes) - **Critical for Polygon PoS**
- **Gas Limit**: Variable, typically ~30M per block
- **Average Gas Price**: ~30-100 Gwei (varies with network congestion)
- **Estimated Deployment Cost**: 10-50 POL (depends on gas price)

---

## Account Addresses

### Deployment Accounts

#### Deployer (Trezor Hardware Wallet)
```
Address:  0x3dD07fbDfF955b2706F41866577fA5e3F9974871
Type:     EOA (Hardware Wallet)
Role:     Contract deployer
Access:   Trezor device required for signing
Path:     m/44'/60'/0'/0/0 (standard Ethereum derivation)
Funding:  Minimum 50 POL recommended for gas
```

**Security Requirements**:
- ✅ Hardware wallet (Trezor)
- ✅ Firmware up to date
- ✅ PIN protection enabled
- ✅ Recovery seed backed up securely

#### Business Admin
```
Address:  0x8c5aE2A8ea094203235bbe1D9fC0ACBee2cF22CD
Type:     EOA
Role:     Contract business logic admin
Powers:   - Set fees
          - Pause/unpause contract
          - Set media update admin
          - Configure system parameters
          - NOT proxy admin (that's TimelockController)
```

**Critical Functions**:
- `setFees()` - Update fee structure
- `setPaused(bool)` - Emergency pause
- `setMediaUpdateAdmin(address)` - Rotate media admin
- Admin role is separate from upgrade authority

#### Media Update Admin
```
Address:  0x8c0Ae8E42443a778c90EC9df2673Fe89f50babD7
Type:     EOA
Role:     Approves/rejects media update requests
Powers:   - approveMediaUpdate(uint256)
          - rejectMediaUpdate(uint256, string)
Rotation: Can be changed by Business Admin
```

**Workflow**:
1. Users submit media update requests (pay fee)
2. Media admin reviews content (off-chain AI moderation)
3. Admin approves or rejects via contract calls

#### Player One (Genesis Parcel Recipient)
```
Address:  0xe324C26F4bD6554062241b1f5587048e04C505FA
Type:     EOA
Role:     Receives genesis parcel (Token ID #1)
Parcel:   Covers entire 8192x8192 canvas initially
```

**Genesis Parcel Details**:
- Token ID: 1
- Coordinates: (0, 0) to (8192, 8192)
- Area: 67,108,864 square units
- State: ACTIVE_AVAILABLE
- Owner: Player One

#### Fee Recipient
```
Address:  0x3dD07fbDfF955b2706F41866577fA5e3F9974871
Type:     EOA (Same as Deployer - Trezor)
Role:     Receives all protocol fees via credits
Revenue:  - Sale fees (2%)
          - Rental fees (2%)
          - Listing fees (1 POL)
          - Offer creation fees (2 POL)
          - Rental proposal fees (1 POL)
          - Merge fees (4 POL)
          - Subdivide fees (4 POL)
          - Media update fees (1 POL)
```

**Important**: Fee recipient MUST be an EOA (not a contract) to prevent funds from being trapped.

### Governance Infrastructure

#### TimelockController
```
Address:  [ALREADY DEPLOYED - TO BE FILLED]
Type:     Contract
Role:     Controls proxy upgrades and admin functions
Delay:    48 hours minimum
Proposer: Gnosis Safe multisig (address TBD)
Executor: Gnosis Safe multisig (address TBD)
```

#### Gnosis Safe Multisig
```
Address:     [TO BE FILLED]
Type:        Contract (Gnosis Safe)
Signers:     5 hardware wallets
Threshold:   3 of 5 required
Role:        Controls TimelockController
             Proposes and executes upgrades
```

**Governance Flow**:
1. Proposal created by Gnosis Safe (3-of-5 multisig approval)
2. TimelockController queues proposal (48-hour delay)
3. After delay, execution by Gnosis Safe (3-of-5 approval again)

### Address Validation Rules

✅ **Verified**:
- All addresses are valid checksummed Ethereum addresses
- All addresses are non-zero
- Business admin ≠ Deployer
- Media update admin ≠ Business admin
- Fee recipient is EOA (not contract)
- All critical accounts funded with POL for gas

---

## Contract Parameters

### Initialization Parameters

**Function**: `initialize(address initialAdmin, address playerOne, address _feeRecipient)`

**Called via**: TransparentUpgradeableProxy during deployment

```solidity
IPB(proxy).initialize(
    0x8c5aE2A8ea094203235bbe1D9fC0ACBee2cF22CD,  // initialAdmin (Business Admin)
    0xe324C26F4bD6554062241b1f5587048e04C505FA,  // playerOne (Genesis recipient)
    0x3dD07fbDfF955b2706F41866577fA5e3F9974871   // _feeRecipient (Fee recipient)
);
```

**Post-Initialization**:
```solidity
// Set media update admin (separate call after initialization)
IPB(proxy).setMediaUpdateAdmin(
    0x8c0Ae8E42443a778c90EC9df2673Fe89f50babD7   // Media Update Admin
);
```

### Constructor Lock

**Source**: `IPBMaxV1.sol:306-308`

```solidity
constructor() {
    _initVersion = type(uint8).max;  // 255 - locks implementation
}
```

**Purpose**: Prevents direct initialization of the implementation contract. Only the proxy can initialize.

---

## Fee Structure

### Default Fees (Set in initialize())

All fees in native POL token.

#### Transaction Fees

| Fee Parameter | Wei Value | POL Value | Type | Description |
|---------------|-----------|-----------|------|-------------|
| **mediaUpdateFeeNative** | 1e18 | 1.0 POL | Fixed | Media update request processing fee |
| **saleFeeBps** | 200 bps | 2% | Percentage | Fee on parcel sales |
| **rentFeeBps** | 200 bps | 2% | Percentage | Fee on rental payments |
| **mergeFeeNative** | 4e18 | 4.0 POL | Fixed | Fee to merge 4 parcels into 1 |
| **subdivideFeeNative** | 4e18 | 4.0 POL | Fixed | Fee to subdivide 1 parcel into 4 |
| **offerCreationFeeNative** | 2e18 | 2.0 POL | Fixed | Non-refundable fee to create offer |
| **listingFeeNative** | 1e18 | 1.0 POL | Fixed | Non-refundable fee to list parcel |
| **rentalProposalFeeNative** | 1e18 | 1.0 POL | Fixed | Non-refundable fee to propose rental |
| **minFeeNative** | 0.2e18 | 0.2 POL | Fixed | Minimum fee threshold |

#### Fee Characteristics

**Percentage Fees (BPS)**:
- 200 bps = 2.00%
- Applied to transaction amount
- Subject to minimum fee threshold (0.2 POL)
- If calculated fee < minFee, minFee is used instead

**Fixed Fees**:
- Charged upfront
- Non-refundable (except escrowed amounts)
- Credited directly to feeRecipient

**Example Calculations**:

```
Sale Price: 100 POL
Sale Fee (2%): 2 POL (> minFee of 0.2 POL, so 2 POL is charged)
Seller Receives: 98 POL

Sale Price: 5 POL
Sale Fee (2%): 0.1 POL (< minFee of 0.2 POL, so 0.2 POL is charged instead)
Seller Receives: 4.8 POL

Listing a Parcel:
Upfront Cost: 1 POL (non-refundable)
Credited To: feeRecipient immediately

Creating an Offer:
Upfront Cost: 2 POL (non-refundable)
Escrow Amount: Offer amount (refundable if cancelled after expiry)
```

### Time Limits

| Parameter | Value (Seconds) | Human Readable | Description |
|-----------|-----------------|----------------|-------------|
| **maxListDuration** | 7,776,000 | 90 days | Maximum time a listing can be active |
| **maxRentDays** | 31,536,000 | 365 days | Maximum rental duration |

### Admin Fee Modification

**Function**: `setFees()` (Business Admin only)

Fees can be adjusted by the business admin to respond to market conditions, but should be done carefully to avoid disrupting user expectations.

---

## System Constants

### Hardcoded Constants (Cannot be changed without upgrade)

```solidity
uint256 public constant MAX_COORD = 8192;
uint256 public constant GENESIS_TOKEN_ID = 1;
uint256 public constant MAX_PRICE_NATIVE = 5_000_000e18;  // 5M POL
uint256 public constant MAX_NUM_PARCELS = 1048576;        // (8192/8)²
uint32  public constant MIN_PARCEL_SIZE = 8;
```

#### Detailed Breakdown

**MAX_COORD (8192)**:
- Defines the canvas size: 8192 x 8192 units
- Genesis parcel spans (0,0) to (8192, 8192)
- Total area: 67,108,864 square units
- Chosen to allow 10 levels of subdivision (8192 → 8 in steps of 2)

**GENESIS_TOKEN_ID (1)**:
- First token ID minted
- Represents the entire canvas initially
- Owned by Player One
- Can be subdivided into smaller parcels

**MAX_PRICE_NATIVE (5,000,000 POL)**:
- Maximum price for any transaction
- Prevents overflow and unreasonable prices
- Applies to listings, offers, and rental rates

**MAX_NUM_PARCELS (1,048,576)**:
- Theoretical maximum number of parcels
- Calculated as: (8192 / 8) ^ 2 = 1024² = 1,048,576
- Assumes entire canvas is subdivided to minimum size (8x8)

**MIN_PARCEL_SIZE (8)**:
- Minimum side length of a square parcel
- Smallest parcel is 8x8 = 64 square units
- Prevents infinite subdivision

### Derived Constants

**Maximum Subdivision Levels**: 10
- Level 0: 8192x8192 (1 parcel)
- Level 1: 4096x4096 (4 parcels)
- Level 2: 2048x2048 (16 parcels)
- ...
- Level 10: 8x8 (1,048,576 parcels)

**Canvas Properties**:
- Total area: 8192 × 8192 = 67,108,864 square units
- Coordinate system: (0,0) at top-left, (8192, 8192) at bottom-right
- All parcels must be squares with power-of-2 dimensions
- All parcels must align to canonical grid

---

## Deployment Commands

### Full Deployment Workflow

#### 1. Pre-Deployment Build

```bash
# Navigate to IPB directory
cd /home/neo/Documents/IPB/ipb/IPBMono/IPB

# Clean previous build
forge clean

# Build with production settings
forge build contracts/IPB_Heavy/IPBMaxV1.sol --force --via-ir

# Verify contract size
forge build --sizes | grep IPBMaxV1
# Expected: ~30,825 bytes (< 32,768 limit)

# Extract ABI
jq '.abi' out/IPBMaxV1.sol/IPB.json > contracts/IPB_Heavy/mainnet-deployment/IPBMaxV1-ABI.json
```

#### 2. Run Pre-Deployment Tests

```bash
# Run full test suite
forge test -vv

# Run invariant tests
forge test --match-path "test/invariants/**/*.t.sol" -vv

# Generate gas report (optional)
forge test --gas-report
```

#### 3. Deploy via Trezor

**Option A: With Auto-Verification**
```bash
forge script script/DeployIPBMaxV1Mainnet.s.sol \
  --rpc-url $POLYGON_MAINNET_RPC_URL \
  --ledger \
  --sender 0x3dD07fbDfF955b2706F41866577fA5e3F9974871 \
  --broadcast \
  --verify \
  --etherscan-api-key $POLYGONSCAN_API_KEY \
  -vvvv
```

**Option B: Manual Derivation Path**
```bash
forge script script/DeployIPBMaxV1Mainnet.s.sol \
  --rpc-url $POLYGON_MAINNET_RPC_URL \
  --ledger \
  --mnemonic-derivation-path "m/44'/60'/0'/0/0" \
  --sender 0x3dD07fbDfF955b2706F41866577fA5e3F9974871 \
  --broadcast \
  -vvvv
```

**Trezor Prompts**:
1. "Export public key?" - **Approve**
2. "Sign transaction?" - **Review details and approve**
3. Device will show transaction details (to, value, data, gas)
4. Confirm on device

#### 4. Post-Deployment Verification

```bash
# Manual verification (if not done automatically)
forge verify-contract \
  [IMPLEMENTATION_ADDRESS] \
  contracts/IPB_Heavy/IPBMaxV1.sol:IPB \
  --chain polygon \
  --compiler-version 0.8.28 \
  --optimizer-runs 1 \
  --via-ir \
  --watch

# Or use the script
cd contracts/IPB_Heavy/mainnet-deployment
./verify-polygonscan.sh [IMPLEMENTATION_ADDRESS]
```

#### 5. Save Deployment Info

```bash
# Deployment script auto-saves to:
cat contracts/IPB_Heavy/mainnet-deployment/deployed-addresses.env

# Broadcast log saved to:
cat broadcast/DeployIPBMaxV1Mainnet.s.sol/137/run-latest.json
```

---

## Environment Variables

### Required for Deployment

```bash
# Network RPC endpoint (REQUIRED)
export POLYGON_MAINNET_RPC_URL="https://polygon-mainnet.g.alchemy.com/v2/YOUR_API_KEY"

# Polygonscan API key (OPTIONAL but recommended for auto-verification)
export POLYGONSCAN_API_KEY="YOUR_POLYGONSCAN_API_KEY"

# Deployer address (verified by script)
export DEPLOYER="0x3dD07fbDfF955b2706F41866577fA5e3F9974871"
```

### Optional for Testing

```bash
# Local development
export RPC_URL="http://127.0.0.1:8545"

# Testnet (Mumbai - deprecated, use Amoy)
export POLYGON_AMOY_RPC_URL="https://rpc-amoy.polygon.technology"
```

### Environment File Template

**File**: `contracts/IPB_Heavy/mainnet-deployment/.env.mainnet.template`

```bash
# Polygon PoS Mainnet Configuration
POLYGON_MAINNET_RPC_URL=https://polygon-mainnet.g.alchemy.com/v2/YOUR_API_KEY
POLYGONSCAN_API_KEY=YOUR_POLYGONSCAN_API_KEY

# Deployment Configuration
DEPLOYER=0x3dD07fbDfF955b2706F41866577fA5e3F9974871

# Contract Addresses (filled during deployment)
IMPLEMENTATION_ADDRESS=
PROXY_ADDRESS=
PROXY_ADMIN_ADDRESS=
TIMELOCK_ADDRESS=

# Deployment Details (filled during deployment)
DEPLOYMENT_TX_HASH=
DEPLOYMENT_BLOCK=
DEPLOYMENT_TIMESTAMP=
```

---

## Storage Layout

### Critical Storage Slots

The implementation uses specific storage slots that must remain consistent across upgrades.

**ERC1967 Proxy Slots**:
```
_ADMIN_SLOT          = 0xb53127684a568b3173ae13b9f8a6016e243e63b6e8ee1178d6a717850b5d6103
_IMPLEMENTATION_SLOT = 0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc
```

**Contract Storage**:
- Slot 0: `_initVersion` (uint8), admin (address)
- Slot 1: feeRecipient (address)
- Slot 2: mediaUpdateAdmin (address)
- Slot 3: mediaUpdateFeeNative (uint256)
- ...and so on

**Important**: Any contract upgrade (V2) must maintain this storage layout or use append-only pattern.

---

## Quick Reference Card

### Essential Addresses
```
Deployer:           0x3dD07fbDfF955b2706F41866577fA5e3F9974871
Business Admin:     0x8c5aE2A8ea094203235bbe1D9fC0ACBee2cF22CD
Media Update Admin: 0x8c0Ae8E42443a778c90EC9df2673Fe89f50babD7
Player One:         0xe324C26F4bD6554062241b1f5587048e04C505FA
Fee Recipient:      0x3dD07fbDfF955b2706F41866577fA5e3F9974871
```

### Essential Constants
```
Network:       Polygon PoS (Chain ID: 137)
Compiler:      Solidity 0.8.28
Contract Size: 30,825 bytes (94.14% of 32KB limit)
Canvas Size:   8192 x 8192
Min Parcel:    8 x 8
Max Parcels:   1,048,576
```

### Essential Commands
```bash
# Build
forge build contracts/IPB_Heavy/IPBMaxV1.sol --via-ir --force

# Deploy
forge script script/DeployIPBMaxV1Mainnet.s.sol \
  --rpc-url $POLYGON_MAINNET_RPC_URL \
  --ledger --sender 0x3dD07fbDfF955b2706F41866577fA5e3F9974871 \
  --broadcast --verify -vvvv

# Verify
./contracts/IPB_Heavy/mainnet-deployment/verify-polygonscan.sh [ADDRESS]
```

---

**Document Version**: 1.0
**Last Updated**: 2025-10-11
**Maintained By**: Development Team
