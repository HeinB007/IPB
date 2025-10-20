#!/usr/bin/env bash

set -euo pipefail

print_usage() {
  cat <<'EOF'
Usage: ./UpgradeSafety.sh [options]

Options:
  --candidate <path:Contract>  Fully qualified contract identifier for the new implementation
                               (default: contracts/IPB_Heavy/IPBMaxV2.sol:IPBMaxV2)
  --fork-url <rpc>             Optional RPC endpoint to run fork-based checks (skipped if test file absent)
  --skip-build                 Skip forge clean/build (expects latest artifacts to exist)
  -h, --help                   Show this help message

The script must be executed from the repository root or the IPB directory.
EOF
}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -f "$SCRIPT_DIR/foundry.toml" ]]; then
  PROJECT_DIR="$SCRIPT_DIR"
else
  PROJECT_DIR="$SCRIPT_DIR/IPB"
fi

CANDIDATE_ID="contracts/IPB_Heavy/IPBMaxV2.sol:IPBMaxV2"
FORK_URL=""
RUN_BUILD=1

while [[ $# -gt 0 ]]; do
  case "$1" in
    --candidate)
      CANDIDATE_ID="$2"
      shift 2
      ;;
    --fork-url)
      FORK_URL="$2"
      shift 2
      ;;
    --skip-build)
      RUN_BUILD=0
      shift
      ;;
    -h|--help)
      print_usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      print_usage
      exit 1
      ;;
  esac
done

artifact_path_for() {
  local identifier="$1"
  local source_path="${identifier%%:*}"
  local contract_name="${identifier##*:}"
  local source_file
  source_file="$(basename "$source_path")"
  echo "$PROJECT_DIR/out/$source_file/$contract_name.json"
}

require_file() {
  local file="$1"
  local message="$2"
  if [[ ! -f "$file" ]]; then
    echo "$message" >&2
    exit 1
  fi
}

diff_storage_prefix() {
  local baseline_file="$1"
  local candidate_file="$2"

  local baseline_tmp candidate_tmp candidate_head
  baseline_tmp="$(mktemp)"
  candidate_tmp="$(mktemp)"
  candidate_head="$(mktemp)"

  jq -r '.storage[] | select(.label != "__gap") | "\(.slot)|\(.offset)|\(.label)|\((.type) | gsub("[0-9]+";""))"' "$baseline_file" > "$baseline_tmp"
  jq -r '.storage[] | select(.label != "__gap") | "\(.slot)|\(.offset)|\(.label)|\((.type) | gsub("[0-9]+";""))"' "$candidate_file" > "$candidate_tmp"

  local baseline_count
  baseline_count=$(wc -l < "$baseline_tmp")
  head -n "$baseline_count" "$candidate_tmp" > "$candidate_head"

  if [[ "$(wc -l < "$candidate_tmp")" -lt "$baseline_count" ]]; then
    echo "Candidate layout has fewer slots than baseline. Found $(wc -l < "$candidate_tmp"), expected at least $baseline_count." >&2
    exit 1
  fi

  if ! diff -u "$baseline_tmp" "$candidate_head" >/dev/null; then
    echo "Storage layout mismatch: candidate modified existing slots. Detailed diff:" >&2
    diff -u "$baseline_tmp" "$candidate_head" >&2 || true
    exit 1
  fi

  rm -f "$baseline_tmp" "$candidate_tmp" "$candidate_head"
}

check_gap() {
  local baseline_file="$1"
  local candidate_file="$2"

  local baseline_gap candidate_gap
  baseline_gap="$(jq -r '.storage[] | select(.label=="__gap") | .type // empty' "$baseline_file")"
  candidate_gap="$(jq -r '.storage[] | select(.label=="__gap") | .type // empty' "$candidate_file")"

  if [[ -z "$baseline_gap" || -z "$candidate_gap" ]]; then
    echo "Gap information missing in baseline or candidate layout." >&2
    exit 1
  fi

  local extract_length='s/[^0-9]*\([0-9]\+\).*/\1/p'
  local baseline_len candidate_len
  baseline_len="$(printf '%s\n' "$baseline_gap" | sed -n "$extract_length")"
  candidate_len="$(printf '%s\n' "$candidate_gap" | sed -n "$extract_length")"

  if [[ -z "$baseline_len" || -z "$candidate_len" ]]; then
    echo "Unable to determine __gap length from layout types." >&2
    exit 1
  fi

  if (( candidate_len > baseline_len )); then
    echo "__gap length increased from $baseline_len to $candidate_len. Only reductions are expected when appending new variables." >&2
    exit 1
  fi
}

run_forge() {
  local args=("$@")
  echo "forge ${args[*]}"
  forge "${args[@]}"
}

pushd "$PROJECT_DIR" >/dev/null

if (( RUN_BUILD == 1 )); then
  run_forge clean
  run_forge build
fi

run_forge test --match-path test/upgrade/UpgradeSafety.t.sol

BASELINE_FILE="$PROJECT_DIR/test/upgrade/baseline/IPBMaxV1.storage.json"
require_file "$BASELINE_FILE" "Baseline storage layout file not found at $BASELINE_FILE. Rebuild and ensure baseline is checked in."

CURRENT_V1_LAYOUT="$(mktemp)"
jq '.storageLayout' "$PROJECT_DIR/out/IPBMaxV1.sol/IPB.json" > "$CURRENT_V1_LAYOUT"

if ! diff -u "$BASELINE_FILE" "$CURRENT_V1_LAYOUT" >/dev/null; then
  echo "Baseline drift detected for IPBMaxV1 storage layout. Please review changes before proceeding." >&2
  diff -u "$BASELINE_FILE" "$CURRENT_V1_LAYOUT" >&2 || true
  exit 1
fi

CANDIDATE_ARTIFACT="$(artifact_path_for "$CANDIDATE_ID")"
require_file "$CANDIDATE_ARTIFACT" "Candidate artifact not found: $CANDIDATE_ARTIFACT. Ensure the contract identifier is correct and run forge build."

CANDIDATE_LAYOUT="$(mktemp)"
jq '.storageLayout' "$CANDIDATE_ARTIFACT" > "$CANDIDATE_LAYOUT"

diff_storage_prefix "$BASELINE_FILE" "$CANDIDATE_LAYOUT"
check_gap "$BASELINE_FILE" "$CANDIDATE_LAYOUT"

if [[ -n "$FORK_URL" && -f "$PROJECT_DIR/test/upgrade/UpgradeSafetyFork.t.sol" ]]; then
  run_forge test --fork-url "$FORK_URL" --match-path test/upgrade/UpgradeSafetyFork.t.sol
fi

rm -f "$CURRENT_V1_LAYOUT" "$CANDIDATE_LAYOUT"

echo "✅ Upgrade safety checks completed successfully."

popd >/dev/null
