#!/bin/bash

# Deploy IPB to Local Anvil (Foundry)
# Pure Foundry deployment - no Hardhat dependencies

set -e

echo "=== IPB Local Deployment (Foundry/Anvil) ==="
echo ""

# Pre-flight safety checks
echo "🔍 Running upgrade safety suite..."
if ! ./UpgradeSafety.sh; then
    echo "❌ Upgrade safety checks failed"
    exit 1
fi
echo "✅ Upgrade safety suite passed"
echo ""

# Load environment variables
if [ ! -f .env-local ]; then
    echo "❌ Error: .env-local file not found"
    echo "Please create .env-local with the required configuration"
    exit 1
fi

source .env-local

# Export variables for Forge to access
export PRIVATE_KEY
export DEPLOYER
export APP_OWNER
export PLAYER_ONE
export FEE_RECIPIENT
export MEDIA_UPDATE_ADMIN
export TIMELOCK_MIN_DELAY
export TIMELOCK_PROPOSER
export TIMELOCK_EXECUTOR
export TIMELOCK_ADMIN
export ALLOW_ZERO_DELAY
export PROXY_ADMIN_OWNER

echo "🔧 Configuration:"
echo "   RPC URL: $RPC_URL"
echo "   Chain ID: $CHAIN_ID"
echo "   Deployer: $DEPLOYER"
echo "   App Owner: $APP_OWNER"
echo "   Player One: $PLAYER_ONE"
echo "   Fee Recipient: $FEE_RECIPIENT"
echo "   Media Update Admin: $MEDIA_UPDATE_ADMIN"
echo "   Timelock Min Delay: $TIMELOCK_MIN_DELAY seconds"
echo ""

# Check if Anvil is running
echo "🔍 Checking if Anvil is running at $RPC_URL..."
if ! curl -s -X POST -H "Content-Type: application/json" \
    --data '{"jsonrpc":"2.0","method":"eth_blockNumber","params":[],"id":1}' \
    $RPC_URL > /dev/null 2>&1; then
    echo "❌ Error: Cannot connect to Anvil at $RPC_URL"
    echo ""
    echo "Please start Anvil first:"
    echo "  anvil"
    echo ""
    echo "Or run the start script:"
    echo "  ./start-anvil.sh"
    echo ""
    exit 1
fi
echo "✅ Anvil is running"
echo ""

# Check if forge is available
if ! command -v forge &> /dev/null; then
    echo "❌ Error: forge not found"
    echo "Please install Foundry: curl -L https://foundry.paradigm.xyz | bash"
    echo "Then run: foundryup"
    exit 1
fi

echo "📦 Compiling contracts..."
forge build --force

echo ""
echo "🚀 Deploying IPBMax contracts to Anvil..."
echo ""

# Deploy using Forge script
# Using --code-size-limit 32768 to match Polygon PoS (not Ethereum's 24KB limit)
forge script script/DeployIPBProxy.s.sol:DeployIPBProxy \
    --rpc-url "$RPC_URL" \
    --private-key "$PRIVATE_KEY" \
    --broadcast \
    --code-size-limit 32768 \
    --legacy \
    -vv

# Check if deployment succeeded
if [ $? -eq 0 ]; then
    echo ""
    echo "✅ Deployment completed successfully!"
    echo ""

    # Extract proxy address from broadcast logs
    BROADCAST_DIR="broadcast/DeployIPBProxy.s.sol/$CHAIN_ID"
    if [ -f "$BROADCAST_DIR/run-latest.json" ]; then
        echo "📄 Deployment details saved to: $BROADCAST_DIR/run-latest.json"

        # Try to extract proxy address using jq if available
        if command -v jq &> /dev/null; then
            PROXY_ADDRESS=$(jq -r '.transactions[] | select(.contractName == "IPBMaxTransparentUpgradeableProxy") | .contractAddress' "$BROADCAST_DIR/run-latest.json" 2>/dev/null | head -1)
            if [ ! -z "$PROXY_ADDRESS" ] && [ "$PROXY_ADDRESS" != "null" ]; then
                echo ""
                echo "🎯 PROXY ADDRESS: $PROXY_ADDRESS"
                echo ""
            fi
        fi
    fi

    echo "📋 Next Steps:"
    echo "   1. Look for 'Proxy deployed at:' in the output above"
    echo "   2. Update your .env file with the proxy address:"
    echo "      CONTRACT_ADDRESS=<proxy_address>"
    echo "   3. Generate and copy the ABI:"
    echo "      forge build contracts/IPB_Heavy/IPBMaxV1.sol"
    echo "      jq '.abi' out/IPBMaxV1.sol/IPB.json > ../ABI.json"
    echo "      cp ../ABI.json ../frontEnd/vue-app/src/abis/"
    echo "   4. Verify the deployment:"
    echo "      ./verify-local-deployment.sh <proxy_address>"
    echo ""
else
    echo ""
    echo "❌ Deployment failed. Check the error messages above."
    exit 1
fi
