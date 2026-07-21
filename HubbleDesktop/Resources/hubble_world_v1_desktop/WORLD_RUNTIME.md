# Hubble Desktop Night Bazaar runtime

This is a local-only, code-rendered WORLD destination for `HubbleDesktop`.

- `index.html`, `world.css`, and `world.js` are the authored scene.
- `three.min.js` is the same pinned local Three.js build used by the desktop Room runtime.
- `avatars/founder_kebi_v2_runtime.png` and `kebi_master_sheet.png` are existing local Hubble atlases.
- The city, shops, truck, plaza, props, lighting, route, camera, hit targets, and motion are generated in code. No concept image is shipped as a stage background.
- There are no remote URLs, fetches, backend calls, payments, or mutable market state.
- `window.HubbleWorld.setPaused(true)` stops animation when the native shell hides the destination.

The social Room remains a separate renderer and contains no market semantics.
