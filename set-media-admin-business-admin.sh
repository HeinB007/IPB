#!/usr/bin/env bash
set -euo pipefail

if ! command -v cast >/dev/null 2>&1; then
  echo "cast not found on PATH. Install Foundry." >&2
  exit 1
fi

export POLYGON_MAINNET_RPC_URL="${POLYGON_MAINNET_RPC_URL:-https://rpc.ankr.com/polygon/22f91ef1a8486e307c1a8eba46a1243765e6ee06fbf8f332b2c9e449c095c849}"

DEFAULT_PROXY="0x1B148863941cb0daf252169DB627D59A659a89a7"
DEFAULT_BUSINESS_ADMIN="0x8c5aE2A8ea094203235bbe1D9fC0ACBee2cF22CD"
DEFAULT_MEDIA_UPDATE_ADMIN="0x8c0Ae8E42443a778c90EC9df2673Fe89f50babD7"
DEFAULT_DERIVATION_PATH="m/44'/60'/0'/0/0"

PROXY="${PROXY:-$DEFAULT_PROXY}"
BUSINESS_ADMIN="${BUSINESS_ADMIN:-$DEFAULT_BUSINESS_ADMIN}"
MEDIA_UPDATE_ADMIN="${MEDIA_UPDATE_ADMIN:-$DEFAULT_MEDIA_UPDATE_ADMIN}"
DERIVATION_PATH="${DERIVATION_PATH:-$DEFAULT_DERIVATION_PATH}"

echo "Assigning media update admin ${MEDIA_UPDATE_ADMIN} via business admin ${BUSINESS_ADMIN}..."

cast send "${PROXY}" \
  "setMediaUpdateAdmin(address)" \
  "${MEDIA_UPDATE_ADMIN}" \
  --trezor \
  --from "${BUSINESS_ADMIN}" \
  --mnemonic-derivation-path "${DERIVATION_PATH}" \
  --rpc-url "${POLYGON_MAINNET_RPC_URL}"

echo "Transaction submitted. Confirm with:"
echo "cast call ${PROXY} \"mediaUpdateAdmin()(address)\" --rpc-url ${POLYGON_MAINNET_RPC_URL}"
