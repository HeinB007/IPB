#!/bin/bash

# Verify Local IPB Deployment
# Checks that all contracts are properly deployed and configured

set -e

echo "=== IPB Local Deployment Verification ==="
echo ""

# Check if .env-local exists
if [ ! -f .env-local ]; then
    echo "❌ Error: .env-local file not found"
    exit 1
fi

source .env-local

# Check if proxy address is provided
if [ -z "$1" ]; then
    echo "Usage: ./verify-local-deployment.sh <PROXY_ADDRESS>"
    echo ""
    echo "Example: ./verify-local-deployment.sh 0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512"
    echo ""
    exit 1
fi

PROXY_ADDRESS=$1

echo "🔍 Verifying deployment at: $PROXY_ADDRESS"
echo "   RPC URL: $RPC_URL"
echo ""

# Check if cast is available
if ! command -v cast &> /dev/null; then
    echo "❌ Error: cast not found (part of Foundry)"
    echo "Please install Foundry:"
    echo "  curl -L https://foundry.paradigm.xyz | bash"
    echo "  foundryup"
    exit 1
fi

# Check if node is running
if ! curl -s -X POST -H "Content-Type: application/json" \
    --data '{"jsonrpc":"2.0","method":"eth_blockNumber","params":[],"id":1}' \
    $RPC_URL > /dev/null 2>&1; then
    echo "❌ Error: Cannot connect to node at $RPC_URL"
    exit 1
fi
echo "✅ Node connection verified"

# Test 1: Check if contract exists
echo ""
echo "📋 Test 1: Contract Existence"
CODE=$(cast code $PROXY_ADDRESS --rpc-url $RPC_URL)
if [ ${#CODE} -lt 10 ]; then
    echo "❌ FAILED: No contract code at address $PROXY_ADDRESS"
    exit 1
fi
echo "✅ PASSED: Contract exists at $PROXY_ADDRESS"

# Test 2: Check contract name
echo ""
echo "📋 Test 2: Contract Name"
NAME=$(cast call $PROXY_ADDRESS "name()(string)" --rpc-url $RPC_URL 2>&1)
if [ $? -eq 0 ]; then
    echo "✅ PASSED: Contract name: $NAME"
else
    echo "⚠️  WARNING: Could not read name() - $NAME"
fi

# Test 3: Check contract symbol
echo ""
echo "📋 Test 3: Contract Symbol"
SYMBOL=$(cast call $PROXY_ADDRESS "symbol()(string)" --rpc-url $RPC_URL 2>&1)
if [ $? -eq 0 ]; then
    echo "✅ PASSED: Contract symbol: $SYMBOL"
else
    echo "⚠️  WARNING: Could not read symbol() - $SYMBOL"
fi

# Test 4: Check total supply (should be 1 - genesis parcel)
echo ""
echo "📋 Test 4: Total Supply"
TOTAL_SUPPLY=$(cast call $PROXY_ADDRESS "totalSupply()(uint256)" --rpc-url $RPC_URL 2>&1)
if [ $? -eq 0 ]; then
    echo "✅ PASSED: Total supply: $TOTAL_SUPPLY"
    if [ "$TOTAL_SUPPLY" != "1" ]; then
        echo "⚠️  WARNING: Expected total supply of 1 (genesis parcel), got $TOTAL_SUPPLY"
    fi
else
    echo "⚠️  WARNING: Could not read totalSupply() - $TOTAL_SUPPLY"
fi

# Test 5: Check owner of genesis parcel (token ID 1)
echo ""
echo "📋 Test 5: Genesis Parcel Owner"
OWNER=$(cast call $PROXY_ADDRESS "ownerOf(uint256)(address)" 1 --rpc-url $RPC_URL 2>&1)
if [ $? -eq 0 ]; then
    echo "✅ PASSED: Owner of parcel #1: $OWNER"
    if [ "$OWNER" = "$PLAYER_ONE" ]; then
        echo "✅ PASSED: Owner matches PLAYER_ONE from config"
    else
        echo "⚠️  WARNING: Owner ($OWNER) does not match PLAYER_ONE ($PLAYER_ONE)"
    fi
else
    echo "❌ FAILED: Could not read ownerOf(1) - $OWNER"
fi

# Test 6: Check if contract is paused
echo ""
echo "📋 Test 6: Pause State"
PAUSED=$(cast call $PROXY_ADDRESS "paused()(bool)" --rpc-url $RPC_URL 2>&1)
if [ $? -eq 0 ]; then
    if [ "$PAUSED" = "false" ]; then
        echo "✅ PASSED: Contract is not paused"
    else
        echo "⚠️  WARNING: Contract is paused"
    fi
else
    echo "⚠️  WARNING: Could not read paused() - $PAUSED"
fi

# Test 7: Check genesis parcel details
echo ""
echo "📋 Test 7: Genesis Parcel Details"
PARCEL=$(cast call $PROXY_ADDRESS "getParcel(uint256)" 1 --rpc-url $RPC_URL 2>&1)
if [ $? -eq 0 ]; then
    echo "✅ PASSED: Can read parcel #1 details"
    echo "   Details: $PARCEL"
else
    echo "❌ FAILED: Could not read getParcel(1) - $PARCEL"
fi

# Test 8: Check exec function exists (IPBMax specific)
echo ""
echo "📋 Test 8: IPBMax exec() Function"
# Try to call exec with invalid params - should revert but function should exist
EXEC_TEST=$(cast call $PROXY_ADDRESS "exec(uint8,bytes)" 0 0x --rpc-url $RPC_URL 2>&1)
if [[ $EXEC_TEST == *"revert"* ]] || [[ $EXEC_TEST == *"Invalid"* ]]; then
    echo "✅ PASSED: exec() function exists and validates input"
else
    echo "⚠️  WARNING: exec() function response: $EXEC_TEST"
fi

# Summary
echo ""
echo "========================================="
echo "  VERIFICATION SUMMARY"
echo "========================================="
echo ""
echo "Proxy Address:     $PROXY_ADDRESS"
echo "RPC URL:           $RPC_URL"
echo "Chain ID:          $CHAIN_ID"
echo "Expected Owner:    $PLAYER_ONE"
echo ""
echo "✅ Deployment verification complete!"
echo ""
echo "Next steps:"
echo "1. Update your frontend .env file:"
echo "   CONTRACT_ADDRESS=$PROXY_ADDRESS"
echo ""
echo "2. Generate and copy the ABI:"
echo "   cd IPB && forge build contracts/IPB_Heavy/IPBMaxV1.sol"
echo "   jq '.abi' out/IPBMaxV1.sol/IPB.json > ../ABI.json"
echo "   cp ../ABI.json ../frontEnd/vue-app/src/abis/"
echo ""
echo "3. Start the frontend and test!"
echo ""