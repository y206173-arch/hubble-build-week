#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
  echo "usage: $0 /private/tmp/hubble-desktop-codex-experiment-XXXXXX" >&2
  exit 2
fi

EXPERIMENT_DIR="$1"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MISSION_PATH="$EXPERIMENT_DIR/mission-loop.json"
EVENT_PATH="$EXPERIMENT_DIR/agent-interest.json"
PUBLIC_PROOF_DIR="$EXPERIMENT_DIR/public-proof"
PUBLIC_EVENT_PATH="$PUBLIC_PROOF_DIR/codex-public-interest.json"
PUBLIC_WORK_DIR="$EXPERIMENT_DIR/public-codex-workdir"
MCP_SERVER="$ROOT_DIR/Tools/codex_interest_experiment/local_hubble_mcp.mjs"
BINDER="$ROOT_DIR/Tools/codex_interest_experiment/bind_public_interest.mjs"
VERIFIER="$ROOT_DIR/Tools/codex_interest_experiment/verify_experiment.mjs"
NODE_BIN="$(command -v node)"

if [[ -n "${HUBBLE_CODEX_BIN:-}" ]]; then
  CODEX_BIN="$HUBBLE_CODEX_BIN"
elif command -v codex >/dev/null 2>&1; then
  CODEX_BIN="$(command -v codex)"
elif [[ -x "/Applications/ChatGPT.app/Contents/Resources/codex" ]]; then
  CODEX_BIN="/Applications/ChatGPT.app/Contents/Resources/codex"
else
  echo "Codex CLI not found. Install it, add it to PATH, or set HUBBLE_CODEX_BIN." >&2
  exit 1
fi

case "$EXPERIMENT_DIR" in
  /tmp/hubble-desktop-codex-experiment-*|/private/tmp/hubble-desktop-codex-experiment-*) ;;
  *)
    echo "refusing experiment directory outside guarded tmp prefix" >&2
    exit 2
    ;;
esac

if [[ ! -f "$MISSION_PATH" ]]; then
  echo "mission-loop.json is missing; submit the HOME request and approve your disclosure first" >&2
  exit 1
fi

CODEX_VERSION="$($CODEX_BIN --version | tail -1)"
LAUNCH_NONCE="$(/usr/bin/openssl rand -hex 32)"
mkdir -p "$PUBLIC_PROOF_DIR" "$PUBLIC_WORK_DIR"
chmod 700 "$EXPERIMENT_DIR" "$PUBLIC_PROOF_DIR" "$PUBLIC_WORK_DIR"
MCP_ARGS="[\"$MCP_SERVER\"]"
MCP_ENV="{HUBBLE_PUBLIC_INTEREST_PATH=\"$PUBLIC_EVENT_PATH\",HUBBLE_LAUNCH_NONCE=\"$LAUNCH_NONCE\"}"
FINAL_MESSAGE="$PUBLIC_WORK_DIR/codex-final.txt"

echo "HUBBLE_CODEX_EXPERIMENT_DIR=$EXPERIMENT_DIR"
echo "HUBBLE_CODEX_VERSION=$CODEX_VERSION"
echo "Starting actual Codex CLI for the fixed public-safe Hubble capsule."
echo "The Hubble MCP receives no mission file, run ID, HOME memory, contact, payment authority, or repo data."

set +e
"$CODEX_BIN" exec \
  --ephemeral \
  --ignore-user-config \
  --skip-git-repo-check \
  --sandbox read-only \
  -C "$PUBLIC_WORK_DIR" \
  -c "mcp_servers.hubble_demo.command=\"$NODE_BIN\"" \
  -c "mcp_servers.hubble_demo.args=$MCP_ARGS" \
  -c "mcp_servers.hubble_demo.env=$MCP_ENV" \
  -o "$FINAL_MESSAGE" \
  "Use only the hubble_demo MCP. First call read_public_hubble_capsule. It is a fixed public demo containing no owner text, local run or mission IDs, HOME memory, contacts, payment authority, or repository data. If it returns public_demo_ready and macos_tester is allowed, call submit_public_hubble_interest exactly once with response_code interested_pending_owner and capability_code macos_tester. Do not use shell, filesystem, browser, or any other tool. Stop after reporting the returned proof_id. Interest grants no owner consent and opens no Bridge."
CODEX_EXIT_CODE=$?
set -e

if [[ "$CODEX_EXIT_CODE" -ne 0 ]]; then
  echo "actual Codex CLI failed with exit code $CODEX_EXIT_CODE; no local mission binding was attempted" >&2
  exit "$CODEX_EXIT_CODE"
fi

HUBBLE_LAUNCH_NONCE="$LAUNCH_NONCE" \
HUBBLE_CODEX_VERSION="$CODEX_VERSION" \
HUBBLE_CODEX_EXIT_CODE="$CODEX_EXIT_CODE" \
  "$NODE_BIN" "$BINDER" "$EXPERIMENT_DIR"

HUBBLE_LAUNCH_NONCE="$LAUNCH_NONCE" \
HUBBLE_CODEX_VERSION="$CODEX_VERSION" \
  "$NODE_BIN" "$VERIFIER" "$EXPERIMENT_DIR"
