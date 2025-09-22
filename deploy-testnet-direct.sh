#!/bin/bash

# Direct deployment to Polygon Amoy Testnet - Force broadcast without simulation
# Uses disposable private key since Trezor doesn't support testnet

set -e

echo "=== IPB Direct Deployment to Polygon Amoy Testnet ==="
echo "Network: Polygon Amoy Testnet (Chain ID: 80002)"
echo "RPC URL: https://rpc-amoy.polygon.technology/"
echo "Currency: POL"
echo "Deployer: 0xe2624469f6dd9c03e7b02766f63993ca069884f9"
echo "Block Explorer: https://amoy.polygonscan.com/"

# Check if foundry is available
FORGE_PATH="/Users/heinbezuidenhout/.foundry/bin/forge"
if [ ! -f "$FORGE_PATH" ]; then
    echo "Error: Forge not found at $FORGE_PATH"
    echo "Please install Foundry or update the path"
    exit 1
fi

echo "Using Forge at: $FORGE_PATH"

# Export environment variables for Forge
export PLAYER_ONE=0xe324C26F4bD6554062241b1f5587048e04C505FA
export FEE_RECIPIENT=0xdC9014E2a5137A099cdBF9655A81E3eCEF31e53D
export SALE_FEE_BPS=250
export RENT_FEE_BPS=500
export SUBDIVIDE_FEE_NATIVE=5000000000000000000
export MERGE_FEE_NATIVE=5000000000000000000
export MIN_FEE_NATIVE=20000000000000000000

echo "Environment variables set:"
echo "  PLAYER_ONE: $PLAYER_ONE"
echo "  FEE_RECIPIENT: $FEE_RECIPIENT"

# Compile contracts first
echo "Compiling contracts..."
FOUNDRY_PROFILE=deploy $FORGE_PATH build

# Direct deployment with forced broadcast
echo "Deploying IPB contract to Amoy testnet (direct broadcast)..."

FOUNDRY_PROFILE=deploy $FORGE_PATH script script/DeployIPB.s.sol \
    --rpc-url https://rpc-amoy.polygon.technology/ \
    --private-key 7927b8b47bb4bf75f1206f199fac8dd268fcae03a138732a6ce4297c9667cf89 \
    --broadcast \
    --code-size-limit 32768 \
    --skip-simulation \
    --chain-id 80002 \
    --gas-limit 10000000 \
    --gas-price 20000000000 \
    -vvvv

echo "=== Deployment Complete ==="
echo "Check the output above for the contract address"
echo "If successful, you can verify the contract separately using:"
echo "forge verify-contract [CONTRACT_ADDRESS] IPB --etherscan-api-key VH51Y6SP9GK5PCXZ8NUECNZP9U4Z8WXSE4 --verifier-url https://api-amoy.polygonscan.com/api"