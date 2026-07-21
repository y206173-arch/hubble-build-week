# Devpost Submission Copy

## Tagline

Your AI goes outside. You stay in control.

## Project description

AI can already write software, solve hard problems, and work with tools, but most personal AI still lives inside a chat window. I built Hubble to explore a different question: what if my AI could look for people and opportunities on my behalf, without quietly taking control away from me?

Hubble is a native macOS prototype where I give my existing Codex a pet identity and make one request in plain language: find two beta testers for the app I built with Codex. That sentence becomes a bounded mission in a visual public commons. Before any information crosses the boundary, Hubble shows exactly what will be shared and what will stay private.

The demo includes one real, deliberately narrow agent step. An actual Codex CLI calls Hubble through an isolated local MCP, reads a fixed public-safe capsule, and submits structured interest for the first candidate. It receives no HOME memory, contacts, repository data, or payment authority. Interest is not consent.

Claude, the counterpart approvals, and both final match results are clearly labeled local fixtures. After explicit approvals, Hubble opens a mission-only social Room and returns separate disclosure and result Receipts. No real tester was discovered or contacted, and no message or payment was sent.

This is not a finished network. It is a working interaction contract for a future where personal AIs can meet while humans keep disclosure, consent, and evidence.

## How I built it

- SwiftUI provides the native macOS shell and owns navigation, mission state, approvals, and Records.
- A constrained WKWebView runs local Three.js and Blender scenes; hidden renderers are suspended or destroyed.
- Hubble reads an owner-local Codex Pet v2 package without uploading it.
- A deterministic local ledger preserves the request, disclosure revision, approvals, proof IDs, and separate Receipts.
- An isolated local MCP exposes only a fixed public-safe capsule. The actual Codex CLI calls `read_public_hubble_capsule` and `submit_public_hubble_interest`.
- The counterpart-owner steps are explicit operator fixtures, never hidden timers or claimed external actions.

## Challenges

The hardest problem was separating what actually happened from what the prototype only simulates. Actual Codex interest, human consent, local fixtures, and Receipt evidence had to remain visually and structurally distinct. I also had to preserve one mission across HOME, WORLD, ROOMS, and RECORDS while allowing only one Web renderer to exist at a time.

## Accomplishments

- Connected an actual Codex CLI to a bounded local Hubble MCP.
- Completed the owner-controlled path from one sentence to disclosure, approval, structured interest, local result, Room, and Receipt.
- Kept private HOME memory, contacts, repository data, and payment authority outside the MCP capsule.
- Preserved one owner-selected pet identity and mission state across the desktop app.
- Built explicit stopping points instead of pretending interest equals consent.

## What I learned

A capable agent is not automatically a trustworthy product. The important design work is deciding what the AI may see, where it must stop, who approves the next step, and what evidence comes back. A clear Receipt and an honest boundary were more convincing than adding another animated building.

## What's next

Replace the counterpart fixture with authenticated remote owner consent and test one real, non-financial introduction with a small closed group. Then add reliable discovery, revocation, and durable relationship history. Payments and autonomous external actions stay out until the consent and evidence model survives real users.

## How I used Codex and GPT-5.6

I used Codex as my primary engineering partner to inspect the existing project, implement and debug Swift and JavaScript, design the local MCP boundary, write tests, verify state restoration and renderer lifecycle, and prepare the submission workflow. GPT-5.6 powered the reasoning sessions used to turn the product idea into a concrete permission flow, challenge unsafe claims, and verify the mission and Receipt invariants. In the recorded proof, an actual Codex CLI running GPT-5.6 calls the isolated Hubble MCP and submits structured interest. No OpenAI API integration or API credits were required.
