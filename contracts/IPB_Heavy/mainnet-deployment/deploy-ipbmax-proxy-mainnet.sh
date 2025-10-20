#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/../../../.." && pwd)"

if ! command -v forge >/dev/null 2>&1; then
  echo "forge not found on PATH. Install Foundry first." >&2
  exit 1
fi

export POLYGON_MAINNET_RPC_URL="${POLYGON_MAINNET_RPC_URL:-https://rpc.ankr.com/polygon/22f91ef1a8486e307c1a8eba46a1243765e6ee06fbf8f332b2c9e449c095c849}"
export POLYGONSCAN_API_KEY="${POLYGONSCAN_API_KEY:-SYFZ84Y8FKPS7HAGUMEBE33EWJBZ79W2XZ}"
export ETHERSCAN_API_KEY="${ETHERSCAN_API_KEY:-$POLYGONSCAN_API_KEY}"

export DEPLOYER="${DEPLOYER:-0x3dD07fbDfF955b2706F41866577fA5e3F9974871}"
export LOGIC="${LOGIC:-0x835521b19106FA34853E102573fe23c01f678c3A}"
export TIMELOCK="${TIMELOCK:-0xf382df26DC2B6Abda1356e710B86c6AF66c5aE05}"
export BUSINESS_ADMIN="${BUSINESS_ADMIN:-0x8c5aE2A8ea094203235bbe1D9fC0ACBee2cF22CD}"
export PLAYER_ONE="${PLAYER_ONE:-0xe324C26F4bD6554062241b1f5587048e04C505FA}"
export FEE_RECIPIENT="${FEE_RECIPIENT:-0xdC9014E2a5137A099cdBF9655A81E3eCEF31e53D}"

VERIFY_ARGS=()
if [[ -n "${ETHERSCAN_API_KEY:-}" ]]; then
  VERIFY_ARGS=(--verify)
else
  echo "No Polygonscan API key detected; skipping automatic verification." >&2
  echo "You can verify later with forge verify-contract." >&2
fi

cd "${PROJECT_ROOT}/IPB"

forge script script/DeployIPBMaxProxyMainnet.s.sol \
  --rpc-url "${POLYGON_MAINNET_RPC_URL}" \
  --chain 137 \
  --trezor \
  --mnemonic-derivation-paths "m/44'/60'/0'/0/0" \
  --sender "${DEPLOYER}" \
  --broadcast \
  "${VERIFY_ARGS[@]}" \
  -vvvv
