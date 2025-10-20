#!/usr/bin/env bash
set -euo pipefail

if ! command -v cast >/dev/null 2>&1; then
  echo "cast not found on PATH. Install Foundry." >&2
  exit 1
fi

export POLYGON_MAINNET_RPC_URL="${POLYGON_MAINNET_RPC_URL:-https://rpc.ankr.com/polygon/22f91ef1a8486e307c1a8eba46a1243765e6ee06fbf8f332b2c9e449c095c849}"

DEFAULT_PROXY="0x1B148863941cb0daf252169DB627D59A659a89a7"
DEFAULT_BUSINESS_ADMIN="0x8c5aE2A8ea094203235bbe1D9fC0ACBee2cF22CD"
DEFAULT_DERIVATION_PATH="m/44'/60'/0'/0/0"

PROXY="${PROXY:-$DEFAULT_PROXY}"
BUSINESS_ADMIN="${BUSINESS_ADMIN:-$DEFAULT_BUSINESS_ADMIN}"
DERIVATION_PATH="${DERIVATION_PATH:-$DEFAULT_DERIVATION_PATH}"

SUBDIVIDE_NATIVE="$(cast to-wei 4 ether)"
MERGE_NATIVE="$(cast to-wei 4 ether)"
OFFER_NATIVE="$(cast to-wei 2 ether)"
MEDIA_NATIVE="$(cast to-wei 1 ether)"
MIN_NATIVE="$(cast to-wei 0.2 ether)"
LISTING_NATIVE="$(cast to-wei 1 ether)"
RENTAL_NATIVE="$(cast to-wei 1 ether)"

echo "Setting IPB native fee schedule via business admin ${BUSINESS_ADMIN}..."

cast send "${PROXY}" \
  "setFees(uint16,uint16,uint256,uint256,uint256,uint256,uint256,uint256,uint256)" \
  200 200 \
  "${SUBDIVIDE_NATIVE}" \
  "${MERGE_NATIVE}" \
  "${OFFER_NATIVE}" \
  "${MEDIA_NATIVE}" \
  "${MIN_NATIVE}" \
  "${LISTING_NATIVE}" \
  "${RENTAL_NATIVE}" \
  --trezor \
  --from "${BUSINESS_ADMIN}" \
  --mnemonic-derivation-path "${DERIVATION_PATH}" \
  --rpc-url "${POLYGON_MAINNET_RPC_URL}"

echo "Fee update transaction submitted. Verify values with:"
echo "cast call ${PROXY} \"mergeFeeNative()(uint256)\" --rpc-url ${POLYGON_MAINNET_RPC_URL}"
echo "cast call ${PROXY} \"subdivideFeeNative()(uint256)\" --rpc-url ${POLYGON_MAINNET_RPC_URL}"
echo "cast call ${PROXY} \"offerCreationFeeNative()(uint256)\" --rpc-url ${POLYGON_MAINNET_RPC_URL}"
