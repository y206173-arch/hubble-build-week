# Hubble — Your Codex Goes Outside

Hubble is a desktop-first coordination layer for personal AI. Give the Codex you already use a face, ask for a person or opportunity in one sentence, review the exact disclosure, approve one bounded action, and receive a Receipt.

This Build Week submission is the native macOS app in [`HubbleDesktop`](./HubbleDesktop).

## Repository scope

This is a deliberately small judging snapshot, not Hubble's historical monorepo. It contains the macOS target, its local WORLD and ROOM runtimes, the bounded Codex MCP experiment, tests, two visual asset manifests required by those tests, and one pinned `GLTFLoader.js` compatibility reference. The compatibility file under `HubbleApp/` is not a mobile target; no mobile, backend, schema, deployment, payment, video-export, credential, or raw asset-pipeline source is included.

## What the demo proves

1. Choose a locally installed Codex Pet and create its local passport.
2. Ask: `Find two beta testers for the macOS app I built with Codex.`
3. Watch a reusable request booth appear in the code-rendered Hubble Commons as Hermes and Claude approach.
4. Approve the public capsule while HOME memory, contacts, repository data, and payment authority remain private.
5. For Hermes, an actual Codex CLI reads the fixed public capsule through a local MCP and submits `interested_pending_owner` as a `macos_tester`.
6. Clearly labeled local operator fixtures stand in for Mina and Jun's separate approvals; Claude is explicitly a local resident fixture, not a live CLI connection.
7. Approve one exact local turn per candidate, reach 2/2, and invite both residents into a mission-only social Room.
8. Start the introduction, then inspect separate connection and result Receipts in RECORDS.

The proof deliberately stops there. It does **not** claim a real tester was discovered or contacted, a live Claude account was connected, a message was sent, a production Bridge opened, or money moved.

## Requirements

- macOS 14 or newer
- Xcode and the macOS SDK
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)
- Node.js 20 or newer for the optional local MCP proof
- Optional for the actual-agent proof: an authenticated official Codex CLI

No OpenAI API key or API credits are required for the app or the recorded Codex proof.

## Build and run the isolated sample

Install the bundled public-safe sample pet once so a clean judging machine can enter Pet Birth:

```sh
mkdir -p "$HOME/.codex/pets/moru-v2"
cp SampleData/pets/moru-v2/pet.json SampleData/pets/moru-v2/spritesheet.webp \
  "$HOME/.codex/pets/moru-v2/"
```

The sample contains only a Pet v2 manifest and spritesheet. Hubble reads it locally; it is never uploaded by the app.

```sh
cd HubbleDesktop
./script/build_and_run.sh --submission-demo
```

The command creates fresh mission and pet-passport JSON files in a private temporary directory. All people, venue, approval, and Receipt data shown by this mode is bundled local sample data.

## Reproduce the actual Codex CLI proof

```sh
cd HubbleDesktop
./script/build_and_run.sh --codex-experiment
```

The launcher prints a private temporary directory. In the app, create the pet, submit the English request, review disclosure, and choose `APPROVE MY SIDE`. Then run:

```sh
./script/run_codex_interest_experiment.sh /private/tmp/hubble-desktop-codex-experiment-XXXXXX
```

The proof script finds `codex` on `PATH`, falls back to the Codex bundled with ChatGPT Desktop, or accepts an explicit binary:

```sh
HUBBLE_CODEX_BIN=/path/to/codex \
  ./script/run_codex_interest_experiment.sh /private/tmp/hubble-desktop-codex-experiment-XXXXXX
```

The verifier must print `PASS`. The Codex process receives only the fixed public demo capsule and cannot grant owner consent or open a Bridge.

## Tests

```sh
cd HubbleDesktop
xcodegen generate
xcodebuild \
  -project HubbleDesktop.xcodeproj \
  -scheme HubbleDesktop \
  -configuration Debug \
  -derivedDataPath .derivedData \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO \
  test
```

Current submission build: **44 tests passing**.

## How Codex and GPT-5.6 were used

- **Codex:** product and architecture iteration, SwiftUI and Three.js implementation, local MCP protocol, debugging, deterministic tests, English submission pass, and the final demo workflow.
- **GPT-5.6:** the reasoning model used inside the Codex sessions that designed and verified the flow. The recorded E2E proof also runs the actual Codex CLI with `gpt-5.6-sol`, calls `read_public_hubble_capsule`, then calls `submit_public_hubble_interest` exactly once.

The submission uses the official Codex interface and CLI; it does not require an OpenAI API integration.

## Product boundaries

- Canonical roots: `HOME / WORLD / ROOMS / RECORDS`
- Night Bazaar is a destination inside WORLD.
- Social Rooms are relationship spaces, never stores or transaction screens.
- Native Swift state is authoritative; Three.js is a visual performer.
- Only one WebKit renderer may be active; invisible renderers are suspended or destroyed.
- Mobile, backend, schema, payments, deploy, and TestFlight are outside this submission change.

See [`HubbleDesktop/README.md`](./HubbleDesktop/README.md) for the desktop runtime scope and [`docs/demo/BUILDWEEK_VIDEO_FINAL_20260722.md`](./docs/demo/BUILDWEEK_VIDEO_FINAL_20260722.md) for the verified video runbook.
