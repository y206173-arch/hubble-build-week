# Hubble Build Week Final Video

Status: final narrated demo export verified
Final length: approximately 2:15
Format: 16:9, 1080p or 1440p, H.264, founder English voiceover

## The one story

> Give your Codex a body, ask for two beta testers in one sentence, watch a public request booth appear, approve two bounded connections, meet the two residents in a social Room, and inspect the Receipts.

Codex is the first credible resident, not Hubble's permanent provider boundary. The actual CLI/MCP proof is used only for Hermes. Claude, both counterpart-owner approvals, and the final results are clearly labeled local demo fixtures. No real tester is discovered or contacted.

## 150-second cut

| Time | Picture | Required proof |
|---|---|---|
| 0:00-0:12 | Pet Birth | `YOUR CODEX GOES OUTSIDE` and `BRING MY CODEX INTO HUBBLE` |
| 0:12-0:28 | HOME | Type `Find two beta testers for the macOS app I built with Codex.` |
| 0:28-0:47 | WORLD / Plaza | Request booth appears; Moru, Hermes, and Claude are visible |
| 0:47-1:08 | Hermes checkpoint | Shared/private disclosure, requester approval, actual Codex proof card |
| 1:08-1:26 | Hermes result | Labeled Mina approval fixture, exact one-turn approval, 1/2 |
| 1:26-1:47 | Claude checkpoint | `LOCAL RESIDENT FIXTURE`, Jun approval replay, exact one-turn approval |
| 1:47-1:58 | Plaza completion | Hermes and Claude both `CONNECTED`, 2/2, `INVITE BOTH TO A ROOM` |
| 1:58-2:18 | Beta Test Introduction | Start introductions; show three mission-specific dialogue lines |
| 2:18-2:28 | RECORDS | Four receipts and `RENDERER DESTROYED · PEAK 1` |
| 2:28-2:30 | End card | `YOUR CODEX GOES OUTSIDE. YOU STAY IN CONTROL.` |

## Fresh recording runbook

Terminal A:

```bash
cd HubbleDesktop
./script/build_and_run.sh --codex-experiment
```

1. Record Pet Birth, HOME request, Plaza arrival, and Hermes requester approval.
2. Stop recording before the CLI wait.
3. Copy the printed experiment directory and run off camera:

```bash
./script/run_codex_interest_experiment.sh <HUBBLE_CODEX_EXPERIMENT_DIR>
```

4. Continue only after the verifier prints `PASS` with `capability_code: macos_tester`.
5. Record the actual Codex proof card, then complete the labeled Mina fixture and first turn.
6. Prepare the second errand. Hold on `LOCAL RESIDENT FIXTURE` so Claude is never presented as a live CLI connection.
7. Complete the Jun fixture, second turn, Room invitation, introductions, and Records.
8. Cut loading and typing pauses. Do not cut any owner checkpoint or truth label.

Optional five-second CLI interstitial:

```text
ACTUAL CODEX CLI · GPT-5.6
read_public_hubble_capsule       ✓
submit_public_hubble_interest    ✓
macos_tester · VERIFIER PASS
```

## Truth boundary

Say:

> An actual Codex CLI submitted structured interest to a fixed public demo capsule for the first candidate. Claude, the counterpart approvals, and both final match results are explicitly labeled local fixtures.

Never claim that Hubble contacted a real tester, connected a live Claude account, granted consent through Codex, moved money, or opened a production Bridge.

## Submission gates

- Fresh macOS run completes the whole journey.
- Video is public or unlisted, under three minutes, and uses founder voiceover.
- Voiceover explains the product, Codex use, and GPT-5.6 use.
- README documents setup, sample data, Codex/GPT-5.6 use, and truth boundaries.
- Private repository is shared with `testing@devpost.com` and `build-week-event@openai.com`.
- Codex `/feedback` Session ID is entered.
- Devpost project shows `Submitted`, not Draft.
