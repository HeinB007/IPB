#!/bin/bash

# Deploy IPB to Polygon PoS Mainnet
# Uses Trezor hardware wallet for secure deployment

set -e

echo "=== IPB Deployment to Polygon PoS Mainnet ==="

# Load environment variables
source .env-mainnet

# Export variables for Forge to access
export PLAYER_ONE
export FEE_RECIPIENT
export SALE_FEE_BPS
export RENT_FEE_BPS
export SUBDIVIDE_FEE_NATIVE
export MERGE_FEE_NATIVE
export MIN_FEE_NATIVE

# Validate required environment variables
if [ -z "$RPC_URL_POLYGON" ]; then
    echo "Error: RPC_URL_POLYGON not set in .env-mainnet"
    exit 1
fi

if [ -z "$POLYGONSCAN_API_KEY" ]; then
    echo "Error: POLYGONSCAN_API_KEY not set in .env-mainnet"
    exit 1
fi

if [ -z "$DEPLOYER_ADDRESS" ]; then
    echo "Error: DEPLOYER_ADDRESS not set in .env-mainnet"
    exit 1
fi

echo "Network: Polygon PoS Mainnet"
echo "RPC URL: $RPC_URL_POLYGON"
echo "Chain ID: $CHAIN_ID"
echo "Deployer (Trezor): $DEPLOYER_ADDRESS"
echo "Player One: $PLAYER_ONE"
echo "Fee Recipient: $FEE_RECIPIENT"

# Check if foundry is available
FORGE_PATH="/Users/heinbezuidenhout/.foundry/bin/forge"
if [ ! -f "$FORGE_PATH" ]; then
    echo "Error: Forge not found at $FORGE_PATH"
    echo "Please install Foundry or update the path"
    exit 1
fi

echo "Using Forge at: $FORGE_PATH"

# Compile contracts first
echo "Compiling contracts..."
FOUNDRY_PROFILE=deploy $FORGE_PATH build

# Important warnings
echo ""
echo "⚠️  MAINNET DEPLOYMENT WARNINGS ⚠️"
echo "1. Ensure your Trezor is connected and unlocked"
echo "2. Verify all addresses are correct:"
echo "   - Deployer: $DEPLOYER_ADDRESS"
echo "   - Player One: $PLAYER_ONE"
echo "   - Fee Recipient: $FEE_RECIPIENT"
echo "3. This will spend real POL tokens for gas"
echo "4. Double-check you're on Polygon Mainnet"
echo ""

read -p "Continue with mainnet deployment? (yes/no): " -r
if [[ ! $REPLY =~ ^[Yy][Ee][Ss]$ ]]; then
    echo "Deployment cancelled."
    exit 0
fi

echo "Deploying IPB contract to Polygon PoS mainnet..."

# Deploy with Trezor hardware wallet
FOUNDRY_PROFILE=deploy $FORGE_PATH script script/DeployIPB.s.sol \
    --rpc-url "$RPC_URL_POLYGON" \
    --sender "$DEPLOYER_ADDRESS" \
    --ledger \
    --broadcast \
    --verify \
    --etherscan-api-key "$POLYGONSCAN_API_KEY" \
    --verifier-url "$ETHERSCAN_API_URL" \
    --code-size-limit 32768 \
    -vvv

echo "=== Deployment Complete ==="
echo "Check the output above for the contract address"
echo "Verify the contract was deployed and verified on:"
echo "https://polygonscan.com/"
echo ""
echo "🔥 CRITICAL NEXT STEPS:"
echo "1. ✅ Test basic contract functionality"
echo "2. 🔐 Transfer admin to Gnosis Safe multisig"
echo "3. 📝 Document the contract address"
echo "4. 🧪 Run integration tests"
echo "5. 🚀 Announce deployment"
echo ""
echo "Contract Admin Transfer Command:"
echo "Use the transferAdmin(address newAdmin) function to transfer"
echo "admin rights from $DEPLOYER_ADDRESS to your Gnosis Safe"