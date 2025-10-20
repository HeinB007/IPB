#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/../../../.." && pwd)"

if ! command -v forge >/dev/null 2>&1; then
  echo "forge not found on PATH. Install Foundry first." >&2
  exit 1
fi

if [[ -z "${PROXY:-}" || -z "${PROXY_ADMIN:-}" ]]; then
  echo "Set PROXY and PROXY_ADMIN environment variables before running this script." >&2
  exit 1
fi

export POLYGON_MAINNET_RPC_URL="${POLYGON_MAINNET_RPC_URL:-https://rpc.ankr.com/polygon/22f91ef1a8486e307c1a8eba46a1243765e6ee06fbf8f332b2c9e449c095c849}"
export POLYGONSCAN_API_KEY="${POLYGONSCAN_API_KEY:-SYFZ84Y8FKPS7HAGUMEBE33EWJBZ79W2XZ}"
export ETHERSCAN_API_KEY="${ETHERSCAN_API_KEY:-$POLYGONSCAN_API_KEY}"

if [[ -z "${ETHERSCAN_API_KEY}" ]]; then
  echo "POLYGONSCAN_API_KEY / ETHERSCAN_API_KEY must be set for verification." >&2
  exit 1
fi

LOGIC_DEFAULT="0x835521b19106FA34853E102573fe23c01f678c3A"
TIMELOCK_DEFAULT="0xf382df26DC2B6Abda1356e710B86c6AF66c5aE05"
INIT_CALLDATA_DEFAULT="0xc0c53b8b0000000000000000000000008c5ae2a8ea094203235bbe1d9fc0acbee2cf22cd000000000000000000000000e324c26f4bd6554062241b1f5587048e04c505fa000000000000000000000000dc9014e2a5137a099cdbf9655a81e3ecef31e53d"

LOGIC="${LOGIC:-$LOGIC_DEFAULT}"
TIMELOCK="${TIMELOCK:-$TIMELOCK_DEFAULT}"
INIT_CALLDATA="${INIT_CALLDATA:-$INIT_CALLDATA_DEFAULT}"

cd "${PROJECT_ROOT}/IPB"

echo "Verifying IPBMaxTransparentUpgradeableProxy at ${PROXY}..."
forge verify-contract \
  --chain 137 \
  --watch \
  "${PROXY}" \
  IPBMaxTransparentUpgradeableProxy \
  "$(cast abi-encode "constructor(address,address,bytes)" "${LOGIC}" "${TIMELOCK}" "${INIT_CALLDATA}")"

echo "Verifying IPBMaxProxyAdmin at ${PROXY_ADMIN}..."
forge verify-contract \
  --chain 137 \
  --watch \
  "${PROXY_ADMIN}" \
  IPBMaxProxyAdmin \
  "$(cast abi-encode \"constructor(address)\" \"${TIMELOCK}\")"

echo "Verification transactions submitted. Monitor Polygonscan for completion."
