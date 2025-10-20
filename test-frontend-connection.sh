#!/bin/bash

# Test Frontend Connection to Deployed IPBMax Contracts
# Verifies that the frontend can read contract data from the deployed proxy

set -e

echo "=== Testing Frontend Connection to IPBMax Contracts ==="
echo ""

PROXY_ADDRESS="0x9fE46736679d2D9a65F0992F2272dE9f3c7fa6e0"
RPC_URL="http://localhost:8545"

# Check if Anvil is running
echo "🔍 Checking Anvil connection..."
if ! curl -s -X POST -H "Content-Type: application/json" \
    --data '{"jsonrpc":"2.0","method":"eth_blockNumber","params":[],"id":1}' \
    $RPC_URL > /dev/null 2>&1; then
    echo "❌ Error: Cannot connect to Anvil at $RPC_URL"
    echo "Please start Anvil first with: ./start-anvil.sh"
    exit 1
fi
echo "✅ Anvil is running"
echo ""

# Test basic contract reads (same as frontend will do)
echo "📋 Testing contract reads (simulating frontend queries)..."
echo ""

echo "1️⃣ Contract Name:"
NAME=$(cast call $PROXY_ADDRESS "name()(string)" --rpc-url $RPC_URL)
echo "   $NAME"
if [ "$NAME" != "\"Interplanetary Billboard\"" ]; then
    echo "   ❌ Expected 'Interplanetary Billboard', got: $NAME"
    exit 1
fi
echo "   ✅ Pass"
echo ""

echo "2️⃣ Contract Symbol:"
SYMBOL=$(cast call $PROXY_ADDRESS "symbol()(string)" --rpc-url $RPC_URL)
echo "   $SYMBOL"
if [ "$SYMBOL" != "\"IPB\"" ]; then
    echo "   ❌ Expected 'IPB', got: $SYMBOL"
    exit 1
fi
echo "   ✅ Pass"
echo ""

echo "3️⃣ Total Supply:"
SUPPLY=$(cast call $PROXY_ADDRESS "totalSupply()(uint256)" --rpc-url $RPC_URL)
echo "   $SUPPLY (genesis parcel)"
if [ "$SUPPLY" != "1" ]; then
    echo "   ❌ Expected 1"
    exit 1
fi
echo "   ✅ Pass"
echo ""

echo "4️⃣ Genesis Parcel Owner:"
OWNER=$(cast call $PROXY_ADDRESS "ownerOf(uint256)(address)" 1 --rpc-url $RPC_URL)
echo "   $OWNER"
EXPECTED_OWNER="0x70997970C51812dc3A010C7d01b50e0d17dc79C8"
if [ "$OWNER" != "$EXPECTED_OWNER" ]; then
    echo "   ❌ Expected $EXPECTED_OWNER"
    exit 1
fi
echo "   ✅ Pass (matches PLAYER_ONE from .env-local)"
echo ""

echo "5️⃣ Contract Paused State:"
PAUSED=$(cast call $PROXY_ADDRESS "paused()(bool)" --rpc-url $RPC_URL)
echo "   Paused: $PAUSED"
if [ "$PAUSED" = "true" ]; then
    echo "   ❌ Contract should not be paused"
    exit 1
fi
echo "   ✅ Pass (contract is active)"
echo ""

echo "6️⃣ Genesis Parcel Details (getParcel):"
PARCEL_DATA=$(cast call $PROXY_ADDRESS "getParcel(uint256)" 1 --rpc-url $RPC_URL)
if [ -z "$PARCEL_DATA" ]; then
    echo "   ❌ Failed to retrieve parcel data"
    exit 1
fi
echo "   ✅ Pass (parcel data retrieved)"
echo ""

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "✅ All frontend connection tests passed!"
echo ""
echo "Frontend Configuration:"
echo "  Contract Address: $PROXY_ADDRESS"
echo "  RPC URL: $RPC_URL"
echo "  .env file: frontEnd/vue-app/.env.development"
echo ""
echo "Next Steps:"
echo "  1. Start the frontend: cd frontEnd/vue-app && npm run dev"
echo "  2. Connect MetaMask to localhost:8545 (Chain ID: 31337)"
echo "  3. Import test account private key:"
echo "     0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80"
echo "  4. Test parcel operations in the UI"
echo ""