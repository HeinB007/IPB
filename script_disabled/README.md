# Deployment Scripts

This directory contains deployment scripts for the transparent proxy setup.

## Scripts Overview

### `Deploy.s.sol` - Production Deployment
Full production deployment script that sets up the complete 4-layer governance stack:
- Gnosis Safe Multisig (external)
- TimelockController
- MyProjectProxyAdmin
- MyProjectProxy + MyProjectV1

**Requirements:**
- `GNOSIS_SAFE_ADDRESS` - Gnosis Safe multisig address
- `PAUSE_GUARDIAN_ADDRESS` - Address for pause guardian role
- `EMERGENCY_ADMIN_ADDRESS` - Address for emergency admin role
- `PRIVATE_KEY` - Deployer private key

**Usage:**
```bash
# Set environment variables
export GNOSIS_SAFE_ADDRESS=0x...
export PAUSE_GUARDIAN_ADDRESS=0x...
export EMERGENCY_ADMIN_ADDRESS=0x...
export PRIVATE_KEY=0x...

# Deploy
forge script script/Deploy.s.sol --rpc-url $RPC_URL --broadcast --verify
```

### `DeployLocal.s.sol` - Local Testing Deployment
Simplified deployment script for local development and testing:
- Uses deployer address as admin (no Gnosis Safe required)
- Short 5-minute timelock delay for faster testing
- Simplified governance setup

**Requirements:**
- `DEPLOYER_ADDRESS` - Deployer address (optional, uses env if not set)
- `PRIVATE_KEY` - Deployer private key

**Optional Environment Variables:**
- `PAUSE_GUARDIAN_ADDRESS` - Custom pause guardian (defaults to deployer)
- `EMERGENCY_ADMIN_ADDRESS` - Custom emergency admin (defaults to deployer)
- `TIMELOCK_DELAY` - Custom timelock delay in seconds (defaults to 300)

**Usage:**
```bash
# Basic usage (uses deployer for all roles)
export PRIVATE_KEY=0x...
forge script script/DeployLocal.s.sol --rpc-url http://localhost:8545 --broadcast

# With custom roles
export DEPLOYER_ADDRESS=0x123...
export PAUSE_GUARDIAN_ADDRESS=0x456...
export EMERGENCY_ADMIN_ADDRESS=0x789...
export TIMELOCK_DELAY=60  # 1 minute for very fast testing
forge script script/DeployLocal.s.sol --rpc-url http://localhost:8545 --broadcast
```

## Local Testing Examples

After deployment, you can test the setup:

```bash
# Get implementation version
cast call $PROXY_ADDRESS "getImplementationVersion()(uint256)"

# Test pause functionality
cast send $PROXY_ADDRESS "pause()" --private-key $PRIVATE_KEY

# Test unpause
cast send $PROXY_ADDRESS "unpause()" --private-key $PRIVATE_KEY

# Check roles
cast call $PROXY_ADDRESS "hasRole(bytes32,address)" $PAUSER_ROLE $PAUSE_GUARDIAN
```

## Architecture

Both scripts deploy the following architecture:

```
User Calls → MyProjectProxy → MyProjectV1 (Implementation)
                    ↓
             MyProjectProxyAdmin ← TimelockController ← Gnosis Safe (production)
                                   ← Deployer (local testing)
```

## Key Differences: Production vs Local

| Aspect | Production (`Deploy.s.sol`) | Local (`DeployLocal.s.sol`) |
|--------|-----------------------------|----------------------------|
| Governance | 4-layer with Gnosis Safe | Simplified with deployer |
| Timelock | 48 hours default | 5 minutes default |
| Dependencies | Requires Gnosis Safe | Self-contained |
| Security | Full production security | Testing-focused |
| Setup Time | Complex | Quick |

## Environment Setup

For local testing with Anvil:

```bash
# Start local network
anvil

# In another terminal, deploy
export PRIVATE_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
forge script script/DeployLocal.s.sol --rpc-url http://localhost:8545 --broadcast
```

The local script will output all contract addresses and testing commands for immediate use.