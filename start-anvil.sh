#!/bin/bash

# Start Anvil (Foundry's local node simulating Polygon PoS)
# Configured for IPB development

echo "=== Starting Anvil (Polygon PoS Local Simulation) ==="
echo ""

# Check if anvil is available
if ! command -v anvil &> /dev/null; then
    echo "❌ Error: anvil not found"
    echo ""
    echo "Please install Foundry:"
    echo "  curl -L https://foundry.paradigm.xyz | bash"
    echo "  foundryup"
    echo ""
    exit 1
fi

echo "🚀 Starting Anvil simulating Polygon PoS..."
echo ""
echo "Configuration:"
echo "  - Chain ID: 31337 (Anvil default)"
echo "  - Port: 8545"
echo "  - Accounts: 10 (each with 10,000 POL)"
echo "  - Block time: 1 second (simulating Polygon)"
echo "  - Code size limit: 32KB (Polygon PoS limit)"
echo ""
echo "Test Accounts (from .env-local):"
echo "  #0: 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266 (Deployer/Owner)"
echo "  #1: 0x70997970C51812dc3A010C7d01b50e0d17dc79C8 (Player One)"
echo "  #2: 0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC (Fee Recipient)"
echo "  #3: 0x90F79bf6EB2c4f870365E785982E1f101E93b906 (Governance)"
echo ""
echo "Private Key (Test Account #0):"
echo "  0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80"
echo ""
echo "Once Anvil is running, deploy contracts with:"
echo "  ./deploy-local.sh"
echo ""
echo "Press Ctrl+C to stop Anvil"
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

# Start anvil with optimal settings for development
# Using Polygon PoS code size limit (32KB instead of Ethereum's 24KB)
# Block time: 1 second (simulating Polygon PoS block time)
anvil \
    --chain-id 31337 \
    --port 8545 \
    --accounts 10 \
    --balance 10000 \
    --derivation-path "m/44'/60'/0'/0/" \
    --block-time 1 \
    --code-size-limit 32768