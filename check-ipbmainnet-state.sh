#!/usr/bin/env bash
set -euo pipefail

# --- CONFIG (override via env if needed) ---
RPC="${POLYGON_MAINNET_RPC_URL:-https://rpc.ankr.com/polygon/22f91ef1a8486e307c1a8eba46a1243765e6ee06fbf8f332b2c9e449c095c849}"
PROXY="${PROXY:-0x1B148863941cb0daf252169DB627D59A659a89a7}"
TIMELOCK="${TIMELOCK:-0xf382df26DC2B6Abda1356e710B86c6AF66c5aE05}"
LOGIC="${LOGIC:-0x835521b19106FA34853E102573fe23c01f678c3A}"

# Expected addresses (used only for printing comparisons)
BUSINESS_ADMIN_EXP="${BUSINESS_ADMIN_EXP:-0x8c5aE2A8ea094203235bbe1D9fC0ACBee2cF22CD}"
FEE_RECIPIENT_EXP="${FEE_RECIPIENT_EXP:-0xdC9014E2a5137A099cdBF9655A81E3eCEF31e53D}"
PLAYER_ONE_EXP="${PLAYER_ONE_EXP:-0xe324C26F4bD6554062241b1f5587048e04C505FA}"
MEDIA_ADMIN_EXP="${MEDIA_ADMIN_EXP:-0x8c0Ae8E42443a778c90EC9df2673Fe89f50babD7}"

echo "=== Proxy wiring ==="
PROXY_ADMIN=$(cast call "$PROXY" "proxyAdmin()(address)" --rpc-url "$RPC" | tr -d '\r')
echo "proxyAdmin():          $PROXY_ADMIN"

OWNER=$(cast call "$PROXY_ADMIN" "owner()(address)" --rpc-url "$RPC" | tr -d '\r')
echo "ProxyAdmin.owner():    $OWNER      (expected $TIMELOCK)"

IMPL=$(cast call "$PROXY" "currentImplementation()(address)" --rpc-url "$RPC" | tr -d '\r')
echo "currentImplementation: $IMPL       (expected $LOGIC)"

echo
echo "=== Implementation state (via proxy) ==="
ADMIN=$(cast call "$PROXY" "admin()(address)" --rpc-url "$RPC" | tr -d '\r')
echo "admin():               $ADMIN      (expected $BUSINESS_ADMIN_EXP)"

FEE_RECIP=$(cast call "$PROXY" "feeRecipient()(address)" --rpc-url "$RPC" | tr -d '\r')
echo "feeRecipient():        $FEE_RECIP  (expected $FEE_RECIPIENT_EXP)"

OWNER1=$(cast call "$PROXY" "ownerOf(uint256)(address)" 1 --rpc-url "$RPC" | tr -d '\r')
echo "ownerOf(1):            $OWNER1     (expected $PLAYER_ONE_EXP)"

VER=$(cast call "$PROXY" "version()(string)" --rpc-url "$RPC" | tr -d '\r')
echo "version():             $VER        (expected IPB_v1)"

echo
echo "=== Media admin ==="
MEDIA_ADMIN=$(cast call "$PROXY" "mediaUpdateAdmin()(address)" --rpc-url "$RPC" | tr -d '\r')
echo "mediaUpdateAdmin():    $MEDIA_ADMIN (expected $MEDIA_ADMIN_EXP)"

echo
echo "=== Fee schedule (native POL amounts) ==="
MERGE_RAW=$(cast call "$PROXY" "mergeFeeNative()(uint256)" --rpc-url "$RPC" | tr -d '\r' | awk '{print $1}')
SUBDIV_RAW=$(cast call "$PROXY" "subdivideFeeNative()(uint256)" --rpc-url "$RPC" | tr -d '\r' | awk '{print $1}')
OFFER_RAW=$(cast call "$PROXY" "offerCreationFeeNative()(uint256)" --rpc-url "$RPC" | tr -d '\r' | awk '{print $1}')
SALE_BPS=$(cast call "$PROXY" "saleFeeBps()(uint16)" --rpc-url "$RPC" | tr -d '\r' | awk '{print $1}')
RENT_BPS=$(cast call "$PROXY" "rentFeeBps()(uint16)" --rpc-url "$RPC" | tr -d '\r' | awk '{print $1}')

# Convert wei to POL (ether) using decimals to avoid scientific notation parsing issues
MERGE_POL=$(cast from-wei "$MERGE_RAW")
SUBDIV_POL=$(cast from-wei "$SUBDIV_RAW")
OFFER_POL=$(cast from-wei "$OFFER_RAW")

echo "mergeFeeNative:        $MERGE_RAW wei  (~ $MERGE_POL POL)  (expected 4 POL)"
echo "subdivideFeeNative:    $SUBDIV_RAW wei (~ $SUBDIV_POL POL) (expected 4 POL)"
echo "offerCreationFeeNative:$OFFER_RAW wei  (~ $OFFER_POL POL)  (expected 2 POL)"
echo "saleFeeBps:            $SALE_BPS       (expected 200)"
echo "rentFeeBps:            $RENT_BPS       (expected 200)"

echo
echo "=== Timelock ==="
MIN_DELAY=$(cast call "$TIMELOCK" "getMinDelay()(uint256)" --rpc-url "$RPC" | tr -d '\r')
echo "getMinDelay():         $MIN_DELAY seconds"
