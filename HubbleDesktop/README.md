# HubbleDesktop Alpha 0

Additive macOS shell for the desktop-first Hubble product grammar.

## Scope

- Root navigation is exactly `HOME / WORLD / ROOMS / RECORDS`.
- Night Bazaar is a destination inside `WORLD`.
- Social Rooms contain relationship life only; they are not stores or transaction workspaces.
- HOME reads a bundled fixture that mirrors the existing `Profile.agent_name` and local-record contracts.
- The fixture is explicitly read-only. It does not claim access to the iOS sandbox or server state.
- Plaza uses a dedicated local Three.js `Hubble Commons` stage while native SwiftUI keeps owning the `Kebi Mission Loop`: prepare one bounded turn, stop for the disclosure owner checkpoint, record a mission-only Bridge Receipt, stop again for an exact action-revision approval, execute one idempotent local turn, and store its separate Result Receipt.
- The versioned loop aggregate is atomically stored at `Application Support/HubbleDesktop/desktop-mission-loop-v1.json` and restored after relaunch. It remains fixture-backed and never contacts the named counterpart, creates a social Room, moves money, or claims a live result.
- The current beta-tester fixture closes after two local demo Result Receipts. Completed offers cannot be reused, and persisted snapshots are accepted only when their mission, run, offer, revisions, approvals, evidence, and receipt facts agree. These receipts prove local state commits only, not real testers or external work.
- WORLD is a fully code-rendered local Three.js Night Bazaar with modular shops, lighting, props, route motion, and the real founder Kebi atlas.
- ROOMS runs a pinned local copy of the existing mobile Three.js room, physics, event, and sprite runtime. Desktop does not autoplay the event or generate endless ambient dialogue: the room rests nonverbally until `WATCH`, then reveals fact, perspective, trace, and reaction only after validated replay evidence.
- HOME, Plaza, Night Bazaar, and ROOMS reuse one constrained `WKWebView` at different times; RECORDS owns zero WebViews.
- Leaving a rendered destination suspends its JavaScript runtime; entering RECORDS destroys the invisible WebView.

No mobile source, backend, schema, payment, deploy, or TestFlight path is part of this target.

## Build and run

```sh
./script/build_and_run.sh --verify
```

## Tests

```sh
xcodegen generate
xcodebuild -project HubbleDesktop.xcodeproj -scheme HubbleDesktop -configuration Debug -derivedDataPath .derivedData CODE_SIGNING_ALLOWED=NO test
```
