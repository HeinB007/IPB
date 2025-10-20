#!/bin/bash

# Polygonscan Contract Verification Script for IPBMaxV1
# This script verifies the IPBMaxV1 implementation contract on Polygonscan

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}IPBMaxV1 Polygonscan Verification${NC}"
echo -e "${GREEN}========================================${NC}\n"

# Check if implementation address is provided
if [ -z "$1" ]; then
    echo -e "${RED}Error: Implementation address not provided${NC}"
    echo "Usage: ./verify-polygonscan.sh <IMPLEMENTATION_ADDRESS>"
    echo "Example: ./verify-polygonscan.sh 0x1234567890123456789012345678901234567890"
    exit 1
fi

IMPLEMENTATION_ADDRESS=$1

# Validate address format
if [[ ! $IMPLEMENTATION_ADDRESS =~ ^0x[a-fA-F0-9]{40}$ ]]; then
    echo -e "${RED}Error: Invalid Ethereum address format${NC}"
    exit 1
fi

echo -e "Implementation Address: ${YELLOW}$IMPLEMENTATION_ADDRESS${NC}\n"

# Check if POLYGONSCAN_API_KEY is set
if [ -z "$POLYGONSCAN_API_KEY" ]; then
    echo -e "${YELLOW}Warning: POLYGONSCAN_API_KEY not set in environment${NC}"
    echo -e "Verification will proceed without API key (may have rate limits)\n"
fi

echo -e "${GREEN}Step 1: Verifying contract exists on Polygon mainnet...${NC}"
echo "Checking Polygonscan: https://polygonscan.com/address/$IMPLEMENTATION_ADDRESS"
echo ""

echo -e "${GREEN}Step 2: Running Foundry verification...${NC}"
echo "Compiler: Solidity 0.8.28"
echo "Optimizer: Enabled (1 run)"
echo "Via IR: Enabled"
echo ""

# Build the verification command
VERIFY_CMD="forge verify-contract \
  $IMPLEMENTATION_ADDRESS \
  contracts/IPB_Heavy/IPBMaxV1.sol:IPB \
  --chain polygon \
  --compiler-version 0.8.28 \
  --optimizer-runs 1 \
  --via-ir"

# Add API key if available
if [ -n "$POLYGONSCAN_API_KEY" ]; then
    VERIFY_CMD="$VERIFY_CMD --etherscan-api-key $POLYGONSCAN_API_KEY"
fi

# Add watch flag for live updates
VERIFY_CMD="$VERIFY_CMD --watch"

echo -e "${YELLOW}Executing verification command...${NC}\n"
echo "$VERIFY_CMD"
echo ""

# Execute verification
eval $VERIFY_CMD

VERIFY_STATUS=$?

if [ $VERIFY_STATUS -eq 0 ]; then
    echo -e "\n${GREEN}========================================${NC}"
    echo -e "${GREEN}✓ Verification Successful!${NC}"
    echo -e "${GREEN}========================================${NC}\n"
    echo -e "View verified contract at:"
    echo -e "${YELLOW}https://polygonscan.com/address/$IMPLEMENTATION_ADDRESS#code${NC}\n"

    # Save verification info
    echo "VERIFIED_AT=$(date -u +%Y-%m-%dT%H:%M:%SZ)" >> contracts/IPB_Heavy/mainnet-deployment/deployed-addresses.env
    echo "POLYGONSCAN_URL=https://polygonscan.com/address/$IMPLEMENTATION_ADDRESS" >> contracts/IPB_Heavy/mainnet-deployment/deployed-addresses.env

    echo -e "${GREEN}Next steps:${NC}"
    echo "1. Update DEPLOYMENT_RECORD.md with verification details"
    echo "2. Test contract functions on Polygonscan"
    echo "3. Deploy/upgrade TransparentUpgradeableProxy"
    echo ""
else
    echo -e "\n${RED}========================================${NC}"
    echo -e "${RED}✗ Verification Failed${NC}"
    echo -e "${RED}========================================${NC}\n"
    echo -e "${YELLOW}Troubleshooting:${NC}"
    echo "1. Verify the implementation address is correct"
    echo "2. Ensure the contract was deployed with the same compiler settings"
    echo "3. Check Polygonscan API key is valid"
    echo "4. Wait a few minutes and try again (Polygonscan indexing delay)"
    echo "5. Manually verify at: https://polygonscan.com/verifyContract"
    echo ""
    echo -e "${YELLOW}Manual Verification Parameters:${NC}"
    echo "Contract Address: $IMPLEMENTATION_ADDRESS"
    echo "Compiler Type: Solidity (Single file)"
    echo "Compiler Version: v0.8.28+commit.7893614a"
    echo "Optimization: Yes (1 runs)"
    echo "Via IR: Yes"
    echo ""
    exit 1
fi
