#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
APP_NAME="HubbleDesktop"
BUNDLE_ID="com.helloworld.hubble.desktop"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_PATH="$ROOT_DIR/HubbleDesktop.xcodeproj"
DERIVED_DATA="$ROOT_DIR/.derivedData"
APP_BUNDLE="$DERIVED_DATA/Build/Products/Debug/$APP_NAME.app"
APP_BINARY="$APP_BUNDLE/Contents/MacOS/$APP_NAME"

pkill -x "$APP_NAME" >/dev/null 2>&1 || true

cd "$ROOT_DIR"
xcodegen generate --quiet
xcodebuild \
  -project "$PROJECT_PATH" \
  -scheme "$APP_NAME" \
  -configuration Debug \
  -derivedDataPath "$DERIVED_DATA" \
  -quiet \
  CODE_SIGNING_ALLOWED=NO \
  build

open_app() {
  /usr/bin/open -n "$APP_BUNDLE"
}

case "$MODE" in
  run)
    open_app
    ;;
  --debug|debug)
    lldb -- "$APP_BINARY"
    ;;
  --logs|logs)
    open_app
    /usr/bin/log stream --info --style compact --predicate "process == \"$APP_NAME\""
    ;;
  --telemetry|telemetry)
    open_app
    /usr/bin/log stream --info --style compact --predicate "subsystem == \"$BUNDLE_ID\""
    ;;
  --verify|verify)
    open_app
    for _ in {1..20}; do
      if pgrep -x "$APP_NAME" >/dev/null; then
        exit 0
      fi
      sleep 0.25
    done
    echo "$APP_NAME did not stay running" >&2
    exit 1
    ;;
  --proof-cycle|proof-cycle)
    /usr/bin/open -n "$APP_BUNDLE" --args --proof-cycle
    ;;
  --direction-proof|direction-proof)
    DIRECTION_PROOF_DIR="$(mktemp -d /private/tmp/hubble-desktop-direction-proof-XXXXXX)"
    DIRECTION_PROOF_STATE="$DIRECTION_PROOF_DIR/mission-loop.json"
    echo "HUBBLE_DIRECTION_PROOF_STATE=$DIRECTION_PROOF_STATE"
    /usr/bin/open -n "$APP_BUNDLE" --args \
      --root WORLD \
      --mission-loop-path "$DIRECTION_PROOF_STATE"
    ;;
  --submission-demo|submission-demo)
    SUBMISSION_DEMO_DIR="$(mktemp -d /private/tmp/hubble-desktop-submission-demo-XXXXXX)"
    SUBMISSION_MISSION_STATE="$SUBMISSION_DEMO_DIR/mission-loop.json"
    SUBMISSION_PET_PASSPORT="$SUBMISSION_DEMO_DIR/pet-passport.json"
    echo "HUBBLE_SUBMISSION_DEMO_DIR=$SUBMISSION_DEMO_DIR"
    /usr/bin/open -n "$APP_BUNDLE" --args \
      --mission-loop-path "$SUBMISSION_MISSION_STATE" \
      --pet-passport-path "$SUBMISSION_PET_PASSPORT" \
      --submission-demo
    ;;
  --codex-experiment|codex-experiment)
    CODEX_EXPERIMENT_DIR="$(mktemp -d /private/tmp/hubble-desktop-codex-experiment-XXXXXX)"
    CODEX_MISSION_STATE="$CODEX_EXPERIMENT_DIR/mission-loop.json"
    CODEX_PET_PASSPORT="$CODEX_EXPERIMENT_DIR/pet-passport.json"
    CODEX_AGENT_INTEREST="$CODEX_EXPERIMENT_DIR/agent-interest.json"
    chmod 700 "$CODEX_EXPERIMENT_DIR"
    echo "HUBBLE_CODEX_EXPERIMENT_DIR=$CODEX_EXPERIMENT_DIR"
    echo "After HOME disclosure approval, run:"
    echo "$ROOT_DIR/script/run_codex_interest_experiment.sh $CODEX_EXPERIMENT_DIR"
    /usr/bin/open -n "$APP_BUNDLE" --args \
      --mission-loop-path "$CODEX_MISSION_STATE" \
      --pet-passport-path "$CODEX_PET_PASSPORT" \
      --agent-interest-path "$CODEX_AGENT_INTEREST" \
      --submission-demo
    ;;
  --build-only|build-only)
    ;;
  *)
    echo "usage: $0 [run|--debug|--logs|--telemetry|--verify|--proof-cycle|--direction-proof|--submission-demo|--codex-experiment|--build-only]" >&2
    exit 2
    ;;
esac
