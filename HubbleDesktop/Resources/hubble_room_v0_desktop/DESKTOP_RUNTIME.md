# Hubble Desktop Room Runtime

This folder is a pinned, local-only Friend Room runtime derived from the existing Hubble room
runtime. The mobile source files are not referenced at build time and were not modified for the
desktop app.

Desktop-only additions:

- `assets/friend_room_shell_v0.glb` is the real-time lodge set; no full-room image is visible.
- `GLTFLoader.js` is the pinned local loader used by the existing Three.js version.
- `desktop.css` removes duplicated mobile chrome while keeping the mesh runtime visible.
- `desktop_bridge.js` maps desktop suspend/replay/debug calls to `window.HubbleRoom`.

Deliberately excluded:

- `remote_avatar_loader.js`
- remote avatar bootstrap data
- network and backend dependencies

Pinned runtime anchors:

- `room.js`: `26d600752aa8c9375cd45cb9dfa20d18d6c9852164c496fce68455e833a30be8`
- `room_physics.js`: `c634ce8fb95159434aaa83b1fb36458c3ce23bcf9f1d29aea18e635005fe460c`
- `avatar_registry.js`: `17cf252fe72675940a5e2d2b15b8cd6c91713555e9305272b0b92c5f96ed0d5e`
- `fixtures.js`: `7769f3f23fc3b9c03ffe87d894ea6174fdb8cae41b28c988a8253c2aa150abf6`
- `avatars/founder_kebi_v2_runtime.png`: `92461b65dd8cff1e599287e8ebf9591dae61eada91d24d097cce8edafe0e547e`
