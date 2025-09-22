#!/bin/bash

# Deploy IPB to Polygon Amoy Testnet
# Uses disposable private key since Trezor doesn't support testnet

set -e

echo "=== IPB Deployment to Polygon Amoy Testnet ==="

# Load environment variables
source .env-testnet

# Export variables for Forge to access
export PLAYER_ONE
export FEE_RECIPIENT
export SALE_FEE_BPS
export RENT_FEE_BPS
export SUBDIVIDE_FEE_NATIVE
export MERGE_FEE_NATIVE
export MIN_FEE_NATIVE

# Validate required environment variables
if [ -z "$PRIVATE_KEY" ]; then
    echo "Error: PRIVATE_KEY not set in .env-testnet"
    exit 1
fi

if [ -z "$RPC_URL_AMOY" ]; then
    echo "Error: RPC_URL_AMOY not set in .env-testnet"
    exit 1
fi

if [ -z "$POLYGONSCAN_API_KEY" ]; then
    echo "Error: POLYGONSCAN_API_KEY not set in .env-testnet"
    exit 1
fi

echo "Network: Polygon Amoy Testnet"
echo "RPC URL: $RPC_URL_AMOY"
echo "Chain ID: $CHAIN_ID"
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

# Deploy with verification
echo "Deploying IPB contract to Amoy testnet..."

FOUNDRY_PROFILE=deploy $FORGE_PATH script script/DeployIPB.s.sol \
    --rpc-url "$RPC_URL_AMOY" \
    --private-key "$PRIVATE_KEY" \
    --broadcast \
    --verify \
    --etherscan-api-key "$POLYGONSCAN_API_KEY" \
    --verifier-url "$ETHERSCAN_API_URL" \
    --code-size-limit 32768 \
    -vvv

echo "=== Deployment Complete ==="
echo "Check the output above for the contract address"
echo "Verify the contract was deployed and verified on:"
echo "https://amoy.polygonscan.com/"
echo ""
echo "Next steps:"
echo "1. Test basic contract functionality"
echo "2. Prepare for mainnet deployment with Trezor"
echo "3. Consider rotating the testnet private key"