#!/bin/bash

# Alternative deployment to Polygon Amoy Testnet using different RPC
# Uses disposable private key since Trezor doesn't support testnet

set -e

echo "=== IPB Deployment to Polygon Amoy (Alternative RPC) ==="
echo "Network: Polygon Amoy Testnet (Chain ID: 80002)"
echo "RPC URL: https://polygon-amoy-bor-rpc.publicnode.com"
echo "Currency: POL"
echo "Deployer: 0xe2624469f6dd9c03e7b02766f63993ca069884f9"

# Check if foundry is available
FORGE_PATH="/Users/heinbezuidenhout/.foundry/bin/forge"
if [ ! -f "$FORGE_PATH" ]; then
    echo "Error: Forge not found at $FORGE_PATH"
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

echo "Using alternative RPC endpoint..."

# Compile first
FOUNDRY_PROFILE=deploy $FORGE_PATH build

# Deploy using alternative RPC
FOUNDRY_PROFILE=deploy $FORGE_PATH script script/DeployIPB.s.sol \
    --rpc-url https://polygon-amoy-bor-rpc.publicnode.com \
    --private-key 7927b8b47bb4bf75f1206f199fac8dd268fcae03a138732a6ce4297c9667cf89 \
    --broadcast \
    --code-size-limit 32768 \
    --chain-id 80002 \
    --gas-limit 10000000 \
    --gas-price 30000000000 \
    -vvvv

echo "=== Deployment Complete ==="
echo "Contract should be visible at: https://amoy.polygonscan.com/"